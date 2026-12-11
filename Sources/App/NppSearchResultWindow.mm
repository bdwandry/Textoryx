// NppSearchResultWindow.mm — see the header. Line anchors are into
// PowerEditor/src/ScintillaComponent/FindReplaceDlg.cpp (v8.991).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppSearchResultWindow.h"

#import "NppEditorView.h"
#import "NppViewManager.h"
#import "NppCommandDispatcher.h"
#import "NppDockingManager.h"
#import "NppDarkModeSupport.h"   // nppPanelIcon (Phase 74: IDI_FIND_RESULT_ICON)

#include <cstring>
#include <cstdio>

#include "Parameters.h"
#include "NppCommon.h"        // string2wstring/wstring2string, commafyInt, nbDigitsFromNbLines, stringJoin
#include "NppFinder.h"        // FoundInfo, NppFinderSink, Searching, FindOption
#include "NppGlobalStyles.h"  // nppGlobalStylerArray (live stylers.xml table, Phase 37)
#include "NppLangNames.h"     // nppLangNameInfoArray (searchResult styler lookup, Phase 37)
#include "SciLexer.h"         // SCE_SEARCHRESULT_*
#include "Utf8.h"             // Utf8::isValid (long-line cut)

// Finder::searchHeaderLevel/fileHeaderLevel/resultLevel (FindReplaceDlg.h:187)
// — enum { searchHeaderLevel = SC_FOLDLEVELBASE, fileHeaderLevel, resultLevel }.
static const intptr_t kSearchHeaderLevel = SC_FOLDLEVELBASE;
static const intptr_t kFileHeaderLevel   = SC_FOLDLEVELBASE + 1;
static const intptr_t kResultLevel       = SC_FOLDLEVELBASE + 2;

// Private cross-talk within this file (the NppFinderEditorView context-menu
// hop + the notification bridge).
@interface NppSearchResultWindow ()
- (NSMenu *)contextMenu;
- (void)handleScintillaNotification:(NSNotification *)note;
- (void)setFinderStyle;
- (void)installSearchResultLexer;
@end

// Finder::EmptyFoundInfo / EmptySearchResultMarking (FindReplaceDlg.cpp:
// statics) — the header lines' placeholder entries.
static FoundInfo EmptyFoundInfo(0, 0, 0, L"");
static const SearchResultMarkingLine EmptySearchResultMarking;

// ---------------------------------------------------------------------------
// NppFinderEditorView — the Finder's Scintilla view. The reference subclasses
// the Scintilla window proc (FindReplaceDlg::FinderProc :5170) to intercept
// Return/Escape/Delete before Scintilla; the Cocoa equivalent intercepts
// keyDown: on the view (the panel view is first responder while focused).
// Tier-3 note: the Mac "delete" key (keyCode 51) sends backspace — Windows
// VK_DELETE is forward-delete (117). The read-only Finder ignores both in
// the reference, so both map to Finder::deleteResult here (documented).
// ---------------------------------------------------------------------------

@interface NppFinderEditorView : NppEditorView
@property (nonatomic, weak) NppSearchResultWindow *panel;
@end

@implementation NppFinderEditorView

- (void)keyDown:(NSEvent *)event
{
	switch (event.keyCode)
	{
		case 36:  // Return     — VK_RETURN
		case 76:  // Enter (keypad)
			[_panel enterKeyPressed];
			return;
		case 53:  // Escape     — VK_ESCAPE
			[_panel escapeKeyPressed];
			return;
		case 51:  // Mac delete (backspace) — see the Tier-3 note above
		case 117: // Forward delete — VK_DELETE
			[_panel deleteKeyPressed];
			return;
		default:
			break;
	}
	[super keyDown:event];
}

// WM_CONTEXTMENU (:6487) — the menu is rebuilt per popup in the reference.
- (NSMenu *)menuForEvent:(NSEvent *)event
{
	return [_panel contextMenu];
}

@end

// ---------------------------------------------------------------------------
// NppFinderSinkShim — C++ sink (NppCore) forwarding to the ObjC panel. The
// engine's ProcessFindAll output path (FindReplaceDlg.cpp:3658-3705 + the
// :3873-3901 tail). Owned by the panel, never outlives it.
// ---------------------------------------------------------------------------

class NppFinderSinkShim final : public NppFinderSink
{
public:
	explicit NppFinderSinkShim(NppSearchResultWindow *owner) : _owner(owner) {}

	void addFileNameTitle(const wchar_t *fileName) override;
	std::string foundLine(const FoundInfo &fi, const SearchResultMarkingLine &miLine,
	                      const wchar_t *foundline, size_t foundLineLen,
	                      size_t totalLineNumber) override;
	void addFileHitCount(int count) override;
	void addText(const char *utf8, size_t len) override;

private:
	NppSearchResultWindow *_owner;
};

// NppFinderGateShim — the C++ gate (NppCore) forwarding to the panel's
// canFindPath:lineNumber:indexToStartFrom: (Finder::canFind :787, Phase 29).
class NppFinderGateShim final : public NppFinderGate
{
public:
	explicit NppFinderGateShim(NppSearchResultWindow *owner) : _owner(owner) {}

	bool canFind(const wchar_t *fileName, size_t lineNumber,
	             size_t *indexToStartFrom) const override;

private:
	NppSearchResultWindow *_owner;
};

@implementation NppSearchResultWindow
{
	NppFinderEditorView *_scintView;
	NSString *_addInfo;
	id _dblClickObserver;
}

// ---------------------------------------------------------------------------
// Creation (findAllIn :3912-4006)
// ---------------------------------------------------------------------------

- (instancetype)init
{
	self = [super init];
	if (!self)
		return nil;

	// Finder ctor (FindReplaceDlg.h:141-146) — _markingsStruct zeroed.
	_markingsStruct._length = 0;
	_markingsStruct._markings = nullptr;
	_pMainFoundInfos = &_foundInfos1;
	_pMainMarkings = &_markings1;
	_previousLineNumber = -1;
	_nbFoundFiles = 0;
	_lastFileHeaderPos = 0;
	_lastSearchHeaderPos = 0;
	_prefixLineStr = L"Line";
	_addInfo = @"";
	_sink = new NppFinderSinkShim(self);
	_gate = new NppFinderGateShim(self);
	// Finder's class default is _canBeVolatiled = true (FindReplaceDlg.h:212);
	// findAllIn :3918 runs setVolatiled(false) on the main panel — the port's
	// main creator leaves the property NO, the volatile creator (createFinder
	// equivalent, Phase 29) sets it YES right after creation.
	_canBeVolatiled = NO;

	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	// :3989-3993 — inherit the persisted wrap/purge state.
	_longLinesAreWrapped = nppGUI._finderLinesAreCurrentlyWrapped;
	_purgeBeforeEverySearch = nppGUI._finderPurgeBeforeEverySearch;

	// _pFinder->create(...) + _scintView.init(...) + FinderProc subclass —
	// the docked-window shell is the NppDockingManager's job (register-
	// DockablePanel); the view is created here (the reference creates the
	// scintView child before registration too).
	_scintView = [[NppFinderEditorView alloc] initWithFrame:NSMakeRect(0, 0, 600, 150)];
	[_scintView setPanel:self];

	[self configureFinderView];

	// SCN_DOUBLECLICK (Finder::notify :590-624) — the bridge re-broadcasts
	// every notification with object = the view.
	_dblClickObserver = [NSNotificationCenter.defaultCenter
		addObserverForName:[NppEditorView nppEditorNotification]
		            object:_scintView
		             queue:NSOperationQueue.mainQueue
		        usingBlock:^(NSNotification *note) {
			[self handleScintillaNotification:note];
		}];

	return self;
}

- (void)dealloc
{
	if (_dblClickObserver)
		[NSNotificationCenter.defaultCenter removeObserver:_dblClickObserver];
	delete _sink;
	_sink = nullptr;
	delete _gate;
	_gate = nullptr;
}

- (NppEditorView *)scintView { return _scintView; }
- (NppFinderSink *)engineSink { return _sink; }
- (const NppFinderGate *)engineGate { return _gate; }
- (NSString *)addInfo { return _addInfo; }

