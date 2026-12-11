// NppEditorSelfTest.mm — see NppEditorSelfTest.h.
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#import "NppEditorSelfTest.h"

#import "NppEditorView.h"

@implementation NppEditorSelfTestResult
- (instancetype)init
{
	self = [super init];
	if (self)
	{
		passed = 0;
		failed = 0;
		failures = [NSMutableArray new];
	}
	return self;
}
- (BOOL)allPassed { return failed == 0; }
@end

namespace
{
	struct Checker
	{
		NppEditorSelfTestResult *r;

		void check(BOOL cond, NSString *what)
		{
			if (cond)
				r->passed++;
			else
			{
				r->failed++;
				[r->failures addObject:[@"  FAIL: " stringByAppendingString:what]];
			}
		}
	};

	// UTF-8 byte offset helper: Scintilla positions are UTF-8 bytes, so tests
	// must not assume 1 char == 1 byte.
	NSInteger byteLen(NSString *s)
	{
		const char *u = [s UTF8String];
		return u ? (NSInteger)strlen(u) : 0;
	}
}

NppEditorSelfTestResult *NppEditorSelfTest(void)
{
	NppEditorSelfTestResult *res = [NppEditorSelfTestResult new];
	Checker c{res};

	// Scratch editor, never added to a window.
	NppEditorView *ed = [[NppEditorView alloc] initWithFrame:NSMakeRect(0, 0, 400, 200)];

	// "hello wörld" — 'ö' is 2 UTF-8 bytes (tests char-vs-byte accounting).
	NSString *const base = @"hello wörld\nsecond line\nthird\n";
	const NSInteger baseBytes = byteLen(base);              // 34
	const NSInteger line2Start = byteLen(@"hello wörld\n"); // 13

	// ---- text API ----------------------------------------------------------
	[ed setText:base];
	// SCI_SETTEXT is itself an undoable action; Notepad++ clears the stack
	// after loading a buffer (NppIO does this), so the test does the same to
	// establish a clean baseline.
	[ed emptyUndoBuffer];
	c.check([ed getCurrentDocLen] == (size_t)baseBytes, @"getCurrentDocLen == UTF-8 byte length");
	c.check([[ed getText] isEqualToString:base], @"getText round-trip");

	[ed insertText:@"!" atPosition:5]; // byte 5 == after "hello"
	c.check([[ed getText] isEqualToString:@"hello! wörld\nsecond line\nthird\n"],
			@"insertText:atPosition: inserts at byte position");

	// ---- undo / redo -------------------------------------------------------
	c.check([ed canUndo] == YES,  @"canUndo after edit");
	c.check([ed canRedo] == NO,   @"canRedo after fresh edit");

	[ed performUndo];
	c.check([[ed getText] isEqualToString:base], @"performUndo reverts edit");
	c.check([ed canUndo] == NO,   @"canUndo exhausted after single undo");
	c.check([ed canRedo] == YES,  @"canRedo after undo");

	[ed performRedo];
	c.check([[ed getText] isEqualToString:@"hello! wörld\nsecond line\nthird\n"],
			@"performRedo re-applies edit");

	[ed emptyUndoBuffer];
	c.check([ed canUndo] == NO && [ed canRedo] == NO, @"emptyUndoBuffer clears both stacks");

	// ---- undo batch grouping (Windows SCI_BEGINUNDOACTION/END) --------------
	[ed setText:base];
	[ed emptyUndoBuffer];
	[ed beginUndoAction];
	[ed appendText:@"AA"];
	[ed appendText:@"BB"];
	[ed endUndoAction];
	c.check([[ed getText] isEqualToString:[base stringByAppendingString:@"AABB"]],
			@"appendText x2 inside undo group");
	[ed performUndo]; // ONE undo must remove BOTH appends
	c.check([[ed getText] isEqualToString:base],
			@"beginUndoAction/endUndoAction groups edits into one undo step");

	// ---- selection ---------------------------------------------------------
	[ed setText:base];
	[ed emptyUndoBuffer];

	[ed setSelectionStart:0 end:5]; // "hello"
	c.check([ed hasSelection] == YES, @"hasSelection with range");
	c.check([[ed getSelectedTextToNSString:NO selCharNumber:nullptr] isEqualToString:@"hello"],
			@"getSelectedTextToNSString returns selection");
	c.check([ed getUnicodeSelectedLength] == 5, @"getUnicodeSelectedLength ASCII == 5");

	// "wörld" spans bytes 6..12 (6 bytes, 5 characters)
	[ed setSelectionStart:6 end:12];
	c.check([ed getUnicodeSelectedLength] == 5, @"getUnicodeSelectedLength counts chars not bytes (wörld)");
	c.check([[ed getSelectedTextToNSString:NO selCharNumber:nullptr] isEqualToString:@"wörld"],
			@"getSelectedTextToNSString UTF-8 multibyte");

	NSInteger selChars = 0;
	[ed getSelectedTextToNSString:NO selCharNumber:&selChars];
	c.check(selChars == 5, @"selCharNumber out-param == 5");

	// empty selection + expand → word under caret (Windows expand=true path).
	// Caret must sit on a UTF-8 character boundary (byte 9 == after 'ö'), like
	// any real caret produced by user navigation.
	[ed execute:SCI_SETEMPTYSELECTION withW:9]; // inside "wörld", at 'r'
	c.check([[ed getSelectedTextToNSString:YES selCharNumber:nullptr] isEqualToString:@"wörld"],
			@"getSelectedTextToNSString(expand) expands to word");

	c.check([ed expandWordSelection] == YES, @"expandWordSelection returns YES on word");
	c.check([[ed getSelectedTextToNSString:NO selCharNumber:nullptr] isEqualToString:@"wörld"],
			@"expandWordSelection selects the word");

	[ed execute:SCI_SETEMPTYSELECTION withW:0];
	[ed setSelectionStart:0 end:0];
	c.check([ed hasSelection] == NO, @"hasSelection empty == NO");

	[ed selectAllText];
	c.check([[ed getSelectedTextToNSString:NO selCharNumber:nullptr] isEqualToString:base],
			@"selectAllText selects whole document");

	// ---- line ranges / status-bar counts (Phase 16 consumers) ---------------
	[ed setSelectionStart:0 end:line2Start + 3]; // into "sec" of line 2
	{
		const auto lr = [ed getSelectionLinesRange:-1];
		c.check(lr.first == 0 && lr.second == 1, @"getSelectionLinesRange spans lines 0..1");

		const auto cc = [ed getSelectedCharsAndLinesCount];
		// bytes 0..16: "hello wörld\nsec" == 15 chars (ö is 2 bytes), 2 lines
		c.check(cc.first == 15 && cc.second == 2,
				@"getSelectedCharsAndLinesCount == {15 chars, 2 lines}");
	}
	{
		// selection ending exactly at line-2 start must NOT count line 2
		[ed setSelectionStart:0 end:line2Start];
		const auto lr = [ed getSelectionLinesRange:-1];
		c.check(lr.first == 0 && lr.second == 0,
				@"getSelectionLinesRange: trailing EOL excludes next line (Windows rule)");
	}

	// ---- multi-selection ----------------------------------------------------
	// SCI_CLEARSELECTIONS leaves one empty selection at the caret (Scintilla
	// semantics — Windows code iterates all selections including empties,
	// which contribute 0 chars).
	[ed execute:SCI_CLEARSELECTIONS];
	const NSInteger nBefore = [ed execute:SCI_GETSELECTIONS];
	[ed execute:SCI_ADDSELECTION withW:0 withL:5];         // "hello"
	[ed execute:SCI_ADDSELECTION withW:line2Start withL:line2Start + 6]; // "second"
	c.check([ed execute:SCI_GETSELECTIONS] == nBefore + 2,
			@"SCI_ADDSELECTION adds exactly 2 selections");
	c.check([ed getUnicodeSelectedLength] == 11, @"getUnicodeSelectedLength sums all selections");

	// ---- C0 control-character filter (Windows WM_CHAR port) ------------------
	// The filter lives on the inner SCIContentView subclass — the view that
	// actually receives key events (like the Windows wndProc subclass).
	[ed setText:base];
	[ed emptyUndoBuffer];
	NppEditorView *const outer = ed;
#define inputView ((SCIContentView *)[outer editorContentView])

	// (a) synthesized Ctrl+G keyDown (C0 char 0x07) must be swallowed
	// +[NSEvent keyEventWithType:...] is the only API that fabricates a
	// keyDown NSEvent for direct -keyDown: dispatch (deprecated since 10.12
	// with no functional replacement) — silence, reviewed benign.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
	NSEvent *ctrlG = [NSEvent keyEventWithType:NSKeyDown
									  location:NSZeroPoint
								 modifierFlags:NSEventModifierFlagControl
									 timestamp:0
								  windowNumber:0
									   context:nil
									characters:@"\x07"
						charactersIgnoringModifiers:@"g"
										isARepeat:NO
										  keyCode:0x05];
#pragma clang diagnostic pop
	[inputView keyDown:ctrlG];
	c.check([[ed getText] isEqualToString:base], @"keyDown: C0 with Control is dropped (noInputC0)");

	// (b) insertText: path (IME/interpreted text) drops C0 but keeps Tab/CR/LF
	//     (filtered "a\u0001\u007Fb\t" == "ab\t" inserted at caret 0)
	[ed execute:SCI_SETEMPTYSELECTION withW:0];
	[inputView insertText:@"a\u0001\u007Fb\t" replacementRange:NSMakeRange(NSNotFound, 0)];
	c.check([[ed getText] hasPrefix:@"ab\thello"], @"insertText: drops U+0001/U+007F, keeps text+Tab");
	{
		const NSString *now = [ed getText];
		c.check([now rangeOfString:@"\u0001"].location == NSNotFound
				&& [now rangeOfString:@"\u007F"].location == NSNotFound,
				@"no C0 characters in document after filtered insertText:");
		c.check([now hasPrefix:@"ab\t"], @"insertText: keeps Tab (Windows: Tab not a concern)");
	}

	// (c) filter off → C0 passes (Preferences toggle behaviour, Phase 43)
	[ed setText:base];
	ed.noInputC0 = NO;
	[ed execute:SCI_SETEMPTYSELECTION withW:0];
	[inputView insertText:@"\u0001" replacementRange:NSMakeRange(NSNotFound, 0)];
	c.check([[ed getText] hasPrefix:@"\u0001"], @"noInputC0=NO lets C0 through (setting respected)");
	ed.noInputC0 = YES;
#undef inputView

	// ---- notification bridge (Windows WM_NOTIFY equivalent) -----------------
	[ed setText:base];
	[ed emptyUndoBuffer];
	[ed setModEventMask:SC_MODEVENTMASKALL];

	__block NSInteger modifiedCount = 0;
	id obs = [NSNotificationCenter.defaultCenter
		addObserverForName:NppEditorView.nppEditorNotification
				   object:ed
				queue:nil
		   usingBlock:^(NSNotification *n) {
			if ([n.userInfo[@"code"] integerValue] == SCN_MODIFIED)
				++modifiedCount;
		}];

	[ed appendText:@"Z"];
	c.check(modifiedCount >= 1, @"SCN_MODIFIED broadcast via nppEditorNotification");

	[ed performUndo];
	[ed emptyUndoBuffer];
	[NSNotificationCenter.defaultCenter removeObserver:obs];

	return res;
}

