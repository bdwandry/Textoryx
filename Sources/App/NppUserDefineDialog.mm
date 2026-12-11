// NppUserDefineDialog.mm — see NppUserDefineDialog.h.
// Line references in comments point at the Windows UserDefineDialog.cpp/.rc
// originals; layout numbers are the rc template's dialog units × 1.5.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppUserDefineDialog.h"
#import "NppChromeAccessibility.h"

#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>  // UTType — the .xml import/export filter
#import "NppColourPicker.h"
#import "NppCommandDispatcher.h"
#import "NppDockingManager.h"
#import "NppEditorView.h"
#import "NppStringInputPanel.h"

#include "Parameters.h"          // NppParameters, UserLangContainer, GlobalMappers
#include "UserDefineResource.h"  // the IDC_* ids carried in every control's tag
#include "menuCmdID.h"           // IDM_LANG_USER*
#include "NppCommon.h"           // string2wstring / wstring2string
#include "NppFileStatus.h"       // nppDoesFileExist (the userDefineLangs folder test)
#include "NppConstants.h"        // fontSizeStrs, PURE_LC_*, max_char, extsLenMax

#include <cwchar>
#include <string>
#include <vector>

namespace
{
	// SharedParametersDialog's statics (UserDefineDialog.cpp:52-55 + the
	// reference's static ScintillaEditView::_userDefineDlg,
	// ScintillaEditView.h:704).
	NppUserDefineDialog *s_instance = nil;
	UserLangContainer *s_pUserLang = nullptr;
	NppEditorView *s_pScintilla = nil;
	std::wstring s_kwlBuffer(static_cast<size_t>(max_char), L'\0');

	// The live-preview gate (the reference restyles only while the edited
	// buffer actually carries UDL — run_dlgProc :161-170's
	// _pScintilla->getCurrentLangType() == L_USER test).
	bool UdlPreviewActive()
	{
		Buffer *buf = s_pScintilla ? [s_pScintilla getCurrentBuffer] : nullptr;
		return buf && buf->getLangType() == L_USER;
	}

	// rc DIALOGEX sizes in DLUs; ×1.5 points (the port's dialog convention).
	constexpr CGFloat kDLU = 1.5;
	constexpr CGFloat kDlgW = 490 * kDLU;   // 735
	constexpr CGFloat kDlgH = 470 * kDLU;   // 705

	NSString *NSStringFromW(const std::wstring &w)
	{
		return [NSString stringWithUTF8String:wstring2string(w).c_str()];
	}

	NSString *NSStringFromA(const std::string &s)
	{
		return [NSString stringWithUTF8String:s.c_str()];
	}

	std::wstring WFromNSString(NSString *s)
	{
		if (!s)
			return std::wstring();
		const char *u8 = [s UTF8String];
		return u8 ? string2wstring(u8) : std::wstring();
	}

	// UserDefineDialog.cpp:65-112 — convertTo, verbatim (the "((...))"
	// nesting-group prefix emitter feeding KWLIST_COMMENTS/KWLIST_DELIMITERS).
	void udlConvertTo(wchar_t* dest, const wchar_t* toConvert, const wchar_t* prefix)
	{
		bool inGroup = false;
		size_t index = std::wcslen(dest);
		if (index > 0)
			dest[index++] = L' ';
		dest[index++] = prefix[0];
		dest[index++] = prefix[1];

		for (size_t i = 0, len = std::wcslen(toConvert); i < len && index < static_cast<size_t>(max_char) - 7; ++i)
		{
			if (i == 0 && toConvert[i] == L'(' && toConvert[i + 1] == L'(')
			{
				inGroup = true;
			}
			else if (toConvert[i] == L' ' && toConvert[i + 1] == L'(' && toConvert[i + 2] == L'(')
			{
				inGroup = true;
				dest[index++] = L' ';
				dest[index++] = prefix[0];
				dest[index++] = prefix[1];
				++i;    // skip space
			}

			if (inGroup && toConvert[i - 1] == L')' && toConvert[i - 2] == L')')
			{
				inGroup = false;
			}

			if (toConvert[i] == L' ')
			{
				if (toConvert[i + 1] != L' ' && toConvert[i + 1] != L'\0')
				{
					dest[index++] = L' ';
					if (!inGroup)
					{
						dest[index++] = prefix[0];
						dest[index++] = prefix[1];
					}
				}
			}
			else
			{
				dest[index++] = toConvert[i];
			}
		}
		dest[index] = L'\0';
	}

	// CommentStyleDialog::retrieve (:575-614) == SymbolsStyleDialog::retrieve
	// (:770-808) — the two reference copies are byte-identical, shared here.
	// (FolderStyleDialog::retrieve :264-291 is the reference's dead code —
	// never called; the port drops the unused copy.)
	void udlRetrieve(wchar_t* dest, size_t destMaxLen, const wchar_t* toRetrieve, const wchar_t* prefix)
	{
		size_t j = 0;
		bool begin2Copy = false;
		bool inGroup = false;

		for (size_t i = 0, len = std::wcslen(toRetrieve); i < len; ++i)
		{
			if ((i == 0 || (toRetrieve[i - 1] == L' ')) && (toRetrieve[i] == prefix[0] && toRetrieve[i + 1] == prefix[1]))
			{
				if (j > 0 && j < destMaxLen)
					dest[j++] = L' ';

				begin2Copy = true;
				++i;
				continue;
			}

			if (toRetrieve[i] == L'(' && toRetrieve[i + 1] == L'(' && !inGroup && begin2Copy)
			{
				inGroup = true;
			}

			if (toRetrieve[i] != L')' && toRetrieve[i - 1] == L')' && toRetrieve[i - 2] == L')' && inGroup)
			{
				inGroup = false;
			}

			if (toRetrieve[i] == L' ' && begin2Copy)
			{
				begin2Copy = false;
			}

			if (j < destMaxLen && (begin2Copy || inGroup))
				dest[j++] = toRetrieve[i];
		}

		if (j < destMaxLen)
			dest[j++] = L'\0';
	}

	// The wchar_t intBuffer[10]={'0',0} + _itow(i, intBuffer+1, 10) /
	// _itow(i, intBuffer, 10) prefixes (:563-566, :681-688, :854-888):
	// "00".."09" for i<10, "10".."23" for i>=10.
	std::wstring udlPrefix(int i)
	{
		if (i < 10)
			return std::wstring(L"0") + static_cast<wchar_t>(L'0' + i);
		return std::to_wstring(i);
	}

	// NativeLangSpeaker::messageBox defaults (Tier-4 label localization,
	// Phase 61): the C++ default texts render.
	void UdlMessageBox(NSWindow *parent, NSString *text, NSString *title)
	{
		(void)parent;   // MB_*_APPLMODAL — app-modal, no window affinity
		NSAlert *alert = [[NSAlert alloc] init];
		alert.messageText = title;
		alert.informativeText = text;
		[alert addButtonWithTitle:@"OK"];
		[alert runModal];
	}

	// MB_YESNO variant ("Are you sure?" — the UDLRemoveCurrentLang box).
	bool UdlMessageBoxYesNo(NSWindow *parent, NSString *text, NSString *title)
	{
		(void)parent;
		NSAlert *alert = [[NSAlert alloc] init];
		alert.messageText = title;
		alert.informativeText = text;
		[alert addButtonWithTitle:@"Yes"];
		[alert addButtonWithTitle:@"No"];
		return [alert runModal] == NSAlertFirstButtonReturn;
	}
}

// A flipped container so the rc template's top-down y coordinates map 1:1
// (the NppStyleConfigDialog convention).
@interface NppUdlFlippedView : NSView
@end
@implementation NppUdlFlippedView
- (BOOL)isFlipped { return YES; }
@end

@interface NppUserDefineDialog () <NSTextFieldDelegate, NSTabViewDelegate>
- (void)udlEditChanged:(NSTextView *)edit;
- (void)setKeywords2List:(int)id;

// The rc page builders + control factories (declared so the build chapter
// can reference them before their definitions).
- (void)build;
- (NSTabViewItem *)tabItem:(NSString *)label build:(void (^)(NppUdlFlippedView *))buildBlock;
- (void)buildFolderPage:(NppUdlFlippedView *)page;
- (void)buildKeywordsPage:(NppUdlFlippedView *)page;
- (void)buildCommentPage:(NppUdlFlippedView *)page;
- (void)buildSymbolsPage:(NppUdlFlippedView *)page;
- (NSButton *)pushButton:(NSString *)title frame:(NSRect)fr tag:(NSInteger)tag;
- (NSButton *)pushButton:(NSString *)title inPage:(NSView *)page frame:(NSRect)fr tag:(NSInteger)tag;
- (NSButton *)linkButton:(NSString *)title inPage:(NSView *)page frame:(NSRect)fr;
- (NSButton *)check:(NSString *)title frame:(NSRect)fr tag:(NSInteger)tag;
- (NSButton *)check:(NSString *)title inPage:(NSView *)page frame:(NSRect)fr tag:(NSInteger)tag;
- (NSButton *)radio:(NSString *)title inPage:(NSView *)page frame:(NSRect)fr tag:(NSInteger)tag;
- (NSTextField *)rightLabel:(NSString *)title frame:(NSRect)fr;
- (NSTextField *)rightLabel:(NSString *)title inPage:(NSView *)page frame:(NSRect)fr;
- (NSTextField *)leftLabel:(NSString *)title inPage:(NSView *)page frame:(NSRect)fr;
- (NSTextField *)label:(NSString *)title alignment:(NSTextAlignment)align inPage:(NSView *)page frame:(NSRect)fr;
- (void)group:(NSString *)title inPage:(NSView *)page frame:(NSRect)fr;
- (void)multiEditInPage:(NSView *)page frame:(NSRect)fr tag:(NSInteger)tag;

// updateDlg chapters + the WM_COMMAND handlers.
- (void)updateFolderPage;
- (void)updateKeywordsPage;
- (void)updateCommentPage;
- (void)updateSymbolsPage;
- (std::wstring)editTextForId:(int)id;
- (void)storeEdit:(int)id intoKwList:(int)kwl;
- (void)langComboChanged;
- (void)udlButton:(NSButton *)sender;
- (void)applyCheck:(NSInteger)tag toBool:(bool &)bool2set;
- (void)transparencySliderChanged:(NSSlider *)sender;
- (void)openStyler:(int)stylerIndex;
- (void)openStyler:(int)stylerIndex enabledNesters:(int)enabledNesters;
- (void)webHelpLink:(id)sender;
- (void)handleRemoveLang;
- (void)handleRenameLang;
- (void)handleAddNewOrSaveAs:(BOOL)isSaveAs;
- (void)handleImport;
- (void)handleExport;
- (void)updateTransparencyVisibility;
- (void)changeStyle;
@end

// The multiline keyword edits: EN_CHANGE (WM_COMMAND) -> the owner's
// setKeywords2List + live-preview styleChange (SharedParametersDialog::
// run_dlgProc :158-170).
@interface NppUdlEdit : NSTextView
@property (nonatomic) NSInteger nppId;
@property (nonatomic, unsafe_unretained) NppUserDefineDialog *owner;
@end
@implementation NppUdlEdit
- (void)textDidChange:(NSNotification *)notification
{
	[self.owner udlEditChanged:self];
}
@end

// ---------------------------------------------------------------------------
// StylerDlg (UserDefineDialog.h:437-471 + .cpp:1805-2119) — the modal
// styler popup: font/size/style colours + the 21 nesting checkboxes.
// IDD_STYLER_POPUP_DLG 324x305 DLU.
// ---------------------------------------------------------------------------
@interface NppUdlStylerDialog : NSObject <NSWindowDelegate>
- (instancetype)initWithStylerIndex:(int)stylerIndex enabledNesters:(int)enabledNesters;
- (void)runModalOverParent:(nullable NSWindow *)parent;
@end

@implementation NppUdlStylerDialog
{
	NSWindow *_window;
	int _stylerIndex;
	int _enabledNesters;
	NppColourPicker *_fgColour;
	NppColourPicker *_bgColour;
	NSTextField *_fgStatic;
	NSTextField *_bgStatic;
	NSPopUpButton *_fontNameCombo;
	NSPopUpButton *_fontSizeCombo;
	NSButton *_boldCheck;
	NSButton *_italicCheck;
	NSButton *_underlineCheck;
	NSButton *_fgTransparentCheck;
	NSButton *_bgTransparentCheck;
	NSMutableDictionary<NSNumber *, NSButton *> *_nestingChecks;
	NppStyle _initialStyle;   // StylerDlg::_initialStyle (ctor snapshot, :443)
}

- (instancetype)initWithStylerIndex:(int)stylerIndex enabledNesters:(int)enabledNesters
{
	self = [super init];
	if (self)
	{
		_stylerIndex = stylerIndex;
		_enabledNesters = enabledNesters;
		// StylerDlg ctor: _initialStyle(_pUserLang->_styles.getStyler(...)) —
		// captured before WM_INITDIALOG's startAtTheme fix-up (:1838-1844).
		_initialStyle = s_pUserLang->_styles.getStyler(static_cast<size_t>(_stylerIndex));
		[self buildWindow];
	}
	return self;
}

- (NppStyle &)style
{
	return s_pUserLang->_styles.getStyler(static_cast<size_t>(_stylerIndex));
}

- (void)previewRestyle
{
	// "show changes to user, re-color document" (:2001-2002 et al.).
	if (UdlPreviewActive())
		[s_pScintilla styleChange];
}