// findAllIn :3976-4001 — the Finder view configuration, in the reference's
// order. The Windows `_scintView.init()` static block is ported inside
// NppEditorView (configureEditor); the Finder needs its fold-click subset
// only (see the Tier-3 note on the call below), then the findAllIn
// overrides run verbatim.
- (void)configureFinderView
{
	NppEditorView *sv = _scintView;

	// SCI_SETAUTOMATICFOLD (ScintillaEditView.cpp:442-443, runs in init) —
	// fold margin clicks toggle folds without a notification handler (the
	// reference's SCN_MARGINCLICK → marginClick hop is equivalent).
	[sv execute:SCI_SETAUTOMATICFOLD withW:SC_AUTOMATICFOLD_SHOW | SC_AUTOMATICFOLD_CHANGE];

	// :3977 setFinderReadOnly(true)
	[sv execute:SCI_SETREADONLY withW:1];
	// :3978 SC_CP_UTF8 (documents are always UTF-8 in the port — kept 1:1)
	[sv execute:SCI_SETCODEPAGE withW:SC_CP_UTF8];
	// :3979 no Scintilla popup menu (the context menu is the panel's own)
	[sv execute:SCI_USEPOPUP withW:SC_POPUP_NEVER];
	// :3980 modification events off
	[sv setModEventMask:0];
	// :3981 no undo
	[sv execute:SCI_SETUNDOCOLLECTION withW:0];
	// :3982 caret width 1
	[sv execute:SCI_SETCARETWIDTH withW:1];
	// :3983 fold margin on (mask + sensitivity per the editor's showMargin)
	[sv showMargin:NppMarginFolder shown:YES];
	// :3985-3986 tabs as-is, width 4
	[sv execute:SCI_SETUSETABS withW:1];
	[sv execute:SCI_SETTABWIDTH withW:4];
	// :3989-3991 word wrap per the persisted state
	[sv wrap:_longLinesAreWrapped];
	[sv setWrapMode:LINEWRAP_INDENT];
	[sv showWrapSymbol:YES];
	// :3996 rectangular (column) selection toggle with Option
	[sv execute:SCI_SETMOUSESELECTIONRECTANGULARSWITCH withW:1];
	// :4000 symbol margin off
	[sv showMargin:NppMarginSymbol shown:NO];
	// :4001 simple fold markers (setFinderStyle's :6371 below refines per svp)
	[sv setMakerStyle:FOLDER_STYLE_SIMPLE];

	// :4004-4006 setFinderStyle() + setFinderStyleForNpc() — the
	// non-printable-character display follows the editor preference (the
	// isSearchResult flag of the showNpc call, FindReplaceDlg.cpp:6381).
	[self setFinderStyle];
	[self setFinderStyleForNpc:NO];
}

// Finder::setFinderStyle (FindReplaceDlg.cpp:6318-6374), verbatim. Live
// since Phase 37: the caret-line colour reads the parsed "searchResult"
// LexerStyler (stylers.xml) and the per-style colours flow through
// setSearchResultLexer → makeStyle(L_SEARCHRESULT) — the hardcoded factory
// table this method carried pre-37 is gone. Tier-4: the NppDarkMode
// setDarkScrollBar line (no dark mode yet).
- (void)setFinderStyle
{
	NppEditorView *sv = _scintView;

	// :6321 global styles (caret line / selection / defaults)
	[sv performGlobalStyles];

	// :6326-6337 caret-line background from the searchResult styler's
	// SCE_SEARCHRESULT_CURRENT_LINE entry + frame off + always visible.
	const NppStyleArray* pStyler =
		nppGetLexerStylerByName(nppLangNameInfoArray[L_SEARCHRESULT]._langName);
	if (pStyler)
	{
		const NppStyle* pStyle = pStyler->findByID(SCE_SEARCHRESULT_CURRENT_LINE);
		if (pStyle)
		{
			[sv setElementColour:SC_ELEMENT_CARET_LINE_BACK color:pStyle->_bgColor];
			[sv execute:SCI_SETCARETLINEFRAME withW:0];
			[sv execute:SCI_SETCARETLINEVISIBLEALWAYS withW:1];
		}
	}

	// :6338 setSearchResultLexer (ScintillaEditView.h:1108) — EOL-filled
	// headers + the searchResult sub-lexer + makeStyle.
	[self installSearchResultLexer];

	// :6340-6367 default text colours = the global Default Style (the
	// Global-override fg/bg toggles win when enabled — the reference's own
	// mutation of the array entry included).
	NppStyleArray& stylers = nppGlobalStylerArray();
	NppStyle* pStyleDefault = stylers.findByID(STYLE_DEFAULT);
	if (pStyleDefault)
	{
		[sv setStyle:*pStyleDefault];

		const NppGlobalOverride& go = NppParameters::getInstance().getGlobalOverrideStyle();
		if (go.isEnable())
		{
			const NppStyle* pStyleGlobalOverride = stylers.findByName("Global override");
			if (pStyleGlobalOverride)
			{
				if (go.enableFg)
					pStyleDefault->_fgColor = pStyleGlobalOverride->_fgColor;
				if (go.enableBg)
					pStyleDefault->_bgColor = pStyleGlobalOverride->_bgColor;
			}
		}

		[sv execute:SCI_STYLESETFORE withW:SCE_SEARCHRESULT_DEFAULT withL:pStyleDefault->_fgColor];
		[sv execute:SCI_STYLESETBACK withW:SCE_SEARCHRESULT_DEFAULT withL:pStyleDefault->_bgColor];
	}

	// :6369 recolour everything
	[sv execute:SCI_COLOURISE withW:0 withL:-1];

	// :6371-6372 fold markers follow the editor preference, "none" → box
	const ScintillaViewParams &svp = nppSharedSvp();
	[sv setMakerStyle:svp._folderStyle == FOLDER_STYLE_NONE ? FOLDER_STYLE_BOX : svp._folderStyle];
}

// Notepad_plus.cpp:8726-8727 — NPPM_INTERNAL_REFRESHDARKMODE + RedrawWindow on
// the Search Results panel. The panel's chrome is standard AppKit (the
// appearance switch re-themes it), so only the redraw half is ported; the
// caller re-feeds the Scintilla colours through setFinderStyle first, matching
// the reference's own updateFinderScintilla + redraw pair.
- (void)refreshDarkMode
{
	[self panelContentView].needsDisplay = YES;
}

// Finder::setFinderStyleForNpc (FindReplaceDlg.cpp:6375-6388) — verbatim.
- (void)setFinderStyleForNpc:(BOOL)onlyColor
{
	const bool isShown = nppSharedSvp()._npcShow;
	if (!onlyColor)
	{
		[_scintView showNpc:isShown ? YES : NO isSearchResult:YES];
	}
	else if (isShown)
	{
		[_scintView setNpcAndCcUniEOL:-1];
	}
}

// ScintillaEditView.h:1108 setSearchResultLexer — verbatim. The already-
// installed path re-applies the styler (makeStyle); the first path sets the
// two EOL-filled headers then installs via setLexer(L_SEARCHRESULT,
// LIST_NONE) — whose makeStyle applies the parsed "searchResult" table
// (live since Phase 37).
- (void)installSearchResultLexer
{
	NppEditorView *sv = _scintView;
	if ([sv execute:SCI_GETLEXER] == SCLEX_SEARCHRESULT)
	{
		[sv makeStyle:L_SEARCHRESULT keywordArray:nullptr];
		return;
	}
	[sv execute:SCI_STYLESETEOLFILLED withW:SCE_SEARCHRESULT_FILE_HEADER withL:1];
	[sv execute:SCI_STYLESETEOLFILLED withW:SCE_SEARCHRESULT_SEARCH_HEADER withL:1];
	[sv setLexer:L_SEARCHRESULT whichList:LIST_NONE];
}

// findAllIn :4013-4016 — the lexer property carrying the markings struct
// address (the lexer's only channel to the panel; finishFilesSearch re-sends
// it after the SETILEXER reset, :6308-6311).
- (void)installMarkingsProperty
{
	char ptrword[sizeof(void*) * 2 + 1];
	snprintf(ptrword, sizeof(ptrword), "%p", static_cast<void *>(&_markingsStruct));
	[_scintView execute:SCI_SETPROPERTY
	              withW:(uptr_t)(uintptr_t)"@MarkingsStruct"
	              withL:(sptr_t)(uintptr_t)ptrword];
}