// ---------------------------------------------------------------------------
// Phase 7: editor configuration (configureEditor + applyScintillaViewParams)
// ---------------------------------------------------------------------------

NppEditorSelfTestResult *NppEditorConfigSelfTest(void)
{
	NppEditorSelfTestResult *res = [NppEditorSelfTestResult new];
	Checker c{res};

	// The exact Windows startup sequence (init() static block + configView()).
	// The scratch editor is hosted in an OFF-SCREEN window first: the dynamic
	// line-number width only computes when the view has visible lines
	// (SCI_LINESONSCREEN), exactly like on Windows where the Scintilla child
	// window already has a size when configView runs.
	NSWindow *host = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(-20000, -20000, 800, 600)
				  styleMask:NSWindowStyleMaskBorderless
					backing:NSBackingStoreBuffered
					  defer:NO];
	NppEditorView *ed = [[NppEditorView alloc] initWithFrame:NSMakeRect(0, 0, 800, 600)];
	host.contentView = ed;
	[host orderFrontRegardless]; // laid out + visible (off-screen), never key
	// Force a frame change so the Cocoa frontend's setFrame: → Resize() →
	// ChangeSize() path runs (setting an identical frame is a no-op), giving
	// the engine a client size — SCI_LINESONSCREEN becomes non-zero like on
	// Windows, where the Scintilla child window is sized before configView.
	ed.frame = NSMakeRect(0, 0, 799, 599);
	ed.frame = NSMakeRect(0, 0, 800, 600);

	[ed setText:@"line one\nline two\nline three\n"];

	[ed configureEditor];
	[ed applyScintillaViewParams];

	// Paint once (Windows views paint right after configView; the SCN_PAINTED
	// notification handler — ported in the notification bridge — recomputes
	// the dynamic line-number width with the now-applied Courier New style).
	[host display];
	[[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.3]];

	// ---- configureEditor (Windows ScintillaEditView::init) ------------------
	c.check([ed execute:SCI_GETIDLESTYLING] == SC_IDLESTYLING_ALL,
			@"configureEditor: SCI_SETIDLESTYLING ALL");
	// (margin masks are 32-bit bitfields — compare unsigned to avoid the
	// sign-extension of 0xFE000000 differing between sptr_t and the literal)
	c.check((unsigned int)[ed execute:SCI_GETMARGINMASKN withW:NppMarginFolder] == (unsigned int)SC_MASK_FOLDERS,
			@"configureEditor: fold margin mask == SC_MASK_FOLDERS");
	c.check([ed execute:SCI_GETMARGINMASKN withW:NppMarginSymbol]
			== ((1 << MARK_BOOKMARK) | (1 << MARK_HIDELINESBEGIN) | (1 << MARK_HIDELINESEND)),
			@"configureEditor: symbol margin mask == bookmark+hidelines");
	c.check([ed execute:SCI_GETMARGINMASKN withW:NppMarginChangeHistory]
			== ((1 << SC_MARKNUM_HISTORY_REVERTED_TO_ORIGIN) | (1 << SC_MARKNUM_HISTORY_SAVED)
				| (1 << SC_MARKNUM_HISTORY_MODIFIED) | (1 << SC_MARKNUM_HISTORY_REVERTED_TO_MODIFIED)),
			@"configureEditor: change-history margin mask");
	c.check([ed execute:SCI_GETMARGINWIDTHN withW:NppMarginFolder] == 14,
			@"configureEditor: fold margin shown with width 14");
	c.check([ed execute:SCI_GETMARGINSENSITIVEN withW:NppMarginFolder] == 1
			&& [ed execute:SCI_GETMARGINSENSITIVEN withW:NppMarginSymbol] == 1,
			@"configureEditor: fold + symbol margins mouse-sensitive");
	// Scroll-width tracking: configureEditor sets width 1 for the empty-doc
	// default; after the first layout the engine tracks the longest line
	// (SCI_SETSCROLLWIDTHTRACKING), which is the Windows behaviour too — so
	// post-paint the width must have grown past the initial 1.
	c.check([ed execute:SCI_GETSCROLLWIDTHTRACKING] == 1 && [ed execute:SCI_GETSCROLLWIDTH] > 1,
			@"configureEditor: scroll width tracking on (width tracked past initial 1)");
	c.check([ed execute:SCI_GETMODEVENTMASK]
			== (SC_MOD_DELETETEXT | SC_MOD_INSERTTEXT | SC_PERFORMED_UNDO
				| SC_PERFORMED_REDO | SC_MOD_CHANGEINDICATOR),
			@"configureEditor: default modification event mask (Parameters.h:2010)");
	c.check((unsigned int)[ed execute:SCI_GETELEMENTCOLOUR withW:SC_ELEMENT_HIDDEN_LINE]
			== (unsigned int)(RGB(0x77, 0xCC, 0x77) | 0xFF000000),
			@"configureEditor: hidden-lines element colour (green)");

	// ---- line number margin --------------------------------------------------
	const sptr_t charW = [ed execute:SCI_TEXTWIDTH withW:STYLE_LINENUMBER withL:(sptr_t)(uintptr_t)"8"];
	c.check(charW > 0, @"line-number margin: STYLE_LINENUMBER text width measurable");
	c.check([ed execute:SCI_GETMARGINWIDTHN withW:NppMarginLineNumber] == 8 + 3 * charW,
			@"line-number margin dynamic width == 8 + 3 * width('8') (min 3 digits)");
	c.check([ed execute:SCI_GETMARGINTYPEN withW:NppMarginSymbol] == SC_MARGIN_COLOUR,
			@"symbol margin type == SC_MARGIN_COLOUR (performGlobalStyles)");
	c.check([ed execute:SCI_GETMARGINBACKN withW:NppMarginSymbol] == (sptr_t)hexToColorref(0xE0E0E0),
			@"symbol margin back == Bookmark margin colour E0E0E0");
	c.check([ed execute:SCI_GETMARGINBACKN withW:NppMarginChangeHistory] == (sptr_t)hexToColorref(0xE0E0E0),
			@"change-history margin back == E0E0E0");

	// ---- performGlobalStyles colours -----------------------------------------
	// (setElementColour stores colour|0xFF000000; GETELEMENTCOLOUR returns it
	// through ColourRGBA::AsInteger() -> int (Geometry.h:235), so the engine
	// sign-extends the 32-bit colour on every platform — Windows Notepad++
	// reads the same result as a COLORREF, so compare unsigned.)
	c.check([ed execute:SCI_GETCARETLINEBACK] == (sptr_t)hexToColorref(0xE8E8FF),
			@"caret line back == Current line background colour E8E8FF");
	c.check((unsigned int)[ed execute:SCI_GETELEMENTCOLOUR withW:SC_ELEMENT_SELECTION_BACK]
			== (unsigned int)(hexToColorref(0xC0C0C0) | 0xFF000000),
			@"selection back == Selected text colour bg C0C0C0");
	c.check((unsigned int)[ed execute:SCI_GETELEMENTCOLOUR withW:SC_ELEMENT_CARET]
			== (unsigned int)(hexToColorref(0x8000FF) | 0xFF000000),
			@"caret colour == Caret colour 8000FF (the NPP pink-red caret)");
	c.check((unsigned int)[ed execute:SCI_GETELEMENTCOLOUR withW:SC_ELEMENT_CARET_ADDITIONAL]
			== (unsigned int)(hexToColorref(0x404040) | 0xFF000000),
			@"multi-edit caret == 404040");
	c.check((unsigned int)[ed execute:SCI_GETELEMENTCOLOUR withW:SC_ELEMENT_SELECTION_ADDITIONAL_BACK]
			== (unsigned int)(hexToColorref(0xC0C0C0) | 0xFF000000),
			@"multi-selection back == Multi-selected text color C0C0C0");
	c.check([ed execute:SCI_GETEDGECOLOUR] == (sptr_t)hexToColorref(0x80FFFF),
			@"edge colour == Edge colour 80FFFF");

	// ---- global editor styles (applyGlobalEditorStyles) ----------------------
	c.check([ed execute:SCI_STYLEGETFORE withW:STYLE_DEFAULT] == (sptr_t)black
			&& [ed execute:SCI_STYLEGETBACK withW:STYLE_DEFAULT] == (sptr_t)white,
			@"STYLE_DEFAULT colours == Default Style 000000/FFFFFF");
	{
		char fontBuf[128] = {0};
		[ed execute:SCI_STYLEGETFONT withW:STYLE_DEFAULT withL:(sptr_t)fontBuf];
		c.check(std::strcmp(fontBuf, "Courier New") == 0,
				@"STYLE_DEFAULT font == Courier New (Windows factory font)");
	}
	c.check([ed execute:SCI_STYLEGETSIZE withW:STYLE_DEFAULT] == 10, @"STYLE_DEFAULT size == 10");
	c.check([ed execute:SCI_STYLEGETFORE withW:STYLE_LINENUMBER] == (sptr_t)hexToColorref(0x808080)
			&& [ed execute:SCI_STYLEGETBACK withW:STYLE_LINENUMBER] == (sptr_t)hexToColorref(0xE4E4E4),
			@"STYLE_LINENUMBER == 808080/E4E4E4");
	c.check([ed execute:SCI_STYLEGETBOLD withW:STYLE_BRACELIGHT] == 1,
			@"STYLE_BRACELIGHT bold (Brace highlight style fontStyle=1)");
	c.check([ed execute:SCI_STYLEGETFORE withW:STYLE_INDENTGUIDE] == (sptr_t)hexToColorref(0xC0C0C0),
			@"STYLE_INDENTGUIDE fg == C0C0C0");

	// ---- applyScintillaViewParams (Notepad_plus::configView) ------------------
	c.check([ed execute:SCI_GETENDATLASTLINE] == 0,
			@"scroll beyond last line (default) → SCI_SETENDATLASTLINE false");
	c.check([ed execute:SCI_GETCARETLINEVISIBLEALWAYS] == 1, @"caret line visible always");
	c.check([ed execute:SCI_GETCARETLINEFRAME] == 0, @"caret line frame off (hilite mode)");
	c.check([ed execute:SCI_GETMULTIPLESELECTION] == 1, @"multi-selection enabled (default)");
	c.check([ed execute:SCI_GETADDITIONALSELECTIONTYPING] == 1, @"additional selection typing");
	c.check([ed execute:SCI_GETVIRTUALSPACEOPTIONS] == SCVS_RECTANGULARSELECTION,
			@"virtual space options == rectangular selection only (default)");
	c.check([ed execute:SCI_GETMULTIPASTE] == SC_MULTIPASTE_EACH, @"multi-paste EACH");
	c.check([ed execute:SCI_AUTOCGETMULTI] == SC_MULTIAUTOC_EACH, @"autocompletion multi EACH");
	c.check([ed execute:SCI_GETMOUSESELECTIONRECTANGULARSWITCH] == 1,
			@"stream→column selection switch on Alt");
	c.check([ed execute:SCI_GETUNDOSELECTIONHISTORY]
			== (SC_UNDO_SELECTION_HISTORY_ENABLED | SC_UNDO_SELECTION_HISTORY_SCROLL),
			@"undo restores selection + scroll");
	c.check([ed execute:SCI_GETWRAPINDENTMODE] == SC_WRAPINDENT_SAME,
			@"wrap indent mode == SAME (LINEWRAP_ALIGNED default)");
	c.check([ed execute:SCI_GETINDENTATIONGUIDES] == SC_IV_LOOKBOTH,
			@"indent guides LOOKBOTH (non-python default)");
	c.check([ed execute:SCI_GETAUTOMATICFOLD] == (SC_AUTOMATICFOLD_SHOW | SC_AUTOMATICFOLD_CHANGE),
			@"automatic fold SHOW|CHANGE");
	c.check([ed execute:SCI_STYLEGETCHECKMONOSPACED withW:STYLE_DEFAULT] == 1,
			@"STYLE_DEFAULT monospaced check on (wrapped-line navigation)");
	c.check([ed execute:SCI_GETVIEWWS] == SCWS_INVISIBLE && [ed execute:SCI_GETVIEWEOL] == 0
			&& [ed execute:SCI_GETWRAPVISUALFLAGS] == SC_WRAPVISUALFLAG_NONE,
			@"whitespace/EOL/wrap-symbol hidden (defaults)");
	c.check([ed execute:SCI_GETCARETSTYLE] == CARETSTYLE_LINE && [ed execute:SCI_GETCARETWIDTH] == 1,
			@"caret style LINE width 1 (default _caretWidth)");
	c.check([ed execute:SCI_GETWRAPMODE] == SC_WRAP_NONE, @"word wrap off (default)");
	c.check([ed execute:SCI_GETZOOM] == 0, @"zoom 0 (default)");
	c.check([ed execute:SCI_GETMARGINLEFT withW:0] == 0, @"left padding 0 (default)");
	c.check([ed execute:SCI_GETEDGEMODE] == EDGE_NONE, @"edge mode NONE (no columns configured)");
	// defineDocType tail (lexer properties): verified on the live editor in
	// AppDelegate (SCI_SETPROPERTY stores in the lexer state — a null-lexer
	// document ignores it, ScintillaBase.cxx:707, so a scratch editor
	// without a lexer cannot check it).

	[host orderOut:nil]; // release the off-screen host (editor is released with it)

	return res;
}