- (void)buildWindow
{
	NppStyle &style = [self style];

	// WM_INITDIALOG :1838-1844 — a fresh container seeds from the theme.
	if (s_pUserLang->_isUnset)
	{
		s_pUserLang->startAtTheme();
		_initialStyle = s_pUserLang->_styles.getStyler(static_cast<size_t>(_stylerIndex));
	}

	constexpr CGFloat w = 324 * kDLU;
	constexpr CGFloat h = 305 * kDLU;

	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, w, h)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	_window.title = @"Styler Dialog";   // rc CAPTION (changeUserDefineLangPopupDlg: Tier-4)
	_window.releasedWhenClosed = NO;
	_window.delegate = self;

	NppUdlFlippedView *content = [[NppUdlFlippedView alloc] initWithFrame:NSMakeRect(0, 0, w, h)];
	_window.contentView = content;

	// rc :222-223 — OK/Cancel.
	NSButton *ok = [self button:@"OK" frame:NSMakeRect(100 * kDLU, 280 * kDLU, 50 * kDLU, 14 * kDLU)
	                          action:@selector(stylerOK:)];
	NSButton *cancel = [self button:@"Cancel" frame:NSMakeRect(172 * kDLU, 280 * kDLU, 50 * kDLU, 14 * kDLU)
	                            action:@selector(stylerCancel:)];
	ok.keyEquivalent = @"\r";
	cancel.keyEquivalent = @"\033";

	// rc :224-226 — Bold/Italic/Underline (:20-26 rc lines).
	_boldCheck = [self check:@"Bold" frame:NSMakeRect(201 * kDLU, 23 * kDLU, 90 * kDLU, 10 * kDLU) tag:IDC_STYLER_CHECK_BOLD];
	_italicCheck = [self check:@"Italic" frame:NSMakeRect(201 * kDLU, 37 * kDLU, 90 * kDLU, 10 * kDLU) tag:IDC_STYLER_CHECK_ITALIC];
	_underlineCheck = [self check:@"Underline" frame:NSMakeRect(201 * kDLU, 51 * kDLU, 90 * kDLU, 10 * kDLU) tag:IDC_STYLER_CHECK_UNDERLINE];

	// rc :227-228 — the font combos (CBS_SORT on the name one; the port's
	// getFontList is already sorted, the reference re-sort is a no-op).
	_fontNameCombo = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(65 * kDLU, 29 * kDLU, 104 * kDLU, 22 * kDLU) pullsDown:NO];
	_fontNameCombo.target = self;
	_fontNameCombo.action = @selector(fontNameChanged:);
	_fontSizeCombo = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(65 * kDLU, 49 * kDLU, 104 * kDLU, 22 * kDLU) pullsDown:NO];
	_fontSizeCombo.target = self;
	_fontSizeCombo.action = @selector(fontSizeChanged:);

	// WM_INITDIALOG :1851-1878 — the size feed (fontSizeStrs, "" = -1) +
	// the name feed (getFontList), the exact-match selects.
	std::vector<std::wstring> sizeStrs;
	for (size_t j = 0 ; j < sizeof(fontSizeStrs) / (3 * sizeof(wchar_t)) ; ++j)
		sizeStrs.push_back(fontSizeStrs[j]);
	for (const auto &s : sizeStrs)
		[_fontSizeCombo addItemWithTitle:NSStringFromW(s)];

	std::wstring sizeText;
	if (style._fontSize != -1)
		sizeText = std::to_wstring(style._fontSize);
	const NSInteger sizeIdx = [_fontSizeCombo indexOfItemWithTitle:NSStringFromW(sizeText)];
	if (sizeIdx != -1)
		[_fontSizeCombo selectItemAtIndex:sizeIdx];

	const std::vector<std::wstring> &fontlist = NppParameters::getInstance().getFontList();
	for (const auto &f : fontlist)
		[_fontNameCombo addItemWithTitle:NSStringFromW(f)];
	NSInteger nameIdx = [_fontNameCombo indexOfItemWithTitle:NSStringFromW(string2wstring(style._fontName))];
	if (nameIdx == -1)
		nameIdx = 0;
	[_fontNameCombo selectItemAtIndex:nameIdx];

	// rc :229-232 — the colour statics + transparent checks.
	_fgStatic = [self rightLabel:@"Foreground color:" frame:NSMakeRect(14 * kDLU, 75 * kDLU, 75 * kDLU, 8 * kDLU)];
	_bgStatic = [self rightLabel:@"Background color:" frame:NSMakeRect(153 * kDLU, 75 * kDLU, 75 * kDLU, 8 * kDLU)];
	_fgTransparentCheck = [self check:@"Transparent" frame:NSMakeRect(33 * kDLU, 92 * kDLU, 78 * kDLU, 10 * kDLU) tag:IDC_STYLER_CHECK_FG_TRANSPARENT];
	_bgTransparentCheck = [self check:@"Transparent" frame:NSMakeRect(172 * kDLU, 92 * kDLU, 78 * kDLU, 10 * kDLU) tag:IDC_STYLER_CHECK_BG_TRANSPARENT];

	// rc :243-244 — the group boxes.
	[self group:@"Font options" frame:NSMakeRect(14 * kDLU, 15 * kDLU, 295 * kDLU, 95 * kDLU)];
	[self group:@"Nesting" frame:NSMakeRect(14 * kDLU, 116 * kDLU, 295 * kDLU, 157 * kDLU)];
	[self rightLabel:@"Name:" frame:NSMakeRect(26 * kDLU, 30 * kDLU, 36 * kDLU, 8 * kDLU)];
	[self rightLabel:@"Size:" frame:NSMakeRect(25 * kDLU, 50 * kDLU, 36 * kDLU, 8 * kDLU)];

	// :1880-1884 — the -1 (STYLE_NOT_USED) normalization.
	if (style._fgColor == static_cast<COLORREF>(-1))
		style._fgColor = black;
	if (style._bgColor == static_cast<COLORREF>(-1))
		style._bgColor = white;

	// :1886-1902 — the pickers (init + setColour + enabled + the transparent
	// mirrors + display). move2CtrlRight (:1805-1816): 5 px right of the
	// static, vertically centred, 25x25.
	_fgColour = [[NppColourPicker alloc] initWithFrame:NSZeroRect];
	_bgColour = [[NppColourPicker alloc] initWithFrame:NSZeroRect];
	_fgColour.colour = style._fgColor;
	_bgColour.colour = style._bgColor;
	const bool isFgEnabled = (style._colorStyle & COLORSTYLE_FOREGROUND) != 0;
	const bool isBgEnabled = (style._colorStyle & COLORSTYLE_BACKGROUND) != 0;
	_fgColour.isEnabled = isFgEnabled;
	_bgColour.isEnabled = isBgEnabled;
	_fgTransparentCheck.state = isFgEnabled ? NSControlStateValueOff : NSControlStateValueOn;
	_bgTransparentCheck.state = isBgEnabled ? NSControlStateValueOff : NSControlStateValueOn;

	// CPN_COLOURPICKED (:2005+) — a pick re-runs the shared change branch.
	__weak NppUdlStylerDialog *ws = self;
	_fgColour.onColourChanged = ^(COLORREF) { [ws controlChanged:nil]; };
	_bgColour.onColourChanged = ^(COLORREF) { [ws controlChanged:nil]; };

	const CGFloat moveSize = 25;
	_fgColour.frame = [self place2CtrlRightOf:_fgStatic size:moveSize];
	_bgColour.frame = [self place2CtrlRightOf:_bgStatic size:moveSize];

	// :1904-1909 — the 21 nesting checks: checked = style & mask,
	// enabled = _enabledNesters & mask.
	_nestingChecks = [NSMutableDictionary dictionary];
	struct NestingRow { int id; NSString *title; CGFloat x; CGFloat y; };
	const CGFloat col1 = 38 * kDLU, col2 = 119 * kDLU, col3 = 209 * kDLU;
	const NestingRow rows[] = {
		{ IDC_STYLER_CHECK_NESTING_DELIMITER1, @"Delimiter 1", col1, 132 },
		{ IDC_STYLER_CHECK_NESTING_DELIMITER2, @"Delimiter 2", col1, 149 },
		{ IDC_STYLER_CHECK_NESTING_DELIMITER3, @"Delimiter 3", col1, 166 },
		{ IDC_STYLER_CHECK_NESTING_DELIMITER4, @"Delimiter 4", col1, 183 },
		{ IDC_STYLER_CHECK_NESTING_DELIMITER5, @"Delimiter 5", col1, 200 },
		{ IDC_STYLER_CHECK_NESTING_DELIMITER6, @"Delimiter 6", col1, 217 },
		{ IDC_STYLER_CHECK_NESTING_DELIMITER7, @"Delimiter 7", col1, 234 },
		{ IDC_STYLER_CHECK_NESTING_DELIMITER8, @"Delimiter 8", col1, 251 },
		{ IDC_STYLER_CHECK_NESTING_KEYWORD1, @"Keyword 1", col2, 132 },
		{ IDC_STYLER_CHECK_NESTING_KEYWORD2, @"Keyword 2", col2, 149 },
		{ IDC_STYLER_CHECK_NESTING_KEYWORD3, @"Keyword 3", col2, 166 },
		{ IDC_STYLER_CHECK_NESTING_KEYWORD4, @"Keyword 4", col2, 183 },
		{ IDC_STYLER_CHECK_NESTING_KEYWORD5, @"Keyword 5", col2, 200 },
		{ IDC_STYLER_CHECK_NESTING_KEYWORD6, @"Keyword 6", col2, 217 },
		{ IDC_STYLER_CHECK_NESTING_KEYWORD7, @"Keyword 7", col2, 234 },
		{ IDC_STYLER_CHECK_NESTING_KEYWORD8, @"Keyword 8", col2, 251 },
		{ IDC_STYLER_CHECK_NESTING_COMMENT, @"Comment", col3, 132 },
		{ IDC_STYLER_CHECK_NESTING_COMMENT_LINE, @"Comment line", col3, 149 },
		{ IDC_STYLER_CHECK_NESTING_OPERATORS1, @"Operators 1", col3, 166 },
		{ IDC_STYLER_CHECK_NESTING_OPERATORS2, @"Operators 2", col3, 183 },
		{ IDC_STYLER_CHECK_NESTING_NUMBERS, @"Numbers", col3, 200 },
	};
	for (const NestingRow &row : rows)
	{
		NSButton *cb = [self check:row.title frame:NSMakeRect(row.x, row.y * kDLU, 76 * kDLU, 10 * kDLU) tag:row.id];
		const int mask = globalMappper().nestingMapper[row.id];
		cb.state = (style._nesting & mask) ? NSControlStateValueOn : NSControlStateValueOff;
		cb.enabled = (_enabledNesters & mask) != 0;
		_nestingChecks[@(row.id)] = cb;
	}

	// :1846-1849 — the font-style checks (STYLE_NOT_USED => FONTSTYLE_NONE).
	const int sfs = (style._fontStyle == STYLE_NOT_USED) ? FONTSTYLE_NONE : style._fontStyle;
	_underlineCheck.state = (sfs & FONTSTYLE_UNDERLINE) ? NSControlStateValueOn : NSControlStateValueOff;
	_italicCheck.state = (sfs & FONTSTYLE_ITALIC) ? NSControlStateValueOn : NSControlStateValueOff;
	_boldCheck.state = (sfs & FONTSTYLE_BOLD) ? NSControlStateValueOn : NSControlStateValueOff;

	// :1911 — goToCenter.
	[_window center];
}

// StylerDlg::move2CtrlRight (:1805-1816) — over the flipped content view.
- (NSRect)place2CtrlRightOf:(NSView *)anchor size:(CGFloat)sz
{
	NSRect rc = anchor.frame;
	CGFloat x = NSMaxX(rc) + 5;
	CGFloat y = rc.origin.y + (rc.size.height / 2) - (sz / 2);
	return NSMakeRect(x, y, sz, sz);
}

- (NSButton *)button:(NSString *)title frame:(NSRect)fr action:(SEL)action
{
	NSButton *b = [[NSButton alloc] initWithFrame:fr];
	b.title = title;
	b.bezelStyle = NSBezelStyleRounded;
	b.target = self;
	b.action = action;
	[(_window.contentView) addSubview:b];
	return b;
}

- (NSButton *)check:(NSString *)title frame:(NSRect)fr tag:(NSInteger)tag
{
	NSButton *cb = [[NSButton alloc] initWithFrame:fr];
	cb.title = title;
	[cb setButtonType:NSButtonTypeSwitch];
	cb.tag = tag;
	cb.target = self;
	cb.action = @selector(controlChanged:);
	[_window.contentView addSubview:cb];
	return cb;
}

- (NSTextField *)rightLabel:(NSString *)title frame:(NSRect)fr
{
	NSTextField *tf = [NSTextField labelWithString:title];
	tf.alignment = NSTextAlignmentRight;
	tf.frame = fr;
	[_window.contentView addSubview:tf];
	return tf;
}

- (NSBox *)group:(NSString *)title frame:(NSRect)fr
{
	NSBox *box = [[NSBox alloc] initWithFrame:fr];
	[box setBoxType:NSBoxPrimary];
	box.title = title;
	[box setTitlePosition:NSAtTop];
	[_window.contentView addSubview:box];
	return box;
}