// ---------------------------------------------------------------------------
// NppDockablePanel (findAllIn's DockedWidgetData :3930-3955)
// ---------------------------------------------------------------------------

- (NSView *)panelContentView { return _scintView; }

// "Search results" — find-result-caption (the reference falls back to the
// rc's IDD_FINDRESULT caption when the localized string is empty).
- (NSString *)panelName { return @"Search results"; }

// data.dlgID = 0 (:3947).
- (NSInteger)panelDlgID { return 0; }
- (NSString *)panelModuleName { return @"Notepad++::InternalFunction"; }  // NPP_INTERNAL_FUNCTION_STR (NppConstants.h:43)

// DWS_DF_CONT_BOTTOM | DWS_ICONTAB | DWS_ADDINFO (:3938;
// DWS_USEOWNDARKMODE is Tier-4 — NSAppearance drives the panel).
- (NSUInteger)panelUMask { return DWS_DF_CONT_BOTTOM | DWS_ICONTAB | DWS_ADDINFO; }

- (NSImage *)panelIcon
{
	// IDI_FIND_RESULT_ICON (Notepad_plus.rc:293 -> icons/standard/panels/tabbar/
	// findResult.ico), resolved the way every other panel resolves its docked-tab
	// icon (loadPanelIcon + getIcoID, Notepad_plus.cpp:8905-8920). Phase 74: this
	// was the port's only invented glyph — an SF Symbol the Windows original has no
	// counterpart for. The reference registers the STANDARD file only (no _ICO2 and
	// no _ICO_DM, unlike the other seven panels), so the reference's own art is
	// theme-independent here; tools/extract_icons.py records the dark/ and light/
	// findResult.ico it ships but never loads as reference-side dead art rather
	// than wiring a variant the reference does not draw.
	return nppPanelIcon(@"findresult-panel");
}

- (NSString *)panelAddInfo { return _addInfo; }

// The reference's fresh-window size (GetWindowRect before docking — the
// Finder rc is 0x0 until the docking layout runs; 400x150 matches the
// bottom-container default).
- (NSRect)panelDefaultFloatRect { return NSMakeRect(0, 0, 400, 150); }

// DMN_CLOSE — the main Finder is never volatile (setVolatiled(false),
// :3919), and the reference's panel close just hides it (DockingDlg-
// Interface::display path); allow it.
- (BOOL)panelShouldClose { return YES; }

// ---------------------------------------------------------------------------
// Result grammar (Finder :5894-6110)
// ---------------------------------------------------------------------------

- (void)setTextReadOnly:(bool)isReadOnly
{
	[_scintView execute:SCI_SETREADONLY withW:isReadOnly ? 1 : 0];
}

// Finder::addGenericText(wchar_t*) — append at the current position (the
// document is always UTF-8: the Tier-2 conversion of the reference's
// WcharMbcsConvertor hop).
- (void)addGenericText:(const wchar_t *)text
{
	const std::string utf8 = wstring2string(std::wstring(text));
	[_scintView execute:SCI_ADDTEXT withW:utf8.length()
	              withL:(sptr_t)(uintptr_t)utf8.c_str()];
}

// ScintillaEditView::insertGenericTextFrom — insert at an absolute position.
- (void)insertGenericTextFrom:(intptr_t)pos text:(const wchar_t *)text
{
	const std::string utf8 = wstring2string(std::wstring(text));
	[_scintView execute:SCI_INSERTTEXT withW:pos
	              withL:(sptr_t)(uintptr_t)utf8.c_str()];
}

// FindReplaceDlg::beginNewFilesSearch (FindReplaceDlg.h:362) = Finder::
// beginNewFilesSearch (:6265) + addSearchLine(getText2search()).
- (void)beginNewFilesSearchWithSearchName:(const wchar_t *)searchName
{
	// Finder::beginNewFilesSearch — verbatim.
	// :6268 _prefixLineStr = "Line" (find-result-line-prefix).
	_prefixLineStr = L"Line";

	// :6270-6276 SCI_SETSEL(0,0) (the Scintilla 4.4.6 workaround kept).
	[_scintView execute:SCI_SETSEL withW:0 withL:0];

	// :6278-6279 buffer swap + hit-file reset.
	_pMainFoundInfos = _pMainFoundInfos == &_foundInfos1 ? &_foundInfos2 : &_foundInfos1;
	_pMainMarkings = _pMainMarkings == &_markings1 ? &_markings2 : &_markings1;
	_nbFoundFiles = 0;

	// :6282 fold the old searches (1st level only): searchHeaderLevel -
	// SC_FOLDLEVELBASE == 0.
	[_scintView foldLevel:0 expand:fold_collapse];

	[self addSearchLine:searchName];
}

// Finder::addSearchLine (:5920) — "Search \"<one-line query>\" \r\n".
- (void)addSearchLine:(const wchar_t *)searchName
{
	std::wstring oneLineSearchName = searchName;
	oneLineSearchName.erase(std::remove(oneLineSearchName.begin(), oneLineSearchName.end(), L'\r'),
	                        oneLineSearchName.end());
	oneLineSearchName.erase(std::remove(oneLineSearchName.begin(), oneLineSearchName.end(), L'\n'),
	                        oneLineSearchName.end());

	std::wstring str = L"Search \"";      // find-result-title
	str += oneLineSearchName;
	str += L"\" \r\n";

	[self setTextReadOnly:false];
	[self addGenericText:str.c_str()];
	[self setTextReadOnly:true];
	_lastSearchHeaderPos = [_scintView execute:SCI_GETCURRENTPOS] - 2;

	_pMainFoundInfos->push_back(EmptyFoundInfo);
	_pMainMarkings->push_back(EmptySearchResultMarking);
	_previousLineNumber = -1;
}

// Finder::addFileNameTitle (:5942) — "  <path>\r\n" (the sink's writer).
- (void)addFileNameTitle:(const wchar_t *)fileName
{
	std::wstring str = L"  ";
	str += fileName;
	str += L"\r\n";

	[self setTextReadOnly:false];
	[self addGenericText:str.c_str()];
	[self setTextReadOnly:true];
	_lastFileHeaderPos = [_scintView execute:SCI_GETCURRENTPOS] - 2;

	_pMainFoundInfos->push_back(EmptyFoundInfo);
	_pMainMarkings->push_back(EmptySearchResultMarking);
	_previousLineNumber = -1;
}

// Finder::getHitsString (:5894) — "(1 hit)" / "(N hits)".
- (std::wstring)hitsString:(int)count
{
	if (count == 1)
		return L"(1 hit)";
	return L"(" + std::to_wstring(count) + L" hits)";
}

// Finder::addFileHitCount (:5958) — " (N hits)" into the file header.
- (void)addFileHitCount:(int)count
{
	std::wstring text = L" ";
	text += [self hitsString:count];
	[self setTextReadOnly:false];
	[self insertGenericTextFrom:_lastFileHeaderPos text:text.c_str()];
	[self setTextReadOnly:true];
	++_nbFoundFiles;
}

// Finder::addSearchResultInfo (:5968) — the summary inserted into the
// search header line.
- (void)addSearchResultInfo:(int)count
		    countSearched:(int)countSearched
searchedEntireNotSelection:(bool)searchedEntireNotSelection
		    findOptions:(const FindOption *)pFindOpt
{
	const std::wstring nbResStr = commafyInt(count);
	const std::wstring nbFoundFilesStr = commafyInt(_nbFoundFiles);
	const std::wstring nbSearchedFilesStr = commafyInt(countSearched);

	// The reference builds the localized template; the port ships the
	// default strings (NativeLangSpeaker arrives with the localization
	// phase), keeping the exact grammar:
	//   "(N hits in M files of K searched)" / selections variant.
	std::wstring text = L"(" + nbResStr + L" " + (count == 1 ? L"hit" : L"hits") +
		L" in " + nbFoundFilesStr + L" " +
		(std::wstring(searchedEntireNotSelection ? L"file" : L"selection") +
			(_nbFoundFiles != 1 ? L"s" : L"")) +
		L" of " + nbSearchedFilesStr + L" searched)";

	std::wstring searchModeText;
	if (pFindOpt->_searchType == FindExtended)
		searchModeText += L"Extended";
	else if (pFindOpt->_searchType == FindRegex)
	{
		searchModeText += L"RegEx";
		if (pFindOpt->_dotMatchesNewline) searchModeText += L".";
	}
	else
		searchModeText += L"Normal";

	std::wstring searchOptionsText;
	if (pFindOpt->_isMatchCase)
		searchOptionsText += L"Case";
	if (pFindOpt->_isWholeWord)
	{
		if (!searchOptionsText.empty()) searchOptionsText += L"/";
		searchOptionsText += L"Word";
	}

	if (!searchOptionsText.empty()) searchModeText += L": ";

	text += L" [" + searchModeText + searchOptionsText + L"]";

	// _isMatchLineNumber (the Find-in-Finder line filter) — the deferred
	// dialog never sets it here; kept for grammar completeness.
	if (pFindOpt->_isMatchLineNumber)
		text += L" - Line Filter Mode: only display the filtered results";

	[self setTextReadOnly:false];
	[self insertGenericTextFrom:_lastSearchHeaderPos text:text.c_str()];
	[self setTextReadOnly:true];
}

// Finder::foundLine (:6046-6125) — the result line text. Returns the UTF-8
// bytes to append ("" when the hit merges into the previous entry).
- (std::string)foundLine:(const FoundInfo *)fi
			   markingLine:(const SearchResultMarkingLine *)markingLineIn
				foundline:(const wchar_t *)foundline
			foundLineLen:(size_t)foundLineLen
		 totalLineNumber:(size_t)totalLineNumber
{
	const FoundInfo &fInfo = *fi;
	SearchResultMarkingLine miLine = *markingLineIn;   // the reference copies

	bool isRepeatedLine = false;
	const NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	// :6051-6067 same-line merge bookkeeping.
	if (nppGUI._finderShowOnlyOneEntryPerFoundLine)
	{
		if (_previousLineNumber == -1)
			_previousLineNumber = fInfo._lineNumber;
		else if (_previousLineNumber == static_cast<intptr_t>(fInfo._lineNumber))
			isRepeatedLine = true;
		else
			_previousLineNumber = fInfo._lineNumber;
	}

	// :6069-6084 "\tLine <right-aligned N>: " header.
	std::wstring headerStr = L"\t";
	headerStr += _prefixLineStr;
	headerStr += L" ";

	const size_t totalLineNumberDigit = static_cast<size_t>(nbDigitsFromNbLines(totalLineNumber) + 1);
	const size_t currentLineNumberDigit = static_cast<size_t>(nbDigitsFromNbLines(fInfo._lineNumber) + 1);

	std::wstring lineNumberStr;
	lineNumberStr.append(totalLineNumberDigit - currentLineNumberDigit, ' ');
	lineNumberStr.append(std::to_wstring(fInfo._lineNumber));
	headerStr += lineNumberStr;
	headerStr += L": ";

	// :6086-6087 the hit segment shifts past the header (wchar offsets).
	miLine._segmentPostions[0].first += static_cast<intptr_t>(headerStr.length());
	miLine._segmentPostions[0].second += static_cast<intptr_t>(headerStr.length());

	headerStr += std::wstring(foundline, foundLineLen);

	// :6089-6091 wchar2char(SC_CP_UTF8, &first, &second, ..., &outLen):
	// UTF-8 conversion with the marker offsets translated (the port's
	// documented offset-conversion helper, NppCommon).
	intptr_t first = miLine._segmentPostions[0].first;
	intptr_t second = miLine._segmentPostions[0].second;
	nppWcharOffsetsToUtf8Offsets(headerStr.c_str(), static_cast<int>(headerStr.length()),
	                             &first, &second);
	const std::string text2AddUtf8 = wstring2string(headerStr);
	const int text2AddUtf8Len = static_cast<int>(text2AddUtf8.size());

	// :6094-6103 the repeated-line merge (whole line fits, or the cut line
	// still shows the segment).
	if (isRepeatedLine &&
		((text2AddUtf8Len < SC_SEARCHRESULT_LINEBUFFERMAXLENGTH) ||
		 ((text2AddUtf8Len >= SC_SEARCHRESULT_LINEBUFFERMAXLENGTH) &&
		  (second < SC_SEARCHRESULT_LINEBUFFERMAXLENGTH))))
	{
		_pMainMarkings->back()._segmentPostions.push_back(std::pair<intptr_t, intptr_t>(first, second));
		_pMainFoundInfos->back()._ranges.push_back(fInfo._ranges.back());
		return std::string();
	}

	// :6105-6124 default mode: push the entry, cut over-long lines at a
	// UTF-8 boundary and append " ...\r\n".
	_pMainFoundInfos->push_back(fInfo);

	std::string result = text2AddUtf8;
	int resultLen = text2AddUtf8Len;
	if (resultLen >= SC_SEARCHRESULT_LINEBUFFERMAXLENGTH)
	{
		const char endOfLongLine[] = " ...\r\n";
		const size_t lenEndOfLongLine = strlen(endOfLongLine);
		size_t cut = SC_SEARCHRESULT_LINEBUFFERMAXLENGTH - lenEndOfLongLine - 1;

		while (cut > 0 && !Utf8::isValid(&result[cut], static_cast<int>(result.size() - cut)))
			cut--;

		memcpy(&result[cut], endOfLongLine, lenEndOfLongLine + 1);
		resultLen = static_cast<int>(cut + lenEndOfLongLine);
	}

	miLine._segmentPostions[0] = std::pair<intptr_t, intptr_t>(first, second);
	_pMainMarkings->push_back(miLine);

	return std::string(result.c_str(), resultLen);
}

// The batch flush (the reference's setFinderReadOnly(false) + SCI_ADDTEXT +
// (true) pair, :3679-3682 and the :3878-3882 tail).
- (void)addText:(const char *)utf8 len:(size_t)len
{
	[self setTextReadOnly:false];
	[_scintView execute:SCI_ADDTEXT withW:len withL:(sptr_t)(uintptr_t)utf8];
	[self setTextReadOnly:true];
}

// Finder::beginNewFilesSearch's tail is folded into
// beginNewFilesSearchWithSearchName above; finishFilesSearch merges the two
// buffers back (:6285-6316).
- (void)finishFilesSearch:(int)count
		    countSearched:(int)searchedCount
searchedEntireNotSelection:(bool)searchedEntireNotSelection
		    findOptions:(const FindOption *)pFindOpt
{
	std::vector<FoundInfo> *pOldFoundInfos = _pMainFoundInfos == &_foundInfos1 ? &_foundInfos2 : &_foundInfos1;
	std::vector<SearchResultMarkingLine> *pOldMarkings = _pMainMarkings == &_markings1 ? &_markings2 : &_markings1;

	pOldFoundInfos->insert(pOldFoundInfos->begin(), _pMainFoundInfos->begin(), _pMainFoundInfos->end());
	pOldMarkings->insert(pOldMarkings->begin(), _pMainMarkings->begin(), _pMainMarkings->end());
	_pMainFoundInfos->clear();
	_pMainMarkings->clear();
	_pMainFoundInfos = pOldFoundInfos;
	_pMainMarkings = pOldMarkings;

	// :6299-6302 the lexer's colouring source (the pointer stays valid while
	// the next search fills the OTHER buffer — same invariant as Windows).
	_markingsStruct._length = static_cast<long>(_pMainMarkings->size());
	if (_pMainMarkings->size() > 0)
		_markingsStruct._markings = &((*_pMainMarkings)[0]);

	[self addSearchResultInfo:count
	              countSearched:searchedCount
	 searchedEntireNotSelection:searchedEntireNotSelection
	                findOptions:pFindOpt];

	[_scintView execute:SCI_SETSEL withW:0 withL:0];

	// :6307-6311 SCI_SETILEXER resets @MarkingsStruct — re-send it, then
	// fold=1 (the searchResult lexer's fold property).
	[self installMarkingsProperty];
	[_scintView execute:SCI_SETPROPERTY withW:(uptr_t)(uintptr_t)"fold"
	              withL:(sptr_t)(uintptr_t)"1"];

	_previousLineNumber = -1;
}