// WM_COMMAND CPN_COLOURPICKED branch (:2005-2097) — every checkbox click
// (BN_CLICKED == CPN_COLOURPICKED) and every colour pick lands here.
- (void)controlChanged:(id)sender
{
	NppStyle &style = [self style];

	style._fgColor = _fgColour.colour;
	style._bgColor = _bgColour.colour;

	const NSInteger tag = [sender isKindOfClass:[NSButton class]] ? [sender tag] : 0;

	if (tag == IDC_STYLER_CHECK_FG_TRANSPARENT || tag == IDC_STYLER_CHECK_BG_TRANSPARENT)
	{
		if (tag == IDC_STYLER_CHECK_FG_TRANSPARENT)
		{
			const bool isTransparent = _fgTransparentCheck.state == NSControlStateValueOn;
			_fgColour.isEnabled = !isTransparent;
			_fgColour.needsDisplay = YES;   // ColourPicker::redraw
			if (isTransparent)
				style._colorStyle &= ~COLORSTYLE_FOREGROUND;
			else
				style._colorStyle |= COLORSTYLE_FOREGROUND;
		}

		if (tag == IDC_STYLER_CHECK_BG_TRANSPARENT)
		{
			const bool isTransparent = _bgTransparentCheck.state == NSControlStateValueOn;
			_bgColour.isEnabled = !isTransparent;
			_bgColour.needsDisplay = YES;   // ColourPicker::redraw
			if (isTransparent)
				style._colorStyle &= ~COLORSTYLE_BACKGROUND;
			else
				style._colorStyle |= COLORSTYLE_BACKGROUND;
		}
	}
	else
	{
		if (_fgColour.isEnabled)
			style._colorStyle |= COLORSTYLE_FOREGROUND;
		else
			style._colorStyle &= ~COLORSTYLE_FOREGROUND;
		_fgTransparentCheck.state = _fgColour.isEnabled ? NSControlStateValueOff : NSControlStateValueOn;

		if (_bgColour.isEnabled)
			style._colorStyle |= COLORSTYLE_BACKGROUND;
		else
			style._colorStyle &= ~COLORSTYLE_BACKGROUND;
		_bgTransparentCheck.state = _bgColour.isEnabled ? NSControlStateValueOff : NSControlStateValueOn;
	}

	style._fontStyle = FONTSTYLE_NONE;
	if (_boldCheck.state == NSControlStateValueOn)
		style._fontStyle |= FONTSTYLE_BOLD;
	if (_italicCheck.state == NSControlStateValueOn)
		style._fontStyle |= FONTSTYLE_ITALIC;
	if (_underlineCheck.state == NSControlStateValueOn)
		style._fontStyle |= FONTSTYLE_UNDERLINE;

	style._nesting = SCE_USER_MASK_NESTING_NONE;
	for (auto it = globalMappper().nestingMapper.begin(); it != globalMappper().nestingMapper.end(); ++it)
	{
		NSButton *cb = _nestingChecks[@(it->first)];
		if (cb.state == NSControlStateValueOn)
			style._nesting |= it->second;
	}

	[self previewRestyle];
}

// CBN_SELCHANGE font-size branch (:1966-1994).
- (void)fontSizeChanged:(id)sender
{
	NppStyle &style = [self style];
	const NSInteger i = _fontSizeCombo.indexOfSelectedItem;
	if (i != 0)
	{
		NSString *t = [_fontSizeCombo itemTitleAtIndex:i];
		if ([t length] > 2)
			return;   // the reference's cbTextLen > intStrLen-1 bail (:1976-1977)
		if ([t length] == 0)
		{
			style._fontSize = -1;
		}
		else
		{
			// wcstol (:1985) over the digit title.
			wchar_t *finStr = nullptr;
			const std::wstring w = WFromNSString(t);
			style._fontSize = static_cast<int>(std::wcstol(w.c_str(), &finStr, 10));
			if (*finStr != L'\0')
				style._fontSize = -1;
		}
	}
	else
	{
		style._fontSize = -1;
	}

	[self previewRestyle];
}

// CBN_SELCHANGE font-name branch (:1995-1998) — CB_GETITEMDATA (the font
// name string) becomes the selected title.
- (void)fontNameChanged:(id)sender
{
	NppStyle &style = [self style];
	style._fontName = wstring2string(WFromNSString(_fontNameCombo.titleOfSelectedItem));
	[self previewRestyle];
}

// IDOK (:2020-2025) — the live edits already mutated the style; just end.
- (void)stylerOK:(id)sender
{
	[NSApp stopModal];
	[_window orderOut:nil];
}

// IDCANCEL (:2007-2018) / WM_CLOSE (:2101-2113) — restore the snapshot.
- (void)stylerCancel:(id)sender
{
	[self restoreInitial];
}

- (void)restoreInitial
{
	[self style] = _initialStyle;
	[self previewRestyle];
	[NSApp stopModal];
	[_window orderOut:nil];
}

- (BOOL)windowShouldClose:(NSWindow *)sender
{
	[self restoreInitial];
	return NO;
}

- (void)runModalOverParent:(NSWindow *)parent
{
	(void)parent;   // myCreateDialogBoxIndirectParam — application-modal popup
	[NSApp runModalForWindow:_window];
}

@end

// ---------------------------------------------------------------------------
// UserDefineDialog (UserDefineDialog.h:308-392 + .cpp:903-1618) — the main
// window: language combo + Create/Save as/Rename/Remove + Import/Export +
// Ignore case + Ext. + Dock, over the four child pages (ControlsTab ->
// NSTabView).
// ---------------------------------------------------------------------------
@implementation NppUserDefineDialog
{
	NppCommandDispatcher *__weak _dispatcher;

	NSWindow *_window;
	NppUdlFlippedView *_contentView;
	NSTabView *_tabView;

	// IDD_GLOBAL_USERDEFINE_DLG top rows.
	NSPopUpButton *_langCombo;                 // IDC_LANGNAME_COMBO
	NSTextField *_extStatic;                   // IDC_EXT_STATIC
	NSTextField *_extEdit;                     // IDC_EXT_EDIT
	NSButton *_dockButton;                     // IDC_DOCK_BUTTON
	NSButton *_ignoreCaseCheck;                // IDC_LANGNAME_IGNORECASE_CHECK
	NSButton *_renameButton;                   // IDC_RENAME_BUTTON
	NSButton *_removeButton;                   // IDC_REMOVELANG_BUTTON
	NSButton *_transparentCheck;               // IDC_UD_TRANSPARENT_CHECK
	NSSlider *_percentageSlider;               // IDC_UD_PERCENTAGE_SLIDER

	// SharedParametersDialog state (the combo index 0 preview container).
	std::unique_ptr<UserLangContainer> _pCurrentUserLang;

	// tag -> NSControl (checkboxes read by setPropertyByCheck, edits by
	// setKeywords2List/updateDlg).
	NSMutableDictionary<NSNumber *, id> *_controls;

	// Page controls addressed by id.
	NSButton *_foldCompactCheck;               // IDC_FOLDER_FOLD_COMPACT
	NSButton *_prefixChecks[8];                // IDC_KEYWORDn_PREFIX_CHECK
	NSButton *_foldingCommentsCheck;           // IDC_FOLDING_OF_COMMENTS
	NSButton *_pureLCRadios[3];                // ALLOW_ANYWHERE / FORCE_AT_BOL / ALLOW_WHITESPACE
	NSButton *_decSepRadios[3];                // DOT / COMMA / BOTH

	BOOL _created;                             // Window::isCreated
	bool _status;                              // DOCK/UNDOCK (:1025 WM_INITDIALOG _status = UNDOCK)
	BOOL _visible;
}

- (NSWindow *)window
{
	return _window;
}

+ (instancetype)sharedInstance
{
	return s_instance;
}

+ (const UserLangContainer *)currentContainer
{
	// setUserLexer's nullptr-name fallback (ScintillaEditView.cpp:1103).
	return s_instance ? s_instance->_pCurrentUserLang.get() : nullptr;
}

- (instancetype)initWithDispatcher:(NppCommandDispatcher *)dispatcher editorView:(NppEditorView *)editorView
{
	self = [super init];
	if (self)
	{
		_dispatcher = dispatcher;
		s_instance = self;
		s_pScintilla = editorView;   // UserDefineDialog::init/_pScintilla

		// UserDefineDialog ctor (:903-929) — the 24-style preview container.
		_pCurrentUserLang = std::make_unique<UserLangContainer>();
		static const int styleIds[] = {
			SCE_USER_STYLE_DEFAULT, SCE_USER_STYLE_COMMENT, SCE_USER_STYLE_COMMENTLINE,
			SCE_USER_STYLE_NUMBER, SCE_USER_STYLE_KEYWORD1, SCE_USER_STYLE_KEYWORD2,
			SCE_USER_STYLE_KEYWORD3, SCE_USER_STYLE_KEYWORD4, SCE_USER_STYLE_KEYWORD5,
			SCE_USER_STYLE_KEYWORD6, SCE_USER_STYLE_KEYWORD7, SCE_USER_STYLE_KEYWORD8,
			SCE_USER_STYLE_OPERATOR, SCE_USER_STYLE_FOLDER_IN_CODE1, SCE_USER_STYLE_FOLDER_IN_CODE2,
			SCE_USER_STYLE_FOLDER_IN_COMMENT, SCE_USER_STYLE_DELIMITER1, SCE_USER_STYLE_DELIMITER2,
			SCE_USER_STYLE_DELIMITER3, SCE_USER_STYLE_DELIMITER4, SCE_USER_STYLE_DELIMITER5,
			SCE_USER_STYLE_DELIMITER6, SCE_USER_STYLE_DELIMITER7, SCE_USER_STYLE_DELIMITER8,
		};
		for (int id : styleIds)
			_pCurrentUserLang->_styles.addStyler(id, globalMappper().styleNameMapper[id]);

		// WM_INITDIALOG :1034 — _pUserLang = _pCurrentUserLang.get().
		s_pUserLang = _pCurrentUserLang.get();

		_controls = [NSMutableDictionary dictionary];
	}
	return self;
}

- (UserLangContainer *)currentUserLang
{
	return _pCurrentUserLang.get();
}

- (BOOL)isCreated { return _created; }
- (BOOL)isVisible { return _visible; }
- (BOOL)isDocked { return _status; }   // isDocked() :347

// ---------------------------------------------------------------------------
// doDialog / build (WM_INITDIALOG :1032-1113)
// ---------------------------------------------------------------------------

- (void)doDialog
{
	if (!_created)
		[self build];
	[self display:YES];
}

- (void)build
{
	_contentView = [[NppUdlFlippedView alloc] initWithFrame:NSMakeRect(0, 0, kDlgW, kDlgH)];

	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW, kDlgH)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskUtilityWindow)
					backing:NSBackingStoreBuffered
					  defer:NO];
	_window.releasedWhenClosed = NO;
	_window.delegate = self;
	_window.contentView = _contentView;

	// rc :228-241 — row 1.
	[self rightLabel:@"User language:" frame:NSMakeRect(0 * kDLU, 2 * kDLU, 63 * kDLU, 8 * kDLU)];
	_langCombo = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(64 * kDLU, 1 * kDLU, 90 * kDLU, 21 * kDLU) pullsDown:NO];
	_langCombo.target = self;
	_langCombo.action = @selector(langComboChanged);
	[_contentView addSubview:_langCombo];
	[self pushButton:@"Create new..." frame:NSMakeRect(161 * kDLU, 1 * kDLU, 62 * kDLU, 14 * kDLU) tag:IDC_ADDNEW_BUTTON];
	[self pushButton:@"Save as..." frame:NSMakeRect(226 * kDLU, 1 * kDLU, 62 * kDLU, 14 * kDLU) tag:IDC_SAVEAS_BUTTON];
	_renameButton = [self pushButton:@"Rename" frame:NSMakeRect(290 * kDLU, 1 * kDLU, 62 * kDLU, 14 * kDLU) tag:IDC_RENAME_BUTTON];
	_removeButton = [self pushButton:@"Remove" frame:NSMakeRect(354 * kDLU, 1 * kDLU, 62 * kDLU, 14 * kDLU) tag:IDC_REMOVELANG_BUTTON];

	// rc :235-238 — row 2.
	[self pushButton:@"Import..." frame:NSMakeRect(23 * kDLU, 21 * kDLU, 62 * kDLU, 14 * kDLU) tag:IDC_IMPORT_BUTTON];
	[self pushButton:@"Export..." frame:NSMakeRect(92 * kDLU, 21 * kDLU, 62 * kDLU, 14 * kDLU) tag:IDC_EXPORT_BUTTON];
	_ignoreCaseCheck = [self check:@"Ignore case" frame:NSMakeRect(162 * kDLU, 24 * kDLU, 110 * kDLU, 10 * kDLU) tag:IDC_LANGNAME_IGNORECASE_CHECK];
	_extStatic = [self rightLabel:@"Ext.:" frame:NSMakeRect(275 * kDLU, 25 * kDLU, 50 * kDLU, 8 * kDLU)];
	_extEdit = [[NSTextField alloc] initWithFrame:NSMakeRect(330 * kDLU, 23 * kDLU, 70 * kDLU, 12 * kDLU)];
	_extEdit.delegate = self;
	[_contentView addSubview:_extEdit];

	// rc :240 — Dock.
	_dockButton = [self pushButton:@"Dock" frame:NSMakeRect(425 * kDLU, 1 * kDLU, 50 * kDLU, 14 * kDLU) tag:IDC_DOCK_BUTTON];

	// rc :241-242 — transparency (the reference shows these only when
	// isTransparentAvailable; NSWindow.alphaValue is the native equivalent,
	// so they start visible while undocked).
	_transparentCheck = [self check:@"Transparency" frame:NSMakeRect(408 * kDLU, 24 * kDLU, 66 * kDLU, 10 * kDLU) tag:IDC_UD_TRANSPARENT_CHECK];
	_percentageSlider = [[NSSlider alloc] initWithFrame:NSMakeRect(422 * kDLU, 35 * kDLU, 53 * kDLU, 10 * kDLU)];
	_percentageSlider.minValue = 20;
	_percentageSlider.maxValue = 200;
	_percentageSlider.doubleValue = 150;      // TBM_SETPOS 150 (:1084)
	_percentageSlider.enabled = NO;           // unchecked at start (:1085-1086)
	_percentageSlider.target = self;
	_percentageSlider.action = @selector(transparencySliderChanged:);
	[_contentView addSubview:_percentageSlider];

	// :1036-1060 — the four child pages under the NSTabView (ControlsTab).
	_tabView = [[NSTabView alloc] initWithFrame:NSMakeRect(6 * kDLU, 35 * kDLU, (490 - 12) * kDLU, (470 - 6 - 35) * kDLU)];
	[_tabView addTabViewItem:[self tabItem:@"Folder & Default" build:^void (NppUdlFlippedView *page) { [self buildFolderPage:page]; }]];
	[_tabView addTabViewItem:[self tabItem:@"Keywords Lists" build:^void (NppUdlFlippedView *page) { [self buildKeywordsPage:page]; }]];
	[_tabView addTabViewItem:[self tabItem:@"Comment & Number" build:^void (NppUdlFlippedView *page) { [self buildCommentPage:page]; }]];
	[_tabView addTabViewItem:[self tabItem:@"Operators & Delimiters" build:^void (NppUdlFlippedView *page) { [self buildSymbolsPage:page]; }]];
	[_contentView addSubview:_tabView];
	// The key loop has to be rebuilt when the page changes: the stops on screen change
	// with it (NppViewIsOnScreen declines a control on a page nobody selected), and the
	// tab view re-points the relay AppKit owns inside itself (the relay paragraph in
	// NppInstallDialogKeyLoop). Measured with tabloop2.m: a four-stop chain that worked
	// became a chain of one after selectTabViewItemAtIndex:.
	[_tabView setDelegate:self];

	// :1073-1076 — reloadLangCombo + select 0 + enableLangAndControlsBy(0).
	[self reloadLangCombo];
	[_langCombo selectItemAtIndex:0];
	[self enableLangAndControlsBy:0];

	// :1095-1105 — the runtime caption.
	// _itow(x, temp, 10) -> std::to_wstring (the port's int-to-decimal idiom).
	std::wstring udlVersion = L"User Defined Language v.";
	udlVersion += std::to_wstring(SCE_UDL_VERSION_MAJOR);
	udlVersion += L".";
	udlVersion += std::to_wstring(SCE_UDL_VERSION_MINOR);
	udlVersion += L".";
	udlVersion += std::to_wstring(SCE_UDL_VERSION_BUILD);
	udlVersion += L".";
	udlVersion += std::to_wstring(SCE_UDL_VERSION_REVISION);
	_window.title = NSStringFromW(udlVersion);

	_created = YES;
	[_window center];
}