// ---------------------------------------------------------------------------
// Operations (context menu / keys)
// ---------------------------------------------------------------------------

// Finder::removeAll (:6127).
- (void)removeAll
{
	_pMainFoundInfos->clear();
	_pMainMarkings->clear();
	[self setTextReadOnly:false];
	[_scintView execute:SCI_CLEARALL];
	[self setTextReadOnly:true];
}

// WM_DOOPEN hop (see gotoFoundLine's note).
- (BOOL)openPath:(const std::wstring &)path
{
	if (!_dispatcher || !_viewManager)
		return NO;
	const BufferID id = [_dispatcher doOpen:path];
	if (id == BUFFER_INVALID)
		return NO;
	return [_viewManager switchToFile:id] ? YES : NO;
}

// Finder::openAll (:6136).
- (void)openAll
{
	for (const std::wstring &path : [self getResultFilePaths:YES])
		[self openPath:path];
}

// Finder::copyPathnames (:6146).
- (void)copyPathnames
{
	std::wstring toClipboard;
	for (const std::wstring &path : [self getResultFilePaths:YES])
		toClipboard += path + L"\r\n";
	if (!toClipboard.empty())
		nppStr2Clipboard(toClipboard);
}

// Finder::isLineActualSearchResult (:6188).
+ (BOOL)isLineActualSearchResult:(const std::wstring &)s
{
	return s.find(L"\t") == 0;
}

// Finder::prepareStringForClipboard (:6195) — "\tLine 3: text" → "text".
- (std::wstring)prepareStringForClipboard:(const std::wstring &)s
{
	std::wstring r = stringReplace(s, L"\r", L"");
	r = stringReplace(r, L"\n", L"");
	const size_t firstColon = r.find(L':');
	if (firstColon == std::wstring::npos)
		return r;	// should never happen (the reference asserts)
	return r.substr(2 + firstColon);
}

// Finder::copy (:6216) — "Copy Selected Line(s)" (dedup + prefix strip).
- (void)copyLines
{
	const std::pair<size_t, size_t> lineRange = [_scintView getSelectionLinesRange:-1];
	size_t fromLine = lineRange.first;
	size_t toLine = lineRange.second;

	if ([_scintView execute:SCI_GETSELECTIONEMPTY] || fromLine == toLine)
	{
		const intptr_t selectedLineFoldLevel = [_scintView execute:SCI_GETFOLDLEVEL withW:fromLine] & SC_FOLDLEVELNUMBERMASK;
		if (selectedLineFoldLevel != kResultLevel)
		{
			// caret on a search/file header — the last result line under it
			toLine = static_cast<size_t>([_scintView execute:SCI_GETLASTCHILD withW:fromLine withL:selectedLineFoldLevel]);
			const intptr_t toLineFoldLevel = [_scintView execute:SCI_GETFOLDLEVEL withW:toLine] & SC_FOLDLEVELNUMBERMASK;
			if (toLineFoldLevel != kResultLevel)
				return;		// zero hits — nothing to copy
		}
	}

	std::vector<std::wstring> lines;
	std::wstring previousResultLineStr;
	for (size_t line = fromLine; line <= toLine; ++line)
	{
		std::wstring lineStr = [_scintView getLine:line];
		if ([[self class] isLineActualSearchResult:lineStr])
		{
			if (lineStr != previousResultLineStr)
			{
				previousResultLineStr = lineStr;
				lines.push_back([self prepareStringForClipboard:lineStr]);
			}
		}
	}
	std::wstring toClipboard;
	stringJoin(lines, L"\r\n", toClipboard);
	toClipboard += L"\r\n";
	nppStr2Clipboard(toClipboard);
}

- (void)copyVerbatim
{
	[_scintView execute:SCI_COPY];
}

- (void)selectAllText
{
	[_scintView execute:SCI_SELECTALL];
}

// NPPM_INTERNAL_SCINTILLAFINDER(U)NCOLLAPSE (:6414-6426).
- (void)foldAll:(BOOL)expand
{
	[_scintView foldAll:expand];
}

// Finder::wrapLongLinesToggle (:6160).
- (void)wrapLongLinesToggle
{
	_longLinesAreWrapped = !_longLinesAreWrapped;
	[_scintView wrap:_longLinesAreWrapped];

	// :6166 — only the original (non-volatile) finder persists the setting;
	// a "Find in these search results" panel toggles locally (Phase 29).
	if (!_canBeVolatiled)
		NppParameters::getInstance().getNppGUI()._finderLinesAreCurrentlyWrapped = _longLinesAreWrapped;
}

// Finder::purgeToggle (:6173).
- (void)purgeToggle
{
	_purgeBeforeEverySearch = !_purgeBeforeEverySearch;
	if (!_canBeVolatiled)   // :6179 — same original-only persistence
		NppParameters::getInstance().getNppGUI()._finderPurgeBeforeEverySearch = _purgeBeforeEverySearch;
}

- (BOOL)wrapLongLinesChecked { return _longLinesAreWrapped; }
- (BOOL)purgeBeforeEverySearchChecked { return _purgeBeforeEverySearch; }
- (BOOL)purgeBeforeEverySearch { return _purgeBeforeEverySearch; }

// Finder::deleteResult (:693-736) — Delete on a header (whole fold) or a
// result line, keeping the found-info vector in sync with the document.
- (void)deleteResult
{
	const intptr_t currentPos = [_scintView execute:SCI_GETCURRENTPOS];
	const intptr_t lno = [_scintView execute:SCI_LINEFROMPOSITION withW:currentPos];
	const intptr_t start = [_scintView execute:SCI_POSITIONFROMLINE withW:lno];
	const intptr_t end = [_scintView execute:SCI_GETLINEENDPOSITION withW:lno];
	if (start + 2 >= end)
		return;	// avoid empty lines

	// :702-705 restore the searchResult lexer if it was reset to null (the
	// reference's GotoFoundLine guard — kept verbatim).
	if ([_scintView execute:SCI_GETLEXER] == SCLEX_NULL)
		[self installSearchResultLexer];

	if ([_scintView execute:SCI_GETFOLDLEVEL withW:lno] & SC_FOLDLEVELHEADERFLAG)	// delete a folder
	{
		const intptr_t endline = [_scintView execute:SCI_GETLASTCHILD withW:lno withL:-1] + 1;
		if (static_cast<size_t>(endline) > _pMainFoundInfos->size())
			return;

		_pMainFoundInfos->erase(_pMainFoundInfos->begin() + lno,
		                        _pMainFoundInfos->begin() + endline);
		_pMainMarkings->erase(_pMainMarkings->begin() + lno,
		                      _pMainMarkings->begin() + endline);

		const intptr_t end2 = [_scintView execute:SCI_POSITIONFROMLINE withW:endline];
		[_scintView execute:SCI_SETSEL withW:start withL:end2];
		[self setTextReadOnly:false];
		[_scintView execute:SCI_CLEAR];
		[self setTextReadOnly:true];
	}
	else	// delete one line
	{
		if (lno < 0 || static_cast<size_t>(lno) >= _pMainFoundInfos->size())
			return;

		_pMainFoundInfos->erase(_pMainFoundInfos->begin() + lno);
		_pMainMarkings->erase(_pMainMarkings->begin() + lno);

		[self setTextReadOnly:false];
		[_scintView execute:SCI_LINEDELETE];
		[self setTextReadOnly:true];
	}
	_markingsStruct._length = static_cast<long>(_pMainMarkings->size());
}

// ---------------------------------------------------------------------------
// Navigation (Finder :639-1097)
// ---------------------------------------------------------------------------