- (NSTabViewItem *)tabItem:(NSString *)label build:(void (^)(NppUdlFlippedView *))buildBlock
{
	NSTabViewItem *item = [[NSTabViewItem alloc] initWithIdentifier:label];
	NppUdlFlippedView *page = [[NppUdlFlippedView alloc] initWithFrame:NSMakeRect(0, 0, 466 * kDLU, 415 * kDLU)];
	buildBlock(page);
	item.view = page;
	return item;
}

// ---- rc page builders ------------------------------------------------------

- (void)buildFolderPage:(NppUdlFlippedView *)page
{
	// IDD_FOLDER_STYLE_DLG (rc :21-55).
	[self group:@"Documentation" inPage:page frame:NSMakeRect(12 * kDLU, 14 * kDLU, 210 * kDLU, 49 * kDLU)];
	[self linkButton:@"User Defined Languages online help" inPage:page
	       frame:NSMakeRect(19 * kDLU, 35 * kDLU, 200 * kDLU, 13 * kDLU)];   // IDC_WEB_HELP_LINK
	[self pushButton:@"Styler" inPage:page frame:NSMakeRect(87 * kDLU, 94 * kDLU, 54 * kDLU, 14 * kDLU) tag:IDC_DEFAULT_STYLER];
	[self group:@"Default style" inPage:page frame:NSMakeRect(12 * kDLU, 71 * kDLU, 210 * kDLU, 49 * kDLU)];
	_foldCompactCheck = [self check:@"Fold compact (fold empty lines too)" inPage:page
	                          frame:NSMakeRect(12 * kDLU, 143 * kDLU, 152 * kDLU, 10 * kDLU) tag:IDC_FOLDER_FOLD_COMPACT];

	// Folding in comment style.
	[self group:@"Folding in comment style" inPage:page frame:NSMakeRect(241 * kDLU, 14 * kDLU, 210 * kDLU, 156 * kDLU)];
	[self pushButton:@"Styler" inPage:page frame:NSMakeRect(252 * kDLU, 30 * kDLU, 54 * kDLU, 14 * kDLU) tag:IDC_FOLDER_IN_COMMENT_STYLER];
	[self leftLabel:@"Open:" inPage:page frame:NSMakeRect(252 * kDLU, 53 * kDLU, 113 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(252 * kDLU, 62 * kDLU, 190 * kDLU, 22 * kDLU) tag:IDC_FOLDER_IN_COMMENT_OPEN_EDIT];
	[self leftLabel:@"Middle:" inPage:page frame:NSMakeRect(252 * kDLU, 89 * kDLU, 113 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(252 * kDLU, 99 * kDLU, 190 * kDLU, 22 * kDLU) tag:IDC_FOLDER_IN_COMMENT_MIDDLE_EDIT];
	[self leftLabel:@"Close:" inPage:page frame:NSMakeRect(252 * kDLU, 126 * kDLU, 113 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(252 * kDLU, 137 * kDLU, 190 * kDLU, 22 * kDLU) tag:IDC_FOLDER_IN_COMMENT_CLOSE_EDIT];

	// Folding in code 1 style.
	[self group:@"Folding in code 1 style" inPage:page frame:NSMakeRect(12 * kDLU, 186 * kDLU, 210 * kDLU, 156 * kDLU)];
	[self pushButton:@"Styler" inPage:page frame:NSMakeRect(22 * kDLU, 203 * kDLU, 54 * kDLU, 14 * kDLU) tag:IDC_FOLDER_IN_CODE1_STYLER];
	[self leftLabel:@"Open:" inPage:page frame:NSMakeRect(23 * kDLU, 224 * kDLU, 113 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(22 * kDLU, 236 * kDLU, 190 * kDLU, 22 * kDLU) tag:IDC_FOLDER_IN_CODE1_OPEN_EDIT];
	[self leftLabel:@"Middle:" inPage:page frame:NSMakeRect(23 * kDLU, 262 * kDLU, 113 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(22 * kDLU, 273 * kDLU, 190 * kDLU, 22 * kDLU) tag:IDC_FOLDER_IN_CODE1_MIDDLE_EDIT];
	[self leftLabel:@"Close:" inPage:page frame:NSMakeRect(23 * kDLU, 299 * kDLU, 113 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(22 * kDLU, 311 * kDLU, 190 * kDLU, 22 * kDLU) tag:IDC_FOLDER_IN_CODE1_CLOSE_EDIT];

	// Folding in code 2 style (separators needed).
	[self group:@"Folding in code 2 style (separators needed)" inPage:page frame:NSMakeRect(242 * kDLU, 186 * kDLU, 210 * kDLU, 156 * kDLU)];
	[self pushButton:@"Styler" inPage:page frame:NSMakeRect(253 * kDLU, 202 * kDLU, 54 * kDLU, 14 * kDLU) tag:IDC_FOLDER_IN_CODE2_STYLER];
	[self leftLabel:@"Open:" inPage:page frame:NSMakeRect(253 * kDLU, 224 * kDLU, 113 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(253 * kDLU, 236 * kDLU, 190 * kDLU, 22 * kDLU) tag:IDC_FOLDER_IN_CODE2_OPEN_EDIT];
	[self leftLabel:@"Middle:" inPage:page frame:NSMakeRect(253 * kDLU, 261 * kDLU, 113 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(253 * kDLU, 273 * kDLU, 190 * kDLU, 22 * kDLU) tag:IDC_FOLDER_IN_CODE2_MIDDLE_EDIT];
	[self leftLabel:@"Close:" inPage:page frame:NSMakeRect(253 * kDLU, 298 * kDLU, 113 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(253 * kDLU, 311 * kDLU, 190 * kDLU, 22 * kDLU) tag:IDC_FOLDER_IN_CODE2_CLOSE_EDIT];
}

- (void)buildKeywordsPage:(NppUdlFlippedView *)page
{
	// IDD_KEYWORD_STYLE_DLG (rc :112-146) — the eight groups.
	struct KwGroup { int base; NSString *title; CGFloat gx, gy, sx, sy, px, py, pw, ex, ey; };
	const KwGroup groups[8] = {
		{ IDC_KEYWORD1, @"1st group",   9,  17,  19,  27,  89,  31, 68,  19,  44 },
		{ IDC_KEYWORD2, @"2nd group", 252,  17, 262,  26, 332,  31, 68, 262,  44 },
		{ IDC_KEYWORD3, @"3rd group",  10, 111,  19, 120,  89, 125, 68,  19, 138 },
		{ IDC_KEYWORD4, @"4th group", 252, 111, 262, 120, 332, 125, 68, 262, 138 },
		{ IDC_KEYWORD5, @"5th group",  10, 206,  19, 215,  89, 220, 68,  19, 233 },
		{ IDC_KEYWORD6, @"6th group", 252, 206, 262, 215, 332, 220, 68, 262, 233 },
		{ IDC_KEYWORD7, @"7th group",  10, 302,  19, 311,  89, 315, 72,  19, 329 },
		{ IDC_KEYWORD8, @"8th group", 252, 302, 262, 311, 332, 315, 72, 262, 329 },
	};
	for (int i = 0; i < 8; ++i)
	{
		const KwGroup &g = groups[i];
		[self group:g.title inPage:page frame:NSMakeRect(g.gx * kDLU, g.gy * kDLU, 200 * kDLU, 85 * kDLU)];
		[self pushButton:@"Styler" inPage:page frame:NSMakeRect(g.sx * kDLU, g.sy * kDLU, 53 * kDLU, 14 * kDLU) tag:g.base + 22];
		_prefixChecks[i] = [self check:@"Prefix mode" inPage:page
		                         frame:NSMakeRect(g.px * kDLU, g.py * kDLU, g.pw * kDLU, 10 * kDLU)
		                           tag:g.base + 21];
		// EM_LIMITTEXT 128k (:300-308) — Tier-3: NSTextView is unbounded;
		// the max_char truncation in setKeywords2List keeps the data cap.
		[self multiEditInPage:page frame:NSMakeRect(g.ex * kDLU, g.ey * kDLU, 180 * kDLU, 50 * kDLU) tag:g.base + 20];
	}
}

- (void)buildCommentPage:(NppUdlFlippedView *)page
{
	// IDD_COMMENT_STYLE_DLG (rc :149-219).
	[self group:@"Line comment position" inPage:page frame:NSMakeRect(11 * kDLU, 7 * kDLU, 156 * kDLU, 57 * kDLU)];
	_foldingCommentsCheck = [self check:@"Allow folding of comments" inPage:page
	                              frame:NSMakeRect(188 * kDLU, 14 * kDLU, 131 * kDLU, 10 * kDLU) tag:IDC_FOLDING_OF_COMMENTS];
	_pureLCRadios[0] = [self radio:@"Allow anywhere" inPage:page frame:NSMakeRect(33 * kDLU, 22 * kDLU, 121 * kDLU, 10 * kDLU) tag:IDC_ALLOW_ANYWHERE];
	_pureLCRadios[1] = [self radio:@"Force at beginning of line" inPage:page frame:NSMakeRect(33 * kDLU, 34 * kDLU, 121 * kDLU, 10 * kDLU) tag:IDC_FORCE_AT_BOL];
	_pureLCRadios[2] = [self radio:@"Allow preceding whitespace" inPage:page frame:NSMakeRect(33 * kDLU, 46 * kDLU, 121 * kDLU, 10 * kDLU) tag:IDC_ALLOW_WHITESPACE];

	[self group:@"Comment line style" inPage:page frame:NSMakeRect(10 * kDLU, 71 * kDLU, 219 * kDLU, 94 * kDLU)];
	[self pushButton:@"Styler" inPage:page frame:NSMakeRect(169 * kDLU, 85 * kDLU, 54 * kDLU, 14 * kDLU) tag:IDC_COMMENTLINE_STYLER];
	[self rightLabel:@"Open:" inPage:page frame:NSMakeRect(12 * kDLU, 105 * kDLU, 71 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(85 * kDLU, 105 * kDLU, 138 * kDLU, 12 * kDLU) tag:IDC_COMMENTLINE_OPEN_EDIT];
	[self rightLabel:@"Continue character:" inPage:page frame:NSMakeRect(12 * kDLU, 126 * kDLU, 71 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(85 * kDLU, 124 * kDLU, 138 * kDLU, 12 * kDLU) tag:IDC_COMMENTLINE_CONTINUE_EDIT];
	[self rightLabel:@"Close:" inPage:page frame:NSMakeRect(12 * kDLU, 145 * kDLU, 71 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(85 * kDLU, 144 * kDLU, 138 * kDLU, 12 * kDLU) tag:IDC_COMMENTLINE_CLOSE_EDIT];

	[self group:@"Comment style" inPage:page frame:NSMakeRect(238 * kDLU, 71 * kDLU, 219 * kDLU, 94 * kDLU)];
	[self pushButton:@"Styler" inPage:page frame:NSMakeRect(396 * kDLU, 85 * kDLU, 54 * kDLU, 14 * kDLU) tag:IDC_COMMENT_STYLER];
	[self rightLabel:@"Open:" inPage:page frame:NSMakeRect(242 * kDLU, 113 * kDLU, 67 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(312 * kDLU, 112 * kDLU, 138 * kDLU, 12 * kDLU) tag:IDC_COMMENT_OPEN_EDIT];
	[self rightLabel:@"Close:" inPage:page frame:NSMakeRect(242 * kDLU, 141 * kDLU, 68 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(312 * kDLU, 140 * kDLU, 138 * kDLU, 12 * kDLU) tag:IDC_COMMENT_CLOSE_EDIT];

	[self group:@"Number style" inPage:page frame:NSMakeRect(10 * kDLU, 174 * kDLU, 447 * kDLU, 190 * kDLU)];
	[self pushButton:@"Styler" inPage:page frame:NSMakeRect(376 * kDLU, 185 * kDLU, 54 * kDLU, 14 * kDLU) tag:IDC_NUMBER_STYLER];
	[self rightLabel:@"Prefix 1:" inPage:page frame:NSMakeRect(14 * kDLU, 204 * kDLU, 45 * kDLU, 8 * kDLU)];
	[self rightLabel:@"Prefix 2:" inPage:page frame:NSMakeRect(245 * kDLU, 204 * kDLU, 45 * kDLU, 8 * kDLU)];
	[self rightLabel:@"Extras 1:" inPage:page frame:NSMakeRect(14 * kDLU, 235 * kDLU, 45 * kDLU, 8 * kDLU)];
	[self rightLabel:@"Extras 2:" inPage:page frame:NSMakeRect(245 * kDLU, 235 * kDLU, 45 * kDLU, 8 * kDLU)];
	[self rightLabel:@"Suffix 1:" inPage:page frame:NSMakeRect(14 * kDLU, 266 * kDLU, 45 * kDLU, 8 * kDLU)];
	[self rightLabel:@"Suffix 2:" inPage:page frame:NSMakeRect(245 * kDLU, 266 * kDLU, 45 * kDLU, 8 * kDLU)];
	[self rightLabel:@"Range:" inPage:page frame:NSMakeRect(14 * kDLU, 298 * kDLU, 45 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(63 * kDLU, 204 * kDLU, 136 * kDLU, 21 * kDLU) tag:IDC_NUMBER_PREFIX1_EDIT];
	[self multiEditInPage:page frame:NSMakeRect(294 * kDLU, 204 * kDLU, 136 * kDLU, 21 * kDLU) tag:IDC_NUMBER_PREFIX2_EDIT];
	[self multiEditInPage:page frame:NSMakeRect(63 * kDLU, 235 * kDLU, 136 * kDLU, 21 * kDLU) tag:IDC_NUMBER_EXTRAS1_EDIT];
	[self multiEditInPage:page frame:NSMakeRect(295 * kDLU, 235 * kDLU, 136 * kDLU, 21 * kDLU) tag:IDC_NUMBER_EXTRAS2_EDIT];
	[self multiEditInPage:page frame:NSMakeRect(63 * kDLU, 266 * kDLU, 136 * kDLU, 21 * kDLU) tag:IDC_NUMBER_SUFFIX1_EDIT];
	[self multiEditInPage:page frame:NSMakeRect(295 * kDLU, 266 * kDLU, 136 * kDLU, 21 * kDLU) tag:IDC_NUMBER_SUFFIX2_EDIT];
	[self multiEditInPage:page frame:NSMakeRect(63 * kDLU, 298 * kDLU, 136 * kDLU, 21 * kDLU) tag:IDC_NUMBER_RANGE_EDIT];
	[self group:@"Decimal separator" inPage:page frame:NSMakeRect(295 * kDLU, 299 * kDLU, 136 * kDLU, 53 * kDLU)];
	_decSepRadios[0] = [self radio:@"Dot" inPage:page frame:NSMakeRect(319 * kDLU, 310 * kDLU, 59 * kDLU, 10 * kDLU) tag:IDC_DOT_RADIO];
	_decSepRadios[1] = [self radio:@"Comma" inPage:page frame:NSMakeRect(319 * kDLU, 322 * kDLU, 59 * kDLU, 10 * kDLU) tag:IDC_COMMA_RADIO];
	_decSepRadios[2] = [self radio:@"Both" inPage:page frame:NSMakeRect(319 * kDLU, 335 * kDLU, 59 * kDLU, 10 * kDLU) tag:IDC_BOTH_RADIO];
}

- (void)buildSymbolsPage:(NppUdlFlippedView *)page
{
	// IDD_SYMBOL_STYLE_DLG (rc :58-110).
	[self group:@"Operators style" inPage:page frame:NSMakeRect(8 * kDLU, 3 * kDLU, 451 * kDLU, 55 * kDLU)];
	[self pushButton:@"Styler" inPage:page frame:NSMakeRect(14 * kDLU, 12 * kDLU, 54 * kDLU, 14 * kDLU) tag:IDC_OPERATOR_STYLER];
	[self rightLabel:@"Operators 1" inPage:page frame:NSMakeRect(142 * kDLU, 20 * kDLU, 75 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(15 * kDLU, 31 * kDLU, 205 * kDLU, 19 * kDLU) tag:IDC_OPERATOR1_EDIT];
	[self rightLabel:@"Operators 2 (separators required)" inPage:page frame:NSMakeRect(328 * kDLU, 20 * kDLU, 124 * kDLU, 8 * kDLU)];
	[self multiEditInPage:page frame:NSMakeRect(247 * kDLU, 31 * kDLU, 206 * kDLU, 19 * kDLU) tag:IDC_OPERATOR2_EDIT];

	struct DelimGroup { int base; NSString *title; CGFloat gx, gy, sx, sy, ex; };
	const DelimGroup groups[8] = {
		{ IDC_DELIMITER1, @"Delimiter 1 style",   8,  63, 162,  71,  72 },
		{ IDC_DELIMITER2, @"Delimiter 2 style", 245,  63, 399,  71, 309 },
		{ IDC_DELIMITER3, @"Delimiter 3 style",   8, 148, 162, 156,  72 },
		{ IDC_DELIMITER4, @"Delimiter 4 style", 245, 148, 399, 156, 309 },
		{ IDC_DELIMITER5, @"Delimiter 5 style",   8, 234, 162, 242,  72 },
		{ IDC_DELIMITER6, @"Delimiter 6 style", 245, 234, 399, 242, 309 },
		{ IDC_DELIMITER7, @"Delimiter 7 style",   8, 320, 162, 328,  72 },
		{ IDC_DELIMITER8, @"Delimiter 8 style", 245, 320, 399, 328, 309 },
	};
	for (const DelimGroup &g : groups)
	{
		[self group:g.title inPage:page frame:NSMakeRect(g.gx * kDLU, g.gy * kDLU, 212 * kDLU, 82 * kDLU)];
		[self pushButton:@"Styler" inPage:page frame:NSMakeRect(g.sx * kDLU, g.sy * kDLU, 54 * kDLU, 14 * kDLU) tag:g.base + 23];
		const CGFloat rowY = g.gy + 25;
		[self rightLabel:@"Open:" inPage:page frame:NSMakeRect((g.gx + 4) * kDLU, (rowY + 2) * kDLU, 56 * kDLU, 8 * kDLU)];
		[self multiEditInPage:page frame:NSMakeRect(g.ex * kDLU, rowY * kDLU, 144 * kDLU, 12 * kDLU) tag:g.base + 17];
		[self rightLabel:@"Escape:" inPage:page frame:NSMakeRect((g.gx + 4) * kDLU, (rowY + 21) * kDLU, 56 * kDLU, 8 * kDLU)];
		[self multiEditInPage:page frame:NSMakeRect(g.ex * kDLU, (rowY + 19) * kDLU, 144 * kDLU, 12 * kDLU) tag:g.base + 18];
		[self rightLabel:@"Close:" inPage:page frame:NSMakeRect((g.gx + 4) * kDLU, (rowY + 39) * kDLU, 56 * kDLU, 8 * kDLU)];
		[self multiEditInPage:page frame:NSMakeRect(g.ex * kDLU, (rowY + 38) * kDLU, 144 * kDLU, 12 * kDLU) tag:g.base + 19];
	}
}

// ---- control factories -----------------------------------------------------

- (NSButton *)pushButton:(NSString *)title frame:(NSRect)fr tag:(NSInteger)tag
{
	return [self pushButton:title inPage:_contentView frame:fr tag:tag];
}

- (NSButton *)pushButton:(NSString *)title inPage:(NSView *)page frame:(NSRect)fr tag:(NSInteger)tag
{
	NSButton *b = [[NSButton alloc] initWithFrame:fr];
	b.title = title;
	b.bezelStyle = NSBezelStyleRounded;
	b.tag = tag;
	b.target = self;
	b.action = @selector(udlButton:);
	[page addSubview:b];
	return b;
}

- (NSButton *)linkButton:(NSString *)title inPage:(NSView *)page frame:(NSRect)fr
{
	NSButton *b = [[NSButton alloc] initWithFrame:fr];
	b.title = title;
	b.bezelStyle = NSBezelStyleInline;
	b.attributedTitle = [[NSAttributedString alloc] initWithString:title
		attributes:@{ NSLinkAttributeName : @"https://npp-user-manual.org/docs/user-defined-language-system/" }];
	b.target = self;
	b.action = @selector(webHelpLink:);
	// Not a Tab stop, and that is the reference's own decision rather than the port's:
	// IDC_WEB_HELP_LINK is a CTEXT with no WS_TABSTOP (UserDefineDialog.rc:27), and
	// URLCtrl::create only ORs SS_NOTIFY into the static's style (URLCtrl.cpp:33) — it
	// makes the label clickable, it does not put it in the tab order. The port needs a
	// real control to draw and handle a click at all, and AppKit makes every NSButton a
	// key-view stop, so the stop has to be declined here. Measured with linkclick.m: with
	// refusesFirstResponder set the button still answers its action when clicked, and it
	// keeps its accessibility role and its AXPress, so a screen reader still finds it —
	// exactly the reference's shape, where a mouse and a screen reader reach the link and
	// Tab does not. Contrast the Style Configurator's two links, which do carry
	// WS_TABSTOP (WordStyleDlg.rc:75-76) and are stops in the port.
	[b setRefusesFirstResponder:YES];
	[page addSubview:b];
	return b;
}

- (NSButton *)check:(NSString *)title frame:(NSRect)fr tag:(NSInteger)tag
{
	return [self check:title inPage:_contentView frame:fr tag:tag];
}

- (NSButton *)check:(NSString *)title inPage:(NSView *)page frame:(NSRect)fr tag:(NSInteger)tag
{
	NSButton *cb = [[NSButton alloc] initWithFrame:fr];
	cb.title = title;
	[cb setButtonType:NSButtonTypeSwitch];
	cb.tag = tag;
	cb.target = self;
	cb.action = @selector(udlButton:);
	[page addSubview:cb];
	_controls[@(tag)] = cb;
	return cb;
}

- (NSButton *)radio:(NSString *)title inPage:(NSView *)page frame:(NSRect)fr tag:(NSInteger)tag
{
	NSButton *rb = [[NSButton alloc] initWithFrame:fr];
	rb.title = title;
	[rb setButtonType:NSButtonTypeRadio];
	rb.tag = tag;
	rb.target = self;
	rb.action = @selector(udlButton:);
	[page addSubview:rb];
	_controls[@(tag)] = rb;
	return rb;
}

- (NSTextField *)rightLabel:(NSString *)title frame:(NSRect)fr
{
	return [self label:title alignment:NSTextAlignmentRight inPage:_contentView frame:fr];
}

- (NSTextField *)leftLabel:(NSString *)title inPage:(NSView *)page frame:(NSRect)fr
{
	return [self label:title alignment:NSTextAlignmentLeft inPage:page frame:fr];
}

- (NSTextField *)rightLabel:(NSString *)title inPage:(NSView *)page frame:(NSRect)fr
{
	return [self label:title alignment:NSTextAlignmentRight inPage:page frame:fr];
}

- (NSTextField *)label:(NSString *)title alignment:(NSTextAlignment)align inPage:(NSView *)page frame:(NSRect)fr
{
	NSTextField *tf = [NSTextField labelWithString:title];
	tf.alignment = align;
	tf.frame = fr;
	[page addSubview:tf];
	return tf;
}

- (void)group:(NSString *)title inPage:(NSView *)page frame:(NSRect)fr
{
	NSBox *box = [[NSBox alloc] initWithFrame:fr];
	[box setBoxType:NSBoxPrimary];
	box.title = title;
	[box setTitlePosition:NSAtTop];
	[page addSubview:box];
}

// The ES_MULTILINE | WS_VSCROLL edits: NSTextView in a bordered scroll
// view, registered under the reference id.
- (void)multiEditInPage:(NSView *)page frame:(NSRect)fr tag:(NSInteger)tag
{
	NSScrollView *sv = [[NSScrollView alloc] initWithFrame:fr];
	sv.hasVerticalScroller = YES;
	sv.borderType = NSBezelBorder;
	sv.autohidesScrollers = YES;

	NppUdlEdit *tv = [[NppUdlEdit alloc] initWithFrame:NSMakeRect(0, 0, fr.size.width, fr.size.height)];
	[[tv textContainer] setWidthTracksTextView:YES];
	[[tv textContainer] setContainerSize:NSMakeSize(fr.size.width, CGFLOAT_MAX)];
	tv.nppId = tag;
	tv.owner = self;
	tv.font = [NSFont systemFontOfSize:11];
	tv.textContainerInset = NSMakeSize(2, 1);
	[tv setRichText:NO];
	tv.allowsUndo = YES;
	sv.documentView = tv;
	[page addSubview:sv];
	_controls[@(tag)] = tv;
}

// ---------------------------------------------------------------------------
// reloadLangCombo (:936-946) / enableLangAndControlsBy (:996-1006) /
// updateDlg (:1008-1022) + the four page updateDlg chapters.
// ---------------------------------------------------------------------------

- (void)reloadLangCombo
{
	NppParameters& nppParam = NppParameters::getInstance();
	[_langCombo removeAllItems];
	[_langCombo addItemWithTitle:@"User Defined Language"];   // the generic entry
	for (int i = 0, nb = nppParam.getNbUserLang() ; i < nb ; ++i)
		[_langCombo addItemWithTitle:NSStringFromW(nppParam.getULCFromIndex(i)->getName())];
}

- (void)enableLangAndControlsBy:(NSInteger)index
{
	// :998 — the shared edit target.
	s_pUserLang = (index == 0)
		? _pCurrentUserLang.get()
		: NppParameters::getInstance().getULCFromIndex(static_cast<int>(index) - 1);

	if (index != 0)
		_extEdit.stringValue = NSStringFromW(s_pUserLang->_ext);

	// :1002-1005 — Ext./Rename/Remove hide for the generic entry.
	_extStatic.hidden = (index == 0);
	_extEdit.hidden = (index == 0);
	_renameButton.hidden = (index == 0);
	_removeButton.hidden = (index == 0);
}

- (void)updateDlg
{
	const NSInteger i = _langCombo.indexOfSelectedItem;
	if (i > 0)   // the first menu item is generic UDL (:1011-1015)
		NppParameters::getInstance().setUdlXmlDirtyFromIndex(static_cast<size_t>(i) - 1);

	_ignoreCaseCheck.state = s_pUserLang->_isCaseIgnored ? NSControlStateValueOn : NSControlStateValueOff;

	[self updateFolderPage];
	[self updateKeywordsPage];
	[self updateCommentPage];
	[self updateSymbolsPage];
}

- (void)updateFolderPage
{
	// FolderStyleDialog::updateDlg (:249-262).
	_foldCompactCheck.state = s_pUserLang->_foldCompact ? NSControlStateValueOn : NSControlStateValueOff;

	static const int ids[9] = {
		IDC_FOLDER_IN_CODE1_OPEN_EDIT, IDC_FOLDER_IN_CODE1_MIDDLE_EDIT, IDC_FOLDER_IN_CODE1_CLOSE_EDIT,
		IDC_FOLDER_IN_CODE2_OPEN_EDIT, IDC_FOLDER_IN_CODE2_MIDDLE_EDIT, IDC_FOLDER_IN_CODE2_CLOSE_EDIT,
		IDC_FOLDER_IN_COMMENT_OPEN_EDIT, IDC_FOLDER_IN_COMMENT_MIDDLE_EDIT, IDC_FOLDER_IN_COMMENT_CLOSE_EDIT,
	};
	static const int kwls[9] = {
		SCE_USER_KWLIST_FOLDERS_IN_CODE1_OPEN, SCE_USER_KWLIST_FOLDERS_IN_CODE1_MIDDLE, SCE_USER_KWLIST_FOLDERS_IN_CODE1_CLOSE,
		SCE_USER_KWLIST_FOLDERS_IN_CODE2_OPEN, SCE_USER_KWLIST_FOLDERS_IN_CODE2_MIDDLE, SCE_USER_KWLIST_FOLDERS_IN_CODE2_CLOSE,
		SCE_USER_KWLIST_FOLDERS_IN_COMMENT_OPEN, SCE_USER_KWLIST_FOLDERS_IN_COMMENT_MIDDLE, SCE_USER_KWLIST_FOLDERS_IN_COMMENT_CLOSE,
	};
	for (int i = 0 ; i < 9 ; ++i)
		[(NSTextView *)_controls[@(ids[i])] setString:NSStringFromA(s_pUserLang->_keywordLists[kwls[i]])];
}

- (void)updateKeywordsPage
{
	// KeyWordsStyleDialog::updateDlg (:418-437).
	static const int ids[8] = {
		IDC_KEYWORD1_EDIT, IDC_KEYWORD2_EDIT, IDC_KEYWORD3_EDIT, IDC_KEYWORD4_EDIT,
		IDC_KEYWORD5_EDIT, IDC_KEYWORD6_EDIT, IDC_KEYWORD7_EDIT, IDC_KEYWORD8_EDIT,
	};
	for (int i = 0 ; i < 8 ; ++i)
	{
		[(NSTextView *)_controls[@(ids[i])] setString:NSStringFromA(s_pUserLang->_keywordLists[SCE_USER_KWLIST_KEYWORDS1 + i])];
		_prefixChecks[i].state = s_pUserLang->_isPrefix[i] ? NSControlStateValueOn : NSControlStateValueOff;
	}
}

- (void)updateCommentPage
{
	// CommentStyleDialog::updateDlg (:616-651) — the 5 comment edits through
	// retrieve with the "00".."04" prefixes, then the flags + radios + the
	// 7 number edits.
	static const int ids[5] = {
		IDC_COMMENTLINE_OPEN_EDIT, IDC_COMMENTLINE_CONTINUE_EDIT, IDC_COMMENTLINE_CLOSE_EDIT,
		IDC_COMMENT_OPEN_EDIT, IDC_COMMENT_CLOSE_EDIT,
	};
	std::wstring src = string2wstring(s_pUserLang->_keywordLists[SCE_USER_KWLIST_COMMENTS]);
	for (int i = 0 ; i < 5 ; ++i)
	{
		const std::wstring prefix = udlPrefix(i);
		std::wstring dest(static_cast<size_t>(max_char), L'\0');
		udlRetrieve(dest.data(), dest.capacity(), src.c_str(), prefix.c_str());
		[(NSTextView *)_controls[@(ids[i])] setString:NSStringFromW(dest)];
	}

	_foldingCommentsCheck.state = s_pUserLang->_allowFoldOfComments ? NSControlStateValueOn : NSControlStateValueOff;

	_pureLCRadios[0].state = (s_pUserLang->_forcePureLC == PURE_LC_NONE) ? NSControlStateValueOn : NSControlStateValueOff;
	_pureLCRadios[1].state = (s_pUserLang->_forcePureLC == PURE_LC_BOL) ? NSControlStateValueOn : NSControlStateValueOff;
	_pureLCRadios[2].state = (s_pUserLang->_forcePureLC == PURE_LC_WSP) ? NSControlStateValueOn : NSControlStateValueOff;

	_decSepRadios[0].state = (s_pUserLang->_decimalSeparator == DECSEP_DOT) ? NSControlStateValueOn : NSControlStateValueOff;
	_decSepRadios[1].state = (s_pUserLang->_decimalSeparator == DECSEP_COMMA) ? NSControlStateValueOn : NSControlStateValueOff;
	_decSepRadios[2].state = (s_pUserLang->_decimalSeparator == DECSEP_BOTH) ? NSControlStateValueOn : NSControlStateValueOff;

	static const int numIds[7] = {
		IDC_NUMBER_PREFIX1_EDIT, IDC_NUMBER_PREFIX2_EDIT, IDC_NUMBER_EXTRAS1_EDIT, IDC_NUMBER_EXTRAS2_EDIT,
		IDC_NUMBER_SUFFIX1_EDIT, IDC_NUMBER_SUFFIX2_EDIT, IDC_NUMBER_RANGE_EDIT,
	};
	static const int numKwls[7] = {
		SCE_USER_KWLIST_NUMBER_PREFIX1, SCE_USER_KWLIST_NUMBER_PREFIX2,
		SCE_USER_KWLIST_NUMBER_EXTRAS1, SCE_USER_KWLIST_NUMBER_EXTRAS2,
		SCE_USER_KWLIST_NUMBER_SUFFIX1, SCE_USER_KWLIST_NUMBER_SUFFIX2,
		SCE_USER_KWLIST_NUMBER_RANGE,
	};
	for (int i = 0 ; i < 7 ; ++i)
		[(NSTextView *)_controls[@(numIds[i])] setString:NSStringFromA(s_pUserLang->_keywordLists[numKwls[i]])];
}

- (void)updateSymbolsPage
{
	// SymbolsStyleDialog::updateDlg (:653-696) — the 24 delimiter edits
	// through retrieve with the "00".."23" prefixes + the operator edits.
	static const int ids[24] = {
		IDC_DELIMITER1_BOUNDARYOPEN_EDIT, IDC_DELIMITER1_ESCAPE_EDIT, IDC_DELIMITER1_BOUNDARYCLOSE_EDIT,
		IDC_DELIMITER2_BOUNDARYOPEN_EDIT, IDC_DELIMITER2_ESCAPE_EDIT, IDC_DELIMITER2_BOUNDARYCLOSE_EDIT,
		IDC_DELIMITER3_BOUNDARYOPEN_EDIT, IDC_DELIMITER3_ESCAPE_EDIT, IDC_DELIMITER3_BOUNDARYCLOSE_EDIT,
		IDC_DELIMITER4_BOUNDARYOPEN_EDIT, IDC_DELIMITER4_ESCAPE_EDIT, IDC_DELIMITER4_BOUNDARYCLOSE_EDIT,
		IDC_DELIMITER5_BOUNDARYOPEN_EDIT, IDC_DELIMITER5_ESCAPE_EDIT, IDC_DELIMITER5_BOUNDARYCLOSE_EDIT,
		IDC_DELIMITER6_BOUNDARYOPEN_EDIT, IDC_DELIMITER6_ESCAPE_EDIT, IDC_DELIMITER6_BOUNDARYCLOSE_EDIT,
		IDC_DELIMITER7_BOUNDARYOPEN_EDIT, IDC_DELIMITER7_ESCAPE_EDIT, IDC_DELIMITER7_BOUNDARYCLOSE_EDIT,
		IDC_DELIMITER8_BOUNDARYOPEN_EDIT, IDC_DELIMITER8_ESCAPE_EDIT, IDC_DELIMITER8_BOUNDARYCLOSE_EDIT,
	};
	std::wstring src = string2wstring(s_pUserLang->_keywordLists[SCE_USER_KWLIST_DELIMITERS]);
	for (int i = 0 ; i < 24 ; ++i)
	{
		const std::wstring prefix = udlPrefix(i);
		std::wstring dest(static_cast<size_t>(max_char), L'\0');
		udlRetrieve(dest.data(), dest.capacity(), src.c_str(), prefix.c_str());
		[(NSTextView *)_controls[@(ids[i])] setString:NSStringFromW(dest)];
	}

	[(NSTextView *)_controls[@(IDC_OPERATOR1_EDIT)] setString:NSStringFromA(s_pUserLang->_keywordLists[SCE_USER_KWLIST_OPERATORS1])];
	[(NSTextView *)_controls[@(IDC_OPERATOR2_EDIT)] setString:NSStringFromA(s_pUserLang->_keywordLists[SCE_USER_KWLIST_OPERATORS2])];
}

// ---------------------------------------------------------------------------
// EN_CHANGE — setKeywords2List (:228-247, :398-416, :524-573, :810-901) +
// the live-preview styleChange (SharedParametersDialog::run_dlgProc :158-170).
// ---------------------------------------------------------------------------

- (std::wstring)editTextForId:(int)id
{
	// GetDlgItemText(_hSelf, id, _kwlBuffer.data(), max_char) — the
	// max_char-1 truncation + the len>0 test.
	NSTextView *tv = _controls[@(id)];
	std::wstring text = WFromNSString(tv.string);
	if (text.size() > static_cast<size_t>(max_char) - 1)
		text.resize(static_cast<size_t>(max_char) - 1);
	return text;
}

- (void)storeEdit:(int)id intoKwList:(int)kwl
{
	const std::wstring text = [self editTextForId:id];
	s_pUserLang->_keywordLists[kwl] = !text.empty() ? wstring2string(text) : "";
}

- (void)udlEditChanged:(NSTextView *)edit
{
	[self setKeywords2List:(int)[(NppUdlEdit *)edit nppId]];

	if (UdlPreviewActive())
		[s_pScintilla styleChange];
}

- (void)setKeywords2List:(int)id
{
	// The dialogMapper group (folder/keyword/number edits, verbatim in all
	// three reference pages).
	auto& dm = globalMappper().dialogMapper;
	if (dm.find(id) != dm.end())
	{
		[self storeEdit:id intoKwList:dm[id]];
		return;
	}

	switch (id)
	{
		case IDC_COMMENT_OPEN_EDIT :
		case IDC_COMMENT_CLOSE_EDIT :
		case IDC_COMMENTLINE_OPEN_EDIT :
		case IDC_COMMENTLINE_CONTINUE_EDIT :
		case IDC_COMMENTLINE_CLOSE_EDIT :
		{
			// CommentStyleDialog::setKeywords2List :551-572 — rebuild the
			// whole KWLIST_COMMENTS from the five edits.
			static const int ids[5] = {
				IDC_COMMENTLINE_OPEN_EDIT, IDC_COMMENTLINE_CONTINUE_EDIT, IDC_COMMENTLINE_CLOSE_EDIT,
				IDC_COMMENT_OPEN_EDIT, IDC_COMMENT_CLOSE_EDIT,
			};
			std::wstring newList(static_cast<size_t>(max_char), L'\0');
			for (int i = 0 ; i < 5 ; ++i)
			{
				s_kwlBuffer = [self editTextForId:ids[i]];
				const std::wstring prefix = udlPrefix(i);
				udlConvertTo(newList.data(), s_kwlBuffer.c_str(), prefix.c_str());
			}
			s_pUserLang->_keywordLists[SCE_USER_KWLIST_COMMENTS] = wstring2string(newList);
			break;
		}

		case IDC_OPERATOR1_EDIT:
			[self storeEdit:id intoKwList:SCE_USER_KWLIST_OPERATORS1];
			break;

		case IDC_OPERATOR2_EDIT:
			[self storeEdit:id intoKwList:SCE_USER_KWLIST_OPERATORS2];
			break;

		default:
		{
			// The 24 delimiter edits (:828-897) — rebuild KWLIST_DELIMITERS.
			static const int ids[24] = {
				IDC_DELIMITER1_BOUNDARYOPEN_EDIT, IDC_DELIMITER1_ESCAPE_EDIT, IDC_DELIMITER1_BOUNDARYCLOSE_EDIT,
				IDC_DELIMITER2_BOUNDARYOPEN_EDIT, IDC_DELIMITER2_ESCAPE_EDIT, IDC_DELIMITER2_BOUNDARYCLOSE_EDIT,
				IDC_DELIMITER3_BOUNDARYOPEN_EDIT, IDC_DELIMITER3_ESCAPE_EDIT, IDC_DELIMITER3_BOUNDARYCLOSE_EDIT,
				IDC_DELIMITER4_BOUNDARYOPEN_EDIT, IDC_DELIMITER4_ESCAPE_EDIT, IDC_DELIMITER4_BOUNDARYCLOSE_EDIT,
				IDC_DELIMITER5_BOUNDARYOPEN_EDIT, IDC_DELIMITER5_ESCAPE_EDIT, IDC_DELIMITER5_BOUNDARYCLOSE_EDIT,
				IDC_DELIMITER6_BOUNDARYOPEN_EDIT, IDC_DELIMITER6_ESCAPE_EDIT, IDC_DELIMITER6_BOUNDARYCLOSE_EDIT,
				IDC_DELIMITER7_BOUNDARYOPEN_EDIT, IDC_DELIMITER7_ESCAPE_EDIT, IDC_DELIMITER7_BOUNDARYCLOSE_EDIT,
				IDC_DELIMITER8_BOUNDARYOPEN_EDIT, IDC_DELIMITER8_ESCAPE_EDIT, IDC_DELIMITER8_BOUNDARYCLOSE_EDIT,
			};
			bool isDelim = false;
			for (int did : ids)
			{
				if (did == id) { isDelim = true; break; }
			}
			if (!isDelim)
				break;

			std::wstring newList(static_cast<size_t>(max_char), L'\0');
			for (int i = 0 ; i < 24 ; ++i)
			{
				s_kwlBuffer = [self editTextForId:ids[i]];
				const std::wstring prefix = udlPrefix(i);
				udlConvertTo(newList.data(), s_kwlBuffer.c_str(), prefix.c_str());
			}
			s_pUserLang->_keywordLists[SCE_USER_KWLIST_DELIMITERS] = wstring2string(newList);
			break;
		}
	}
}

// WM_VSCROLL on the IDC_UD_PERCENTAGE_SLIDER trackbar (run_dlgProc
// :1548-1560) — SetLayeredWindowAttributes(nAlpha = pos): NSWindow.alphaValue.
- (void)transparencySliderChanged:(NSSlider *)sender
{
	_window.alphaValue = sender.doubleValue / 100.0;
}

// NSTextField delegate — the main dialog's EN_CHANGE chapter (:1181-1187):
// the ext edit feeds the live container's _ext.
- (void)controlTextDidChange:(NSNotification *)notification
{
	if (notification.object == _extEdit)
		s_pUserLang->_ext = WFromNSString(_extEdit.stringValue);
}

// ---------------------------------------------------------------------------
// WM_COMMAND (:1179-1521) + the display/dock/close chapters.
// ---------------------------------------------------------------------------

// CBN_SELCHANGE IDC_LANGNAME_COMBO (:1192-1198).
- (void)langComboChanged
{
	[self enableLangAndControlsBy:_langCombo.indexOfSelectedItem];
	[self updateDlg];
}

// setPropertyByCheck (:114-122) — read the check, mirror into the flag,
// live-preview when the edited buffer is L_USER.
- (void)applyCheck:(NSInteger)tag toBool:(bool &)bool2set
{
	NSButton *cb = _controls[@(tag)];
	bool2set = cb.state == NSControlStateValueOn;

	if (UdlPreviewActive())
		[s_pScintilla styleChange];
}

- (void)udlButton:(NSButton *)sender
{
	switch (sender.tag)
	{
		// ---- shared flags (setPropertyByCheck) ----
		case IDC_FOLDER_FOLD_COMPACT:
			[self applyCheck:sender.tag toBool:s_pUserLang->_foldCompact];
			return;
		case IDC_LANGNAME_IGNORECASE_CHECK:
			[self applyCheck:sender.tag toBool:s_pUserLang->_isCaseIgnored];
			return;
		case IDC_FOLDING_OF_COMMENTS:
			[self applyCheck:sender.tag toBool:s_pUserLang->_allowFoldOfComments];
			return;
		case IDC_KEYWORD1_PREFIX_CHECK: [self applyCheck:sender.tag toBool:s_pUserLang->_isPrefix[0]]; return;
		case IDC_KEYWORD2_PREFIX_CHECK: [self applyCheck:sender.tag toBool:s_pUserLang->_isPrefix[1]]; return;
		case IDC_KEYWORD3_PREFIX_CHECK: [self applyCheck:sender.tag toBool:s_pUserLang->_isPrefix[2]]; return;
		case IDC_KEYWORD4_PREFIX_CHECK: [self applyCheck:sender.tag toBool:s_pUserLang->_isPrefix[3]]; return;
		case IDC_KEYWORD5_PREFIX_CHECK: [self applyCheck:sender.tag toBool:s_pUserLang->_isPrefix[4]]; return;
		case IDC_KEYWORD6_PREFIX_CHECK: [self applyCheck:sender.tag toBool:s_pUserLang->_isPrefix[5]]; return;
		case IDC_KEYWORD7_PREFIX_CHECK: [self applyCheck:sender.tag toBool:s_pUserLang->_isPrefix[6]]; return;
		case IDC_KEYWORD8_PREFIX_CHECK: [self applyCheck:sender.tag toBool:s_pUserLang->_isPrefix[7]]; return;

		// ---- line comment position radios (:465-480) ----
		case IDC_ALLOW_ANYWHERE:
		case IDC_FORCE_AT_BOL:
		case IDC_ALLOW_WHITESPACE:
		{
			// The reference reads the three checks in fixed order.
			if (_pureLCRadios[0].state == NSControlStateValueOn)
				s_pUserLang->_forcePureLC = PURE_LC_NONE;
			else if (_pureLCRadios[1].state == NSControlStateValueOn)
				s_pUserLang->_forcePureLC = PURE_LC_BOL;
			else if (_pureLCRadios[2].state == NSControlStateValueOn)
				s_pUserLang->_forcePureLC = PURE_LC_WSP;

			if (UdlPreviewActive())
				[s_pScintilla styleChange];
			return;
		}

		// ---- decimal separator radios (:481-496) ----
		case IDC_DOT_RADIO:
		case IDC_COMMA_RADIO:
		case IDC_BOTH_RADIO:
		{
			if (_decSepRadios[0].state == NSControlStateValueOn)
				s_pUserLang->_decimalSeparator = DECSEP_DOT;
			else if (_decSepRadios[1].state == NSControlStateValueOn)
				s_pUserLang->_decimalSeparator = DECSEP_COMMA;
			else if (_decSepRadios[2].state == NSControlStateValueOn)
				s_pUserLang->_decimalSeparator = DECSEP_BOTH;

			if (UdlPreviewActive())
				[s_pScintilla styleChange];
			return;
		}

		// ---- styler popup buttons ----
		case IDC_DEFAULT_STYLER:          [self openStyler:SCE_USER_STYLE_DEFAULT enabledNesters:SCE_USER_MASK_NESTING_NONE]; return;
		case IDC_FOLDER_IN_CODE1_STYLER:  [self openStyler:SCE_USER_STYLE_FOLDER_IN_CODE1 enabledNesters:SCE_USER_MASK_NESTING_NONE]; return;
		case IDC_FOLDER_IN_CODE2_STYLER:  [self openStyler:SCE_USER_STYLE_FOLDER_IN_CODE2 enabledNesters:SCE_USER_MASK_NESTING_NONE]; return;
		case IDC_FOLDER_IN_COMMENT_STYLER:[self openStyler:SCE_USER_STYLE_FOLDER_IN_COMMENT enabledNesters:SCE_USER_MASK_NESTING_NONE]; return;
		case IDC_KEYWORD1_STYLER:         [self openStyler:SCE_USER_STYLE_KEYWORD1 enabledNesters:SCE_USER_MASK_NESTING_NONE]; return;
		case IDC_KEYWORD2_STYLER:         [self openStyler:SCE_USER_STYLE_KEYWORD2 enabledNesters:SCE_USER_MASK_NESTING_NONE]; return;
		case IDC_KEYWORD3_STYLER:         [self openStyler:SCE_USER_STYLE_KEYWORD3 enabledNesters:SCE_USER_MASK_NESTING_NONE]; return;
		case IDC_KEYWORD4_STYLER:         [self openStyler:SCE_USER_STYLE_KEYWORD4 enabledNesters:SCE_USER_MASK_NESTING_NONE]; return;
		case IDC_KEYWORD5_STYLER:         [self openStyler:SCE_USER_STYLE_KEYWORD5 enabledNesters:SCE_USER_MASK_NESTING_NONE]; return;
		case IDC_KEYWORD6_STYLER:         [self openStyler:SCE_USER_STYLE_KEYWORD6 enabledNesters:SCE_USER_MASK_NESTING_NONE]; return;
		case IDC_KEYWORD7_STYLER:         [self openStyler:SCE_USER_STYLE_KEYWORD7 enabledNesters:SCE_USER_MASK_NESTING_NONE]; return;
		case IDC_KEYWORD8_STYLER:         [self openStyler:SCE_USER_STYLE_KEYWORD8 enabledNesters:SCE_USER_MASK_NESTING_NONE]; return;
		case IDC_NUMBER_STYLER:           [self openStyler:SCE_USER_STYLE_NUMBER enabledNesters:SCE_USER_MASK_NESTING_NONE]; return;
		case IDC_OPERATOR_STYLER:         [self openStyler:SCE_USER_STYLE_OPERATOR enabledNesters:SCE_USER_MASK_NESTING_NONE]; return;
		case IDC_COMMENTLINE_STYLER:      [self openStyler:SCE_USER_STYLE_COMMENTLINE]; return;
		case IDC_COMMENT_STYLER:          [self openStyler:SCE_USER_STYLE_COMMENT]; return;
		case IDC_DELIMITER1_STYLER:       [self openStyler:SCE_USER_STYLE_DELIMITER1]; return;
		case IDC_DELIMITER2_STYLER:       [self openStyler:SCE_USER_STYLE_DELIMITER2]; return;
		case IDC_DELIMITER3_STYLER:       [self openStyler:SCE_USER_STYLE_DELIMITER3]; return;
		case IDC_DELIMITER4_STYLER:       [self openStyler:SCE_USER_STYLE_DELIMITER4]; return;
		case IDC_DELIMITER5_STYLER:       [self openStyler:SCE_USER_STYLE_DELIMITER5]; return;
		case IDC_DELIMITER6_STYLER:       [self openStyler:SCE_USER_STYLE_DELIMITER6]; return;
		case IDC_DELIMITER7_STYLER:       [self openStyler:SCE_USER_STYLE_DELIMITER7]; return;
		case IDC_DELIMITER8_STYLER:       [self openStyler:SCE_USER_STYLE_DELIMITER8]; return;

		// ---- main window buttons ----
		case IDC_DOCK_BUTTON:
			[self performDockButton];
			return;

		case IDC_REMOVELANG_BUTTON:
			[self handleRemoveLang];
			return;

		case IDC_RENAME_BUTTON:
			[self handleRenameLang];
			return;

		case IDC_ADDNEW_BUTTON:
		case IDC_SAVEAS_BUTTON:
			[self handleAddNewOrSaveAs:(sender.tag == IDC_SAVEAS_BUTTON)];
			return;

		case IDC_IMPORT_BUTTON:
			[self handleImport];
			return;

		case IDC_EXPORT_BUTTON:
			[self handleExport];
			return;

		case IDC_UD_TRANSPARENT_CHECK:
		{
			// :1498-1511 — alpha on, alpha off, slider follows the check.
			const bool isChecked = sender.state == NSControlStateValueOn;
			if (isChecked)
				_window.alphaValue = _percentageSlider.doubleValue / 100.0;
			else
				_window.alphaValue = 1.0;
			_percentageSlider.enabled = isChecked;
			return;
		}

		default:
			break;
	}
}

- (void)openStyler:(int)stylerIndex
{
	[self openStyler:stylerIndex enabledNesters:-1];   // StylerDlg default (:440)
}

- (void)openStyler:(int)stylerIndex enabledNesters:(int)enabledNesters
{
	// The reference constructs the modal popup on the spot (:194-217).
	NppUdlStylerDialog *dlg = [[NppUdlStylerDialog alloc] initWithStylerIndex:stylerIndex
	                                                        enabledNesters:enabledNesters];
	[dlg runModalOverParent:_window];
}

- (void)webHelpLink:(id)sender
{
	// FolderStyleDialog WM_INITDIALOG :181-182 — the URLCtrl page link.
	[NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"https://npp-user-manual.org/docs/user-defined-language-system/"]];
}

// ---------------------------------------------------------------------------
// Remove (:1261-1297) / Rename (:1298-1351) / Create + Save as (:1353-1406).
// ---------------------------------------------------------------------------

- (void)handleRemoveLang
{
	NppParameters& nppParam = NppParameters::getInstance();

	if (!UdlMessageBoxYesNo(_window, @"Are you sure?", @"Remove the current language"))
		return;

	const NSInteger i = _langCombo.indexOfSelectedItem;
	NSString *langName = [_langCombo itemTitleAtIndex:i];
	if ([langName length] > 256)
		return;   // the reference's langNameLen 256 bail (:1275-1276)

	// combo: delete + select i-1 + the CBN_SELCHANGE re-post (:1281-1283)
	[_langCombo removeItemAtIndex:i];
	[_langCombo selectItemAtIndex:i - 1];
	[self langComboChanged];

	// userLangArray (:1286)
	nppParam.removeUserLang(static_cast<size_t>(i) - 1);

	// langMenu (:1289-1293) + WM_REMOVE_USERLANG (:1294)
	[_dispatcher udlMenuRemoveItemWithTag:IDM_LANG_USER + i];
	const std::wstring wName = WFromNSString(langName);
	[_dispatcher udlLanguageRemoved:wName.c_str()];

	// Tier-2 persistence (the reference writes at exit; the port writes now).
	[_dispatcher udlStructuralChange];
}

- (void)handleRenameLang
{
	NppParameters& nppParam = NppParameters::getInstance();

	const NSInteger i = _langCombo.indexOfSelectedItem;
	NSString *langName = [_langCombo itemTitleAtIndex:i];
	if ([langName length] > 256)
		return;

	// StringDlg (:1312-1315) — "Rename Current Language Name".
	NppStringInputPanel *panel = [[NppStringInputPanel alloc]
		initWithTitle:L"Rename Current Language Name"
		        label:L"Name"
		      initial:WFromNSString(langName).c_str()
		    maxLength:langNameLenMax - 1
		      restrictedChars:nullptr];
	NSString *newName = [panel runModal];
	if (!newName)
		return;

	if (nppParam.isExistingUserLangName(WFromNSString(newName).c_str()))
	{
		UdlMessageBox(_window,
			@"This name is used by another language,\rplease give another one.",
			@"UDL Error");
		[self handleRenameLang];   // the reference's PostMessage(IDC_RENAME_BUTTON) re-post
		return;
	}
	if (nppParam.getNbUserLang() >= NB_MAX_USER_LANG)
		return;

	// combo: delete + insert at i + select (:1333-1335)
	[_langCombo removeItemAtIndex:i];
	[_langCombo insertItemWithTitle:newName atIndex:i];
	[_langCombo selectItemAtIndex:i];

	// userLangArray (:1338-1339)
	UserLangContainer *userLangContainer = nppParam.getULCFromIndex(static_cast<int>(i) - 1);
	userLangContainer->_name = WFromNSString(newName);

	// langMenu (:1342-1346) + WM_RENAME_USERLANG (:1347)
	[_dispatcher udlMenuRenameItemWithTag:IDM_LANG_USER + i toName:newName];
	const std::wstring wOld = WFromNSString(langName);
	const std::wstring wNew = WFromNSString(newName);
	[_dispatcher udlLanguageRenamedFrom:wOld.c_str() to:wNew.c_str()];

	[_dispatcher udlStructuralChange];
}

- (void)handleAddNewOrSaveAs:(BOOL)isSaveAs
{
	NppParameters& nppParam = NppParameters::getInstance();

	NSInteger i = _langCombo.indexOfSelectedItem;
	if (i == 0)
		isSaveAs = NO;   // :1357-1358 — generic entry falls back to ADDNEW

	NSString *title = isSaveAs ? @"Save Current Language Name As..." : @"Create New Language...";

	NppStringInputPanel *panel = [[NppStringInputPanel alloc]
		initWithTitle:WFromNSString(title).c_str()
		        label:L"Name"
		      initial:L""
		    maxLength:langNameLenMax - 1
		      restrictedChars:nullptr];
	NSString *tmpName = [panel runModal];
	if (!tmpName || ![tmpName length])
		return;

	const std::wstring wNewName = WFromNSString(tmpName);
	const wchar_t *newName = wNewName.c_str();

	if (nppParam.isExistingUserLangName(newName))
	{
		UdlMessageBox(_window,
			@"This name is used by another language,\rplease give another one.",
			@"UDL Error");
		[self handleRenameLang];   // the reference re-posts IDC_RENAME_BUTTON here (:1383)
		return;
	}
	if (nppParam.getNbUserLang() >= NB_MAX_USER_LANG)
		return;

	// userLangArray (:1390-1391)
	const UserLangContainer *userLang = isSaveAs
		? nppParam.getULCFromIndex(static_cast<int>(i) - 1)
		: _pCurrentUserLang.get();
	const int newIndex = nppParam.addUserLangToEnd(userLang, newName);

	// combo (:1394-1396)
	[_langCombo addItemWithTitle:tmpName];
	[_langCombo selectItemAtIndex:newIndex + 1];
	[self langComboChanged];

	// langMenu (:1399-1402) — insert before the item IDM_LANG_USER+newIndex.
	[_dispatcher udlMenuInsertNamed:tmpName
	                      beforeTag:IDM_LANG_USER + newIndex
	                        withTag:IDM_LANG_USER + newIndex + 1];

	[_dispatcher udlStructuralChange];
}

// ---------------------------------------------------------------------------
// Import (:1408-1450) / Export (:1452-1496).
// ---------------------------------------------------------------------------

- (void)handleImport
{
	NppParameters& nppParam = NppParameters::getInstance();

	// CustomFileDialog .xml filter -> NSOpenPanel.
	NSOpenPanel *panel = [NSOpenPanel openPanel];
	panel.allowsMultipleSelection = NO;
	panel.canChooseDirectories = NO;
	UTType *xmlType = [UTType typeWithFilenameExtension:@"xml"];
	if (xmlType)
		panel.allowedContentTypes = @[ xmlType ];
	const std::wstring udlDir = nppParam.getUserDefineLangFolderPath();
	if (nppDoesFileExist(udlDir.c_str()))
		panel.directoryURL = [NSURL fileURLWithPath:NSStringFromW(udlDir)];

	if ([panel runModal] != NSModalResponseOK || !panel.URL)
		return;   // sourceFile.empty() break

	const std::wstring sourceFile = WFromNSString(panel.URL.path);
	const auto udlNumbersBeforeAfter = nppParam.importUDLFromFile(sourceFile);

	if (udlNumbersBeforeAfter.second - udlNumbersBeforeAfter.first != 0)
	{
		const NSInteger i = _langCombo.indexOfSelectedItem;
		[self reloadLangCombo];
		[_langCombo selectItemAtIndex:i];

		UdlMessageBox(_window, @"Import successful.", @"User Defined Language");

		// Language menu (:1433-1437) — each new name before IDM_LANG_USER+first.
		for (unsigned char j = udlNumbersBeforeAfter.first + 1; j <= udlNumbersBeforeAfter.second; ++j)
		{
			const wchar_t *newName = nppParam.getULCFromIndex(j - 1)->getName();
			[_dispatcher udlMenuInsertNamed:NSStringFromW(newName)
			                      beforeTag:IDM_LANG_USER + udlNumbersBeforeAfter.first
			                        withTag:IDM_LANG_USER + j];
		}

		[_dispatcher udlStructuralChange];
	}
	else
	{
		UdlMessageBox(_window, @"Failed to import.", @"User Defined Language");
	}
}

- (void)handleExport
{
	NppParameters& nppParam = NppParameters::getInstance();

	const NSInteger i2Export = _langCombo.indexOfSelectedItem;
	if (i2Export == 0)
	{
		UdlMessageBox(_window,
			@"Before exporting, save your language definition by clicking \"Save As...\" button",
			@"User Defined Language");
		return;
	}

	NSSavePanel *panel = [NSSavePanel savePanel];
	UTType *xmlType = [UTType typeWithFilenameExtension:@"xml"];
	if (xmlType)
		panel.allowedContentTypes = @[ xmlType ];
	const std::wstring udlDir = nppParam.getUserDefineLangFolderPath();
	if (nppDoesFileExist(udlDir.c_str()))
		panel.directoryURL = [NSURL fileURLWithPath:NSStringFromW(udlDir)];

	if ([panel runModal] != NSModalResponseOK || !panel.URL)
		return;

	const bool isSuccessful = nppParam.exportUDLToFile(static_cast<size_t>(i2Export) - 1, WFromNSString(panel.URL.path));
	if (isSuccessful)
		UdlMessageBox(_window, @"Export successful.", @"User Defined Language");
	else
		UdlMessageBox(_window, @"Failed to export.", @"User Defined Language");
}

// ---------------------------------------------------------------------------
// display / dock / close (changeStyle :948-994, IDC_DOCK_BUTTON :1219-1252,
// IDCANCEL :1254-1259, dockUserDlg/undockUserDlg Notepad_plus.cpp:5077-5130).
// ---------------------------------------------------------------------------

- (void)display:(BOOL)willBeShown
{
	_visible = willBeShown;
	if (_status)
	{
		// Docked: the container tab shows/hides the panel (the splitter-half
		// pane of the reference).
		[_dispatcher.docking showDockablePanel:self visible:willBeShown];
	}
	else
	{
		if (willBeShown)
		NppInstallDialogKeyLoop(_window);
		willBeShown ? [_window orderFront:nil] : [_window orderOut:nil];
		[self updateTransparencyVisibility];
	}
	[_dispatcher udlVisibilityChanged];
}

- (void)updateTransparencyVisibility
{
	// IDC_DOCK_BUTTON's transparency hide/restore (:1225-1229, :1238-1248):
	// the layered-window controls only exist while floating.
	const bool floating = !_status;
	_transparentCheck.hidden = !floating;
	_percentageSlider.hidden = !floating;
	if (floating && _transparentCheck.state == NSControlStateValueOn)
		_window.alphaValue = _percentageSlider.doubleValue / 100.0;
	else if (!floating)
		_window.alphaValue = 1.0;
}

- (void)performDockButton
{
	// :1223-1232 — dropping the alpha before the reparent.
	if (!_status)
	{
		_window.alphaValue = 1.0;
		_transparentCheck.hidden = YES;
		_percentageSlider.hidden = YES;
	}

	[self changeStyle];

	// :1236-1249 — restoring the alpha controls after an undock.
	if (!_status)
		[self updateTransparencyVisibility];

	// WM_DOCK/UNDOCK_USERDEFINE_DLG (:1250) -> dockUserDlg/undockUserDlg.
	[_dispatcher udlDockChanged:_status];
}

// changeStyle (:948-994) — flip the state, retitle the button, reparent.
// Tier-3: WS_POPUP<->WS_CHILD bit surgery + SplitterContainer RIGHT_FIX map
// to the docking manager's right container (the panel protocol); the float
// window is the WS_POPUP host.
- (void)changeStyle
{
	_status = !_status;
	_dockButton.title = _status ? @"Undock" : @"Dock";

	if (_status)
	{
		// dockUserDlg: the dialog joins the right container.
		[_window orderOut:nil];
		[_dispatcher.docking registerDockablePanel:self];
		[_dispatcher.docking showDockablePanel:self visible:YES];
		_visible = YES;
	}
	else
	{
		// undockUserDlg: leave the container, rehost + show the float window.
		[_dispatcher.docking removeDockablePanel:self];
		// The window still holds the (now detached) content view as its
		// contentView slot — swap through a blank so re-assigning actually
		// re-installs the view hierarchy.
		_window.contentView = [[NSView alloc] initWithFrame:_contentView.frame];
		_window.contentView = _contentView;
		// The container's showDockablePanel(visible:NO) leaves the panel
		// view hidden — the float window is shown by the WM_SIZE-driven
		// re-display of the reference, so the rehosted view must come back
		// visible (Tier note: the container's hide bookkeeping).
		_contentView.hidden = NO;
		[_window center];
		NppInstallDialogKeyLoop(_window);
		[_window orderFront:nil];
		_visible = YES;
	}
}

// IDCANCEL / WM_CLOSE (:1254-1259): WM_CLOSE_USERDEFINE_DLG + display(false).
- (void)closeUserDlg
{
	[_dispatcher udlDialogClosed];
	[self display:NO];
	// Tier-2 immediate persistence (the reference writes at exit only).
	[_dispatcher udlStructuralChange];
}

- (BOOL)windowShouldClose:(NSWindow *)sender
{
	[self closeUserDlg];
	return NO;
}

// Escape (the reference's IDCANCEL accelerator).
- (void)cancelOperation:(id)sender
{
	[self closeUserDlg];
}

// TCN_SELCHANGE — the reference shows the newly selected child dialog and hides the
// other three (UserDefineDialog.cpp:1038-1052 creates them once and toggles display()).
// The port's four pages are the four IDD_*_STYLE_DLG templates, and the controls that are
// on screen change with the page, so the Tab order changes with it: the loop is
// installed again here for the same reason it is installed when the window opens.
- (void)tabView:(NSTabView *)tabView didSelectTabViewItem:(NSTabViewItem *)tabViewItem
{
	(void)tabView;
	(void)tabViewItem;
	NppInstallDialogKeyLoop(_window);
}

// ---------------------------------------------------------------------------
// QA seam (NPP_QA_PHASE39).
// ---------------------------------------------------------------------------

- (void)qaSelectTab:(NSInteger)tabIndex
{
	if (tabIndex >= 0 && tabIndex < (NSInteger)_tabView.numberOfTabViewItems)
		[_tabView selectTabViewItemAtIndex:tabIndex];
}

- (void)qaOpenStyler:(int)stylerIndex
{
	[self openStyler:stylerIndex];
}

// ---------------------------------------------------------------------------
// NppDockablePanel (the docked half-pane).
// ---------------------------------------------------------------------------

- (NSView *)panelContentView
{
	return _contentView;
}

- (NSString *)panelName
{
	return @"User Defined Language";
}

- (NSInteger)panelDlgID
{
	return IDM_LANG_USER_DLG;
}

- (NSString *)panelModuleName
{
	return @"notepad++";   // NPP_INTERNAL_FUNCTION_STR
}

- (NSUInteger)panelUMask
{
	// The reference docks to the main splitter's RIGHT half (SplitterMode
	// RIGHT_FIX, Notepad_plus.cpp:5091) -> right container default.
	return DWS_DF_CONT_RIGHT;
}

- (NSRect)panelDefaultFloatRect
{
	return NSMakeRect(0, 0, kDlgW, kDlgH);
}

- (BOOL)panelShouldClose
{
	// The container close button behaves like the float window's close box.
	[self closeUserDlg];
	return YES;
}

@end