// Finder::gotoFoundLine (:639-692).
- (std::pair<intptr_t, intptr_t>)gotoFoundLine:(size_t)nOccurrence
{
	const std::pair<intptr_t, intptr_t> emptyResult(0, 0);

	const intptr_t currentPos = [_scintView execute:SCI_GETCURRENTPOS];
	const intptr_t lno = [_scintView execute:SCI_LINEFROMPOSITION withW:currentPos];
	const intptr_t start = [_scintView execute:SCI_POSITIONFROMLINE withW:lno];
	const intptr_t end = [_scintView execute:SCI_GETLINEENDPOSITION withW:lno];

	if (start + 2 >= end)
		return emptyResult;	// avoid empty lines

	if ([_scintView execute:SCI_GETFOLDLEVEL withW:lno] & SC_FOLDLEVELHEADERFLAG)
	{
		[_scintView execute:SCI_TOGGLEFOLD withW:lno];
		return emptyResult;
	}

	if (lno < 0 || static_cast<size_t>(lno) >= _pMainFoundInfos->size())
		return emptyResult;

	const FoundInfo &fInfo = (*_pMainFoundInfos)[lno];
	const SearchResultMarkingLine &markingLine = (*_pMainMarkings)[lno];

	// :661 Switch to another document (WM_DOOPEN = doOpen + switchToFile,
	// NppBigSwitch.cpp:580) + the _positionRestoreNeeded reset (:663).
	if (![self openPath:fInfo._fullPath])
		return emptyResult;
	if (_viewManager)
		[_viewManager.editView setPositionRestoreNeeded:NO];

	size_t index = 0;
	if (nOccurrence > 0)
	{
		index = nOccurrence - 1;
	}
	else	// derive the occurrence from the caret's in-line position
	{
		const intptr_t currentPosInLine = currentPos - start;
		for (const std::pair<intptr_t, intptr_t> &range : markingLine._segmentPostions)
		{
			if (range.first <= currentPosInLine && currentPosInLine <= range.second)
				break;
			++index;
		}
	}

	if (index >= fInfo._ranges.size())
		index = 0;

	// :687 displaySectionCentered on the freshly opened document.
	if (_viewManager)
	{
		NppEditorView *editView = [_viewManager editView];
		Searching::displaySectionCentered(static_cast<size_t>(fInfo._ranges[index].first),
		                                  static_cast<size_t>(fInfo._ranges[index].second),
		                                  [editView nppEngine]);
	}

	return markingLine._segmentPostions[index];
}

- (std::pair<intptr_t, intptr_t>)gotoFoundLine
{
	return [self gotoFoundLine:0];
}

// Finder::getCurrentPosInLineInfo (:821-889).
typedef NS_ENUM(NSInteger, NppFinderPosStatus) {
	NppFinderPosInfront,
	NppFinderPosBetween,
	NppFinderPosInside,
	NppFinderPosBehind,
};

- (NppFinderPosStatus)currentPosInLineInfo:(intptr_t)currentPosInLine
			   markingLine:(const SearchResultMarkingLine &)markingLine
			   auxiliaryInfo:(intptr_t *)auxiliaryInfo
{
	NppFinderPosStatus status = NppFinderPosInfront;
	*auxiliaryInfo = -1;

	size_t count = 0;
	intptr_t lastEnd = 0;
	const intptr_t selStart = [_scintView execute:SCI_GETSELECTIONSTART];
	const intptr_t selEnd = [_scintView execute:SCI_GETSELECTIONEND];
	const bool hasSel = (selEnd - selStart) != 0;

	for (const std::pair<intptr_t, intptr_t> &range : markingLine._segmentPostions)
	{
		++count;

		if (lastEnd <= currentPosInLine && currentPosInLine < range.first)
		{
			if (count == 1)
			{
				status = NppFinderPosInfront;
			}
			else
			{
				status = NppFinderPosBetween;
				*auxiliaryInfo = count - 1;
			}
			break;
		}

		if (range.first <= currentPosInLine && currentPosInLine <= range.second)
		{
			if (currentPosInLine == range.first && !hasSel && count == 1)
				status = NppFinderPosInfront;
			else if (currentPosInLine == range.first && !hasSel)
			{
				status = NppFinderPosBetween;
				*auxiliaryInfo = count - 1;
			}
			else if (currentPosInLine == range.second && !hasSel)
			{
				status = NppFinderPosBetween;
				*auxiliaryInfo = count;
			}
			else
			{
				status = NppFinderPosInside;
				*auxiliaryInfo = count;
			}
			break;
		}

		if (range.second < currentPosInLine)
		{
			if (markingLine._segmentPostions.size() == count)
			{
				status = NppFinderPosBehind;
				*auxiliaryInfo = count;
				break;
			}
		}

		lastEnd = range.second;
	}

	return status;
}

// Finder::anchorWithNoHeaderLines (:891-911).
- (void)anchorWithNoHeaderLines:(intptr_t *)currentL
			  initLine:(intptr_t)initL
			 minLine:(intptr_t)minL
			 maxLine:(intptr_t)maxL
			 direction:(int)direction
{
	if (*currentL > maxL && direction == 0)
		*currentL = minL;

	while ([_scintView execute:SCI_GETFOLDLEVEL withW:*currentL] & SC_FOLDLEVELHEADERFLAG)
	{
		*currentL += direction == -1 ? -1 : 1;

		if (*currentL > maxL)
			*currentL = minL;
		else if (*currentL < minL)
			*currentL = maxL;

		if (*currentL == initL)
			break;
	}

	const intptr_t extremityAbsoltePos =
		[_scintView execute:direction == -1 ? SCI_GETLINEENDPOSITION : SCI_POSITIONFROMLINE
		                withW:*currentL];
	[_scintView execute:SCI_SETSEL withW:extremityAbsoltePos withL:extremityAbsoltePos];
}

// Finder::gotoNextFoundResult (:913-1097) — F4 next (0/1) / previous (-1).
- (void)gotoNextFoundResult:(int)direction
{
	const intptr_t currentPos0 = [_scintView execute:SCI_GETCURRENTPOS];
	intptr_t lno = [_scintView execute:SCI_LINEFROMPOSITION withW:currentPos0];
	const intptr_t total_lines = [_scintView execute:SCI_GETLINECOUNT];
	if (total_lines <= 1)
		return;

	const intptr_t lineStartAbsPos0 = [_scintView execute:SCI_POSITIONFROMLINE withW:lno];
	intptr_t currentPos = currentPos0;
	intptr_t currentPosInLine = currentPos - lineStartAbsPos0;

	const intptr_t init_lno = lno;
	const intptr_t max_lno = [_scintView execute:SCI_GETLASTCHILD withW:lno withL:kSearchHeaderLevel];

	if (max_lno > total_lines - 2)
		return;

	int level = static_cast<int>([_scintView execute:SCI_GETFOLDLEVEL withW:lno] & SC_FOLDLEVELNUMBERMASK);
	intptr_t min_lno = lno;
	while (level-- >= static_cast<int>(kFileHeaderLevel))
	{
		min_lno = [_scintView execute:SCI_GETFOLDPARENT withW:min_lno];
		if (min_lno < 0)
			break;	// the reference asserts; the port bails like the guard below
	}

	if (min_lno < 0)
		min_lno = lno;	// when lno is a search header line

	if (min_lno > max_lno)
		min_lno = lno;	// PORT robustness (the reference asserts min <= max)

	if (lno > max_lno && direction == 0)
		lno = min_lno;
	else if (lno < min_lno)
		lno = max_lno;

	// skip header lines
	while ([_scintView execute:SCI_GETFOLDLEVEL withW:lno] & SC_FOLDLEVELHEADERFLAG)
	{
		lno += direction == -1 ? -1 : 1;

		if (lno > max_lno)
			lno = min_lno;
		else if (lno < min_lno)
			lno = max_lno;

		if (lno == init_lno)
			break;
	}

	if (lno != init_lno)
	{
		const intptr_t extremityAbsoltePos =
			[_scintView execute:direction == -1 ? SCI_GETLINEENDPOSITION : SCI_POSITIONFROMLINE
			                withW:lno];
		[_scintView execute:SCI_SETSEL withW:extremityAbsoltePos withL:extremityAbsoltePos];
		currentPos = extremityAbsoltePos;
		const intptr_t start = [_scintView execute:SCI_POSITIONFROMLINE withW:lno];
		currentPosInLine = currentPos - start;
	}

	if (lno < 0 || static_cast<size_t>(lno) >= _pMainMarkings->size())
		return;	// PORT robustness (the reference indexes blind)

	size_t occurrenceNumberInLine_base1 = 0;
	const SearchResultMarkingLine &markingLine = (*_pMainMarkings)[lno];

	intptr_t auxiliaryInfo = -1;
	const NppFinderPosStatus cpili = [self currentPosInLineInfo:currentPosInLine
	                                               markingLine:markingLine
	                                            auxiliaryInfo:&auxiliaryInfo];

	if (direction == 0)	// Next
	{
		switch (cpili)
		{
			case NppFinderPosInfront:
			{
				if (markingLine._segmentPostions.empty())
					return;

				if (markingLine._segmentPostions[0].second < SC_SEARCHRESULT_LINEBUFFERMAXLENGTH)
					occurrenceNumberInLine_base1 = 1;	// the occurrence is displayed
				else
				{
					lno++;
					[self anchorWithNoHeaderLines:&lno initLine:init_lno minLine:min_lno maxLine:max_lno direction:direction];
					occurrenceNumberInLine_base1 = 1;
				}
			}
			break;

			case NppFinderPosBetween:
			case NppFinderPosInside:
			{
				occurrenceNumberInLine_base1 = static_cast<size_t>(auxiliaryInfo) + 1;
				if (occurrenceNumberInLine_base1 > markingLine._segmentPostions.size())
				{
					lno++;
					[self anchorWithNoHeaderLines:&lno initLine:init_lno minLine:min_lno maxLine:max_lno direction:direction];
					occurrenceNumberInLine_base1 = 1;
				}
			}
			break;

			case NppFinderPosBehind:
			{
				lno++;
				[self anchorWithNoHeaderLines:&lno initLine:init_lno minLine:min_lno maxLine:max_lno direction:direction];
				occurrenceNumberInLine_base1 = 1;
			}
			break;
		}
	}
	else if (direction == -1)	// Previous
	{
		switch (cpili)
		{
			case NppFinderPosInfront:
			{
				lno--;
				if (lno < 0)
					return;
				[self anchorWithNoHeaderLines:&lno initLine:init_lno minLine:min_lno maxLine:max_lno direction:direction];
				const SearchResultMarkingLine &newMarkingLine = (*_pMainMarkings)[lno];
				occurrenceNumberInLine_base1 = newMarkingLine._segmentPostions.size();
			}
			break;

			case NppFinderPosBetween:
				occurrenceNumberInLine_base1 = static_cast<size_t>(auxiliaryInfo);
				break;

			case NppFinderPosInside:
			{
				if (auxiliaryInfo > 1)
					occurrenceNumberInLine_base1 = static_cast<size_t>(auxiliaryInfo) - 1;
				else
				{
					lno--;
					if (lno < 0)
						return;
					[self anchorWithNoHeaderLines:&lno initLine:init_lno minLine:min_lno maxLine:max_lno direction:direction];
					const SearchResultMarkingLine &newMarkingLine = (*_pMainMarkings)[lno];
					occurrenceNumberInLine_base1 = newMarkingLine._segmentPostions.size();
				}
			}
			break;

			case NppFinderPosBehind:
				occurrenceNumberInLine_base1 = static_cast<size_t>(auxiliaryInfo);
				break;
		}
	}
	else
		return;	// invalid direction

	[_scintView execute:SCI_ENSUREVISIBLE withW:lno];
	const std::pair<intptr_t, intptr_t> newPos = [self gotoFoundLine:occurrenceNumberInLine_base1];

	const intptr_t lineStartAbsPos = [_scintView execute:SCI_POSITIONFROMLINE withW:lno];
	intptr_t lineEndAbsPos = [_scintView execute:SCI_GETLINEENDPOSITION withW:lno];

	const intptr_t begin = newPos.first + lineStartAbsPos;
	intptr_t end = newPos.second + lineStartAbsPos;

	if (end > lineEndAbsPos)
		end = lineEndAbsPos;

	if (begin < end)
	{
		[_scintView execute:SCI_SETSEL withW:begin withL:end];
		[_scintView execute:SCI_SCROLLRANGE withW:begin withL:end];
	}
}

// Finder::getResultFilePaths (:738-781).
- (std::vector<std::wstring>)getResultFilePaths:(BOOL)onlyInSelectedText
{
	size_t fromLine = 0, toLine = 0;

	if (onlyInSelectedText)
	{
		const std::pair<size_t, size_t> lineRange = [_scintView getSelectionLinesRange:-1];
		fromLine = lineRange.first;
		toLine = lineRange.second;
	}
	else
	{
		toLine = static_cast<size_t>([_scintView execute:SCI_GETLINECOUNT]) - 1;
	}

	const size_t len = _pMainFoundInfos->size();
	std::vector<std::wstring> paths;

	for (size_t line = fromLine; line <= toLine; ++line)
	{
		const intptr_t lineFoldLevel = [_scintView execute:SCI_GETFOLDLEVEL withW:line] & SC_FOLDLEVELNUMBERMASK;
		if (lineFoldLevel == kFileHeaderLevel)
		{
			// file header lines carry no path — look into the next line
			// (only the selection's last line needs the hop)
			if (line == toLine)
				++line;
		}

		if (line < len)
		{
			std::wstring &path2add = (*_pMainFoundInfos)[line]._fullPath;
			if (!path2add.empty())
			{
				if (std::find(paths.begin(), paths.end(), path2add) == paths.end())
					paths.push_back(path2add);
			}
		}
	}

	return paths;
}

// Finder::canFind (:787-802) — the "Search only in found lines" gate
// (Phase 29): scan the source panel's live found-infos forward from the
// cursor; a hit on the same file and line answers YES and leaves the
// cursor on that entry (the reference advances *indexToStartFrom only on
// the match — the per-file monotonic walk of the original).
- (BOOL)canFindPath:(const wchar_t *)fileName
         lineNumber:(size_t)lineNumber
    indexToStartFrom:(size_t *)indexToStartFrom
{
	const size_t len = _pMainFoundInfos->size();
	for (size_t i = *indexToStartFrom; i < len; ++i)
	{
		if ((*_pMainFoundInfos)[i]._fullPath == fileName)
		{
			if (lineNumber == (*_pMainFoundInfos)[i]._lineNumber)
			{
				*indexToStartFrom = i;
				return YES;
			}
		}
	}
	return NO;
}

// ---------------------------------------------------------------------------
// Focus / visibility
// ---------------------------------------------------------------------------

// focusOnFinder (FindReplaceDlg.h:371) — display() + grabFocus.
- (void)focusOn
{
	[_docking showDockablePanel:self visible:YES];
	[_scintView grabFocus];
}

// Finder::display(true) — show without stealing focus (findAllIn no-hits
// branch :4051-4055).
- (void)showPanel
{
	[_docking showDockablePanel:self visible:YES];
}

// Finder::display(false) (Escape / NPPM_INTERNAL_REMOVEFINDER :6408-6412).
- (void)hidePanel
{
	[_docking showDockablePanel:self visible:NO];
}

// IDM_FOCUS_ON_FOUND_RESULTS' GetFocus() == getHFindResults() test.
- (BOOL)hasKeyboardFocus
{
	NSResponder *fr = [NSApp keyWindow].firstResponder;
	if (!fr || fr == [NSApp keyWindow])
		return NO;
	if (![fr isKindOfClass:[NSView class]])
		return NO;
	return [(NSView *)fr isDescendantOf:_scintView];
}

// ---------------------------------------------------------------------------
// Key handlers (FinderProc :5190-5230) + double-click (notify :590-624)
// ---------------------------------------------------------------------------

// VK_RETURN: gotoFoundLine + select the hit segment in the result line.
- (void)enterKeyPressed
{
	const std::pair<intptr_t, intptr_t> newPos = [self gotoFoundLine:0];

	const intptr_t currentPos = [_scintView execute:SCI_GETCURRENTPOS];
	const intptr_t lno = [_scintView execute:SCI_LINEFROMPOSITION withW:currentPos];
	const intptr_t lineStartAbsPos = [_scintView execute:SCI_POSITIONFROMLINE withW:lno];
	intptr_t lineEndAbsPos = [_scintView execute:SCI_GETLINEENDPOSITION withW:lno];

	const intptr_t begin = newPos.first + lineStartAbsPos;
	intptr_t end = newPos.second + lineStartAbsPos;

	if (end > lineEndAbsPos)
		end = lineEndAbsPos;

	// :5210-5211 — the reference sets the selection unconditionally here
	// (the begin < end guard exists only in the double-click branch).
	[_scintView execute:SCI_SETSEL withW:begin withL:end];
	[_scintView execute:SCI_SCROLLRANGE withW:begin withL:end];
}

// VK_ESCAPE: hide the panel.
- (void)escapeKeyPressed
{
	[self hidePanel];
}

- (void)deleteKeyPressed
{
	[self deleteResult];
}

// Finder::notify SCN_DOUBLECLICK (:590-624) + SCN_PAINTED grabFocus (:627-
// 632 — the reference returns focus to the edit view after the double-click;
// the port does it right after the open instead of via the paint trick).
- (void)handleScintillaNotification:(NSNotification *)note
{
	const NSInteger code = [note.userInfo[@"code"] integerValue];
	if (code != SCN_DOUBLECLICK)
		return;

	intptr_t pos = static_cast<intptr_t>([note.userInfo[@"position"] longLongValue]);
	if (pos == INVALID_POSITION)
	{
		const intptr_t currentPos = [_scintView execute:SCI_GETCURRENTPOS];
		const intptr_t line = [_scintView execute:SCI_LINEFROMPOSITION withW:currentPos];
		pos = [_scintView execute:SCI_GETLINEENDPOSITION withW:line];
	}
	[_scintView execute:SCI_SETSEL withW:pos withL:pos];

	const std::pair<intptr_t, intptr_t> newPos = [self gotoFoundLine:0];

	const intptr_t lineStartAbsPos = [_scintView execute:SCI_POSITIONFROMLINE withW:pos];
	intptr_t lineEndAbsPos = [_scintView execute:SCI_GETLINEENDPOSITION withW:pos];

	const intptr_t begin = newPos.first + lineStartAbsPos;
	intptr_t end = newPos.second + lineStartAbsPos;

	if (end > lineEndAbsPos)
		end = lineEndAbsPos;

	if (begin < end)
	{
		[_scintView execute:SCI_SETSEL withW:begin withL:end];
		[_scintView execute:SCI_SCROLLRANGE withW:begin withL:end];
	}

	// SCN_PAINTED branch: (*_ppEditView)->grabFocus() — focus the document
	// the double-click just opened (FinderProc/notify keep it there).
	if (_viewManager)
		[_viewManager.editView grabFocus];
}

// ---------------------------------------------------------------------------
// Context menu (Finder::WM_CONTEXTMENU :6487-6552)
// ---------------------------------------------------------------------------

- (NSMenu *)contextMenu
{
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Finder"];

	// Helper (the reference's MenuItemUnit vector → one NSMenuItem each).
	auto addItem = ^(NSString *title, SEL action, NSString *key) {
		NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:key];
		[item setTarget:self];
		[menu addItem:item];
		return item;
	};

	// "Find in these search results..." (:6513, NPPM_INTERNAL_FINDINFINDERDLG)
	// — on every panel; "Close these search results" (:6514-6516) only on
	// the volatile ones (the panels createFinder made for a Find-in-Finder
	// result — the main panel never gets it, Phase 29).
	addItem(@"Find in these search results...", @selector(cmFindInFinder:), @"");
	if (_canBeVolatiled)
		addItem(@"Close these search results", @selector(cmCloseThis:), @"");
	[menu addItem:[NSMenuItem separatorItem]];

	addItem(@"Fold all", @selector(cmFoldAll:), @"");
	addItem(@"Unfold all", @selector(cmUnfoldAll:), @"");
	[menu addItem:[NSMenuItem separatorItem]];

	NSMenuItem *copyVerbatim = addItem(@"Copy", @selector(cmCopyVerbatim:), @"c");
	copyVerbatim.keyEquivalentModifierMask = NSEventModifierFlagCommand;
	copyVerbatim.enabled = [_scintView execute:SCI_GETSELECTIONEMPTY] == 0;	// hasSomeSelectedText

	addItem(@"Copy Selected Line(s)", @selector(cmCopyLines:), @"");
	addItem(@"Copy Selected Pathname(s)", @selector(cmCopyPaths:), @"");

	NSMenuItem *selectAll = addItem(@"Select all", @selector(cmSelectAll:), @"a");
	selectAll.keyEquivalentModifierMask = NSEventModifierFlagCommand;

	NSMenuItem *clearAll = addItem(@"Clear all", @selector(cmClearAll:), @"");
	clearAll.enabled = !_canBeVolatiled;	// :6537 — volatile panels never clear

	[menu addItem:[NSMenuItem separatorItem]];

	addItem(@"Open Selected Pathname(s)", @selector(cmOpenAll:), @"");

	[menu addItem:[NSMenuItem separatorItem]];

	// configuration items go at the bottom (:6537-6541)
	NSMenuItem *wrapItem = addItem(@"Word wrap long lines", @selector(cmWrapToggle:), @"");
	wrapItem.state = _longLinesAreWrapped ? NSControlStateValueOn : NSControlStateValueOff;

	NSMenuItem *purgeItem = addItem(@"Purge for every search", @selector(cmPurgeToggle:), @"");
	purgeItem.enabled = !_canBeVolatiled;	// :6539
	purgeItem.state = (_purgeBeforeEverySearch && !_canBeVolatiled) ? NSControlStateValueOn : NSControlStateValueOff;	// :6540

	return menu;
}

- (void)cmFoldAll:(id)sender { [_scintView foldAll:NO]; }
- (void)cmUnfoldAll:(id)sender { [_scintView foldAll:YES]; }
- (void)cmCopyVerbatim:(id)sender { [self copyVerbatim]; }
- (void)cmCopyLines:(id)sender { [self copyLines]; }
- (void)cmCopyPaths:(id)sender { [self copyPathnames]; }
- (void)cmSelectAll:(id)sender { [self selectAllText]; }
- (void)cmClearAll:(id)sender { [self removeAll]; }
- (void)cmOpenAll:(id)sender { [self openAll]; }
- (void)cmWrapToggle:(id)sender { [self wrapLongLinesToggle]; }
- (void)cmPurgeToggle:(id)sender { [self purgeToggle]; }

// "Find in these search results..." (NPPM_INTERNAL_FINDINFINDERDLG :6513) —
// the dispatcher opens the Find-in-Finder dialog with self as the source.
- (void)cmFindInFinder:(id)sender
{
	[_dispatcher findInFinderFromPanel:self];
}

// "Close these search results" (NPPM_INTERNAL_REMOVEFINDER :6409) — a
// volatile panel removes itself from the docking area (the reference hides
// the dockable + marks it closed; the owner releases it).
- (void)cmCloseThis:(id)sender
{
	[_dispatcher removeFinderPanel:self];
}

- (void)setAddInfoHits:(int)hits
{
	const std::wstring hitsStr = [self hitsString:hits];
	_addInfo = [NSString stringWithUTF8String:wstring2string(hitsStr).c_str()];
	[_docking updateContainerInfo:self];
}

- (size_t)foundInfoCount
{
	return _pMainFoundInfos->size();
}

@end

// ---------------------------------------------------------------------------
// NppFinderSinkShim — the engine-facing forwarders.
// ---------------------------------------------------------------------------

void NppFinderSinkShim::addFileNameTitle(const wchar_t *fileName)
{
	[_owner addFileNameTitle:fileName];
}

std::string NppFinderSinkShim::foundLine(const FoundInfo &fi, const SearchResultMarkingLine &miLine,
                                         const wchar_t *foundline, size_t foundLineLen,
                                         size_t totalLineNumber)
{
	return [_owner foundLine:&fi markingLine:&miLine foundline:foundline
	               foundLineLen:foundLineLen totalLineNumber:totalLineNumber];
}

void NppFinderSinkShim::addFileHitCount(int count)
{
	[_owner addFileHitCount:count];
}

void NppFinderSinkShim::addText(const char *utf8, size_t len)
{
	[_owner addText:utf8 len:len];
}

bool NppFinderGateShim::canFind(const wchar_t *fileName, size_t lineNumber,
                                size_t *indexToStartFrom) const
{
	return [_owner canFindPath:fileName lineNumber:lineNumber
	           indexToStartFrom:indexToStartFrom] ? true : false;
}
