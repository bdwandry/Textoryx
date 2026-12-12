// NppHashDialogs.mm — see NppHashDialogs.h.
// Line references in comments point at the Windows MISC/md5/md5Dlgs.cpp +
// md5Dlgs.rc originals; layout numbers are the rc template's dialog units ×
// 1.5.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppHashDialogs.h"
#import "NppChromeAccessibility.h"
#import "NppOwnedDialog.h"	// NppOwnDialogToMainWindow — the owned-dialog z-order

#import "NppEditorView.h"	// nppStr2Clipboard

#include <CommonCrypto/CommonDigest.h>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

#include "NppCommon.h"		// string2wstring / wstring2string

namespace
{
	// rc template: DIALOGEX 0, 0, 353, 196 for both dialogs (:22/:35).
	constexpr CGFloat kDLU = 1.5;
	constexpr CGFloat kDlgW = 353 * kDLU;
	constexpr CGFloat kDlgH = 196 * kDLU;

	// createFont(L"Courier New", getDlgFontSize() + 1) (:353/715) — the
	// factory dialog font size is 8, +1 = 9 pt (Tier-2: the native fixed
	// pitch face stands in for Courier New).
	NSFont *HashFont(void)
	{
		return [NSFont userFixedPitchFontOfSize:9]
			?: [NSFont monospacedSystemFontOfSize:9 weight:NSFontWeightRegular];
	}

	// PathFindFileName (shlwapi, :146/194) — the last path component.
	NSString *PathFindFileName(NSString *path)
	{
		return path.lastPathComponent;
	}

	// Multiline edit (ES_MULTILINE | ES_AUTOVSCROLL | WS_VSCROLL [|
	// WS_HSCROLL] [| ES_READONLY]) -> NSScrollView + NSTextView. The flipped
	// clip view keeps the rc template's top-down coordinates usable.
	NSScrollView *MakeTextEdit(NSRect frame, BOOL readOnly, BOOL horizontal)
	{
		NSTextView *tv = [[NSTextView alloc] initWithFrame:frame];
		[tv setMinSize:NSMakeSize(0, NSHeight(frame))];
		[tv setMaxSize:NSMakeSize(FLT_MAX, FLT_MAX)];
		[tv setVerticallyResizable:YES];
		[tv setHorizontallyResizable:NO];
		[tv setTextContainerInset:NSMakeSize(2, 2)];
		[[tv textContainer] setContainerSize:NSMakeSize(FLT_MAX, FLT_MAX)];
		[[tv textContainer] setWidthTracksTextView:YES];
		[tv setEditable:!readOnly];
		[tv setSelectable:YES];
		[tv setRichText:NO];
		[tv setFont:HashFont()];

		NSScrollView *sv = [[NSScrollView alloc] initWithFrame:frame];
		[sv setDocumentView:tv];
		[sv setBorderType:NSBezelBorder];
		[sv setHasVerticalScroller:YES];
		[sv setHasHorizontalScroller:horizontal];
		[sv setAutohidesScrollers:NO];
		[sv setHorizontalScrollElasticity:NSScrollElasticityNone];
		[sv setVerticalScrollElasticity:NSScrollElasticityNone];
		return sv;
	}

	NSTextView *TextViewOf(NSScrollView *sv)
	{
		return (NSTextView *)[sv documentView];
	}
}

NSString *NppHashHex(NppHashType type, const void *data, size_t len)
{
	unsigned char hash[CC_SHA512_DIGEST_LENGTH] = {};
	size_t hashLen = 0;

	// CC_MD5 is deprecated in the macOS SDK for *security* use; the port must
	// keep producing the identical digest Windows' bundled classes do, so the
	// calls stay (checksum context only — same decision as
	// toolsHashSelectionIntoClipboard:, Phase 23).
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
	switch (type)
	{
		case NppHashMD5:
			CC_MD5(data, (CC_LONG)len, hash);
			hashLen = CC_MD5_DIGEST_LENGTH;
			break;
		case NppHashSHA1:
			CC_SHA1(data, (CC_LONG)len, hash);
			hashLen = CC_SHA1_DIGEST_LENGTH;
			break;
		case NppHashSHA256:
			CC_SHA256(data, (CC_LONG)len, hash);
			hashLen = CC_SHA256_DIGEST_LENGTH;
			break;
		case NppHashSHA512:
			CC_SHA512(data, (CC_LONG)len, hash);
			hashLen = CC_SHA512_DIGEST_LENGTH;
			break;
		default:
			return @"";
	}
#pragma clang diagnostic pop

	// wsprintf(hashStr + i * 2, L"%02x", hash[i]) — the reference loops
	// "for (int i = 0; i < _ht; i++)", i.e. exactly the digest's bytes.
	static const char kHex[] = "0123456789abcdef";
	std::string s;
	s.reserve(hashLen * 2);
	for (size_t i = 0; i < hashLen; ++i)
	{
		s.push_back(kHex[hash[i] >> 4]);
		s.push_back(kHex[hash[i] & 0x0f]);
	}
	return [NSString stringWithUTF8String:s.c_str()];
}

// ---------------------------------------------------------------------------
// HashFromTextDlg
// ---------------------------------------------------------------------------

@implementation NppHashFromTextDialog
{
	NSWindow *_window;
	NppHashType _ht;
	BOOL _titleSet;
	NSButton *_eachLineCheck;
	NSScrollView *_textScroll;
	NSScrollView *_resultScroll;
	NSButton *_copyButton;
}

@synthesize clipboardButton = _copyButton;

- (instancetype)init
{
	self = [super init];
	if (!self)
		return nil;
	_ht = NppHashMD5;
	_titleSet = NO;
	[self buildControls];
	return self;
}

- (void)dealloc
{
	[[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)buildControls
{
	// WS_POPUP | WS_CAPTION | WS_SYSMENU (rc:37) — titled, closable, not
	// resizable; IDCANCEL closes (md5Dlgs.cpp:595-597 display(false)).
	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW, kDlgH)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setTitle:@"Generate MD5 digest"];	// CAPTION (rc:39), re-set per type on create
	[_window setReleasedWhenClosed:NO];
	[_window setDelegate:self];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];

	NSView *content = [_window contentView];

	// "Treat each line as a separate string" (rc:42, 7,6,179,10).
	_eachLineCheck = [[NSButton alloc] initWithFrame:NSMakeRect(7 * kDLU, 6 * kDLU, 179 * kDLU, 10 * kDLU)];
	[_eachLineCheck setButtonType:NSButtonTypeSwitch];
	[_eachLineCheck setTitle:@"Treat each line as a separate string"];
	[_eachLineCheck setTarget:self];
	[_eachLineCheck setAction:@selector(eachLineCheckChanged:)];
	[content addSubview:_eachLineCheck];

	// IDC_HASH_TEXT_EDIT (rc:43, 7,21,340,64) — ES_WANTRETURN: newlines are
	// data, never activate (the native text view's Enter is always data).
	_textScroll = MakeTextEdit(NSMakeRect(7 * kDLU, 21 * kDLU, 340 * kDLU, 64 * kDLU), NO, YES);
	[content addSubview:_textScroll];

	// IDC_HASH_RESULT_FOMTEXT_EDIT (rc:44, 7,91,340,64) — ES_READONLY.
	_resultScroll = MakeTextEdit(NSMakeRect(7 * kDLU, 91 * kDLU, 340 * kDLU, 64 * kDLU), YES, YES);
	[content addSubview:_resultScroll];

	// "Copy to Clipboard" (rc:45, 257,158,90,14).
	_copyButton = [[NSButton alloc] initWithFrame:NSMakeRect(257 * kDLU, 158 * kDLU, 90 * kDLU, 14 * kDLU)];
	[_copyButton setTitle:@"Copy to Clipboard"];
	[_copyButton setTarget:self];
	[_copyButton setAction:@selector(copyToClipboard:)];
	[content addSubview:_copyButton];

	// "&Close" = IDCANCEL (rc:46, 146,176,60,14).
	NSButton *close = [[NSButton alloc] initWithFrame:NSMakeRect(146 * kDLU, 176 * kDLU, 60 * kDLU, 14 * kDLU)];
	[close setTitle:@"Close"];
	[close setKeyEquivalent:@"\033"];	// Esc = IDCANCEL
	[close setTarget:self];
	[close setAction:@selector(closeDialog:)];
	[content addSubview:close];

	// EN_CHANGE on the text field (:581-591) — rehash on every edit, the
	// per-line mode decided by the checkbox state.
	[[NSNotificationCenter defaultCenter]
		addObserver:self
		   selector:@selector(textChanged:)
			   name:NSTextDidChangeNotification
			 object:TextViewOf(_textScroll)];
}

// The EN_CHANGE handler (:581-591).
- (void)textChanged:(NSNotification *)note
{
	(void)note;
	if ([self isCheckedOrNot])
		[self generateHashPerLine];
	else
		[self generateHash];
}

// doDialog (md5Dlgs.cpp:650-695) — the title is set only on creation (the
// !isCreated() branch); goToCenter(SWP_SHOWWINDOW|SWP_NOSIZE).
- (void)doDialogWithHashType:(NppHashType)type
{
	_ht = type;
	if (!_titleSet)
	{
		NSString *title;
		switch (_ht)
		{
			case NppHashMD5:    title = @"Generate MD5 digest";    break;
			case NppHashSHA1:   title = @"Generate SHA-1 digest";   break;
			case NppHashSHA256: title = @"Generate SHA-256 digest"; break;
			default:            title = @"Generate SHA-512 digest"; break;
		}
		[_window setTitle:title];
		_titleSet = YES;
	}
	[_window center];
	NppInstallDialogKeyLoop(_window);
	[_window makeKeyAndOrderFront:nil];
	NppOwnDialogToMainWindow(_window);   // owned: above the frame, always (StaticDialog.cpp:500)
}

- (void)hideWindow
{
	[_window orderOut:nil];
}

- (BOOL)isWindowVisible
{
	return [_window isVisible];
}

- (NSString *)windowTitle
{
	return [_window title];
}

- (void)closeDialog:(id)sender
{
	(void)sender;
	[self hideWindow];	// IDCANCEL — display(false)
}

- (BOOL)isCheckedOrNot
{
	return [_eachLineCheck state] == NSControlStateValueOn;
}

// IDC_HASH_EACHLINE_CHECK (md5Dlgs.cpp:604-615).
- (void)eachLineCheckChanged:(id)sender
{
	(void)sender;
	if ([self isCheckedOrNot])
		[self generateHashPerLine];
	else
		[self generateHash];
}

// generateHash (md5Dlgs.cpp:359-420) — the field text as UTF-8
// (wchar2char(text, SC_CP_UTF8), :372 — "it's important ... So we get the
// result of UTF8 text"), one digest; the empty field clears the result
// (:416-419).
- (void)generateHash
{
	NSString *text = [TextViewOf(_textScroll) string];
	if ([text length] == 0)
	{
		[TextViewOf(_resultScroll) setString:@""];
		return;
	}
	const char *utf8 = [text UTF8String];	// strlen(newText) semantics
	[TextViewOf(_resultScroll) setString:NppHashHex(_ht, utf8, strlen(utf8))];
}

// generateHashPerLine (md5Dlgs.cpp:422-512) — std::getline('\n') rows with
// the trailing '\r' peeled (the ":444-451" Windows-EOL hack); empty rows
// emit an empty result line (not the digest of "", :438-441); every emitted
// line ends "\r\n" (:462).
- (void)generateHashPerLine
{
	NSString *text = [TextViewOf(_textScroll) string];
	if ([text length] == 0)
	{
		[TextViewOf(_resultScroll) setString:@""];
		return;
	}

	NSMutableArray<NSString *> *lines = [[text componentsSeparatedByString:@"\n"] mutableCopy];
	// getline() produces no row after the final '\n' — drop the trailing
	// empty component the split leaves behind.
	if (lines.count > 0 && [[lines lastObject] length] == 0)
		[lines removeLastObject];

	std::string result;
	for (NSString *line in lines)
	{
		std::wstring aLine = string2wstring(std::string([line UTF8String] ?: ""));
		if (aLine.empty())	// in case of UNIX EOL
		{
			result += "\r\n";
			continue;
		}
		if (aLine.back() == L'\r')	// getline() detects '\n' only — peel the '\r'
			aLine.pop_back();
		if (aLine.empty())	// Windows EOL, both \n & \r are removed
		{
			result += "\r\n";
			continue;
		}
		const std::string newText = wstring2string(aLine);
		result += [NppHashHex(_ht, newText.data(), newText.length()) UTF8String];
		result += "\r\n";
	}
	[TextViewOf(_resultScroll) setString:[NSString stringWithUTF8String:result.c_str()]];
}

// IDC_HASH_FROMTEXT_TOCLIPBOARD_BUTTON (md5Dlgs.cpp:617-628) — the result
// text to the clipboard, only when non-empty.
- (void)copyToClipboard:(id)sender
{
	(void)sender;
	NSString *rStr = [TextViewOf(_resultScroll) string];
	if ([rStr length] != 0)
		nppStr2Clipboard(string2wstring(std::string([rStr UTF8String] ?: "")));
}

- (NSTextView *)textEdit   { return TextViewOf(_textScroll); }
- (NSTextView *)resultEdit { return TextViewOf(_resultScroll); }

// IDOK swallows Enter (md5Dlgs.cpp:599-602 return TRUE) — the native
// equivalent is no default button; the close box maps to IDCANCEL (the
// window delegate below).
- (BOOL)windowShouldClose:(NSWindow *)sender
{
	(void)sender;
	[self hideWindow];
	return NO;	// orderOut only, like display(false)
}

@end

// ---------------------------------------------------------------------------
// HashFromFilesDlg
// ---------------------------------------------------------------------------

@implementation NppHashFromFilesDialog
{
	NSWindow *_window;
	NppHashType _ht;
	BOOL _titleSet;
	NSButton *_fileBrowserButton;
	NSScrollView *_pathScroll;
	NSScrollView *_resultScroll;
	NSButton *_copyButton;
}

@synthesize clipboardButton = _copyButton;

- (instancetype)init
{
	self = [super init];
	if (!self)
		return nil;
	_ht = NppHashMD5;
	_titleSet = NO;
	[self buildControls];
	return self;
}

- (void)buildControls
{
	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW, kDlgH)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setTitle:@"Generate MD5 digest from files"];	// CAPTION (rc:25)
	[_window setReleasedWhenClosed:NO];
	[_window setDelegate:self];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];

	NSView *content = [_window contentView];

	// "Choose files to generate ..." (rc:28, 7,4,131,14) — text re-set per
	// type on creation.
	_fileBrowserButton = [[NSButton alloc] initWithFrame:NSMakeRect(7 * kDLU, 4 * kDLU, 131 * kDLU, 14 * kDLU)];
	[_fileBrowserButton setTitle:@"Choose files to generate MD5..."];
	[_fileBrowserButton setTarget:self];
	[_fileBrowserButton setAction:@selector(browseFiles:)];
	[content addSubview:_fileBrowserButton];

	// IDC_HASH_PATH_EDIT + IDC_HASH_RESULT_EDIT (rc:29-30, both ES_READONLY).
	_pathScroll = MakeTextEdit(NSMakeRect(7 * kDLU, 21 * kDLU, 340 * kDLU, 64 * kDLU), YES, YES);
	[content addSubview:_pathScroll];
	_resultScroll = MakeTextEdit(NSMakeRect(7 * kDLU, 91 * kDLU, 340 * kDLU, 64 * kDLU), YES, YES);
	[content addSubview:_resultScroll];

	// "Copy to Clipboard" (rc:31, 257,158,90,14).
	_copyButton = [[NSButton alloc] initWithFrame:NSMakeRect(257 * kDLU, 158 * kDLU, 90 * kDLU, 14 * kDLU)];
	[_copyButton setTitle:@"Copy to Clipboard"];
	[_copyButton setTarget:self];
	[_copyButton setAction:@selector(copyToClipboard:)];
	[content addSubview:_copyButton];

	// "&Close" = IDCANCEL (rc:32, 146,176,60,14).
	NSButton *close = [[NSButton alloc] initWithFrame:NSMakeRect(146 * kDLU, 176 * kDLU, 60 * kDLU, 14 * kDLU)];
	[close setTitle:@"Close"];
	[close setKeyEquivalent:@"\033"];
	[close setTarget:self];
	[close setAction:@selector(closeDialog:)];
	[content addSubview:close];
}

// doDialog (md5Dlgs.cpp:282-333) — title + button text only on creation.
// The hash_sha512 title "Generate SHA-1 digest from files" (:316-321) is the
// reference's own copy-paste bug — kept verbatim.
- (void)doDialogWithHashType:(NppHashType)type
{
	_ht = type;
	if (!_titleSet)
	{
		NSString *title;
		NSString *buttonText;
		switch (_ht)
		{
			case NppHashMD5:
				title = @"Generate MD5 digest from files";
				buttonText = @"Choose files to generate MD5...";
				break;
			case NppHashSHA1:
				title = @"Generate SHA-1 digest from files";
				buttonText = @"Choose files to generate SHA-1...";
				break;
			case NppHashSHA256:
				title = @"Generate SHA-256 digest from files";
				buttonText = @"Choose files to generate SHA-256...";
				break;
			default:
				// hash_sha512 — title keeps the reference's "SHA-1" typo.
				title = @"Generate SHA-1 digest from files";
				buttonText = @"Choose files to generate SHA-512...";
				break;
		}
		[_window setTitle:title];
		[_fileBrowserButton setTitle:buttonText];
		_titleSet = YES;
	}
	[_window center];
	NppInstallDialogKeyLoop(_window);
	[_window makeKeyAndOrderFront:nil];
	NppOwnDialogToMainWindow(_window);   // owned: above the frame, always (StaticDialog.cpp:500)
}

- (void)hideWindow
{
	[_window orderOut:nil];
}

- (BOOL)isWindowVisible
{
	return [_window isVisible];
}

- (NSString *)windowTitle
{
	return [_window title];
}

- (void)closeDialog:(id)sender
{
	(void)sender;
	[self hideWindow];
}

- (BOOL)windowShouldClose:(NSWindow *)sender
{
	(void)sender;
	[self hideWindow];
	return NO;
}

// IDC_HASH_FILEBROWSER_BUTTON (md5Dlgs.cpp:122-209) — CustomFileDialog
// doOpenMultiFilesDlg with the "All types" filter -> NSOpenPanel
// (allowsMultipleSelection, native).
- (void)browseFiles:(id)sender
{
	(void)sender;
	NSOpenPanel *panel = [NSOpenPanel openPanel];
	[panel setCanChooseFiles:YES];
	[panel setCanChooseDirectories:NO];
	[panel setAllowsMultipleSelection:YES];
	[panel setAllowsOtherFileTypes:YES];
	if ([panel runModal] != NSModalResponseOK)
		return;

	NSMutableArray<NSString *> *paths = [NSMutableArray array];
	for (NSURL *url in [panel URLs])
		[paths addObject:[url path]];
	[self hashFiles:paths];
}

// The reference's per-file hashing loop (:129-206), verbatim:
//   * MD5  — md5.digestFile (md5.h:344-367): fopen "rb" failure returns
//     NULL and the file is skipped entirely (no path, no result line);
//   * SHA  — getFileContent (Common.cpp:80+) failure sets bLoadingFailed and
//     the handler returns FALSE: the whole click aborts, the edits keep
//     their previous content (the accumulated lines are discarded);
//   * both: path line "path\r\n", result line "<hex>  <fileName>\r\n", and
//     the edits are updated only when both strings are non-empty.
- (void)hashFiles:(NSArray<NSString *> *)paths
{
	NSMutableString *files2check = [NSMutableString string];
	NSMutableString *hashResultStr = [NSMutableString string];

	for (NSString *it in paths)
	{
		const char *path = [it fileSystemRepresentation];

		if (_ht == NppHashMD5)
		{
			// digestFile: fopen "rb" on the raw bytes, NULL on open failure.
			FILE *fp = fopen(path, "rb");
			if (!fp)
				continue;	// md5Result == NULL — skip
			std::string content;
			char data[4096];
			size_t lenFile;
			while ((lenFile = fread(data, 1, sizeof(data), fp)) > 0)
				content.append(data, lenFile);
			fclose(fp);

			[files2check appendString:it];
			[files2check appendString:@"\r\n"];
			[hashResultStr appendString:NppHashHex(NppHashMD5, content.data(), content.length())];
			[hashResultStr appendString:@"  "];
			[hashResultStr appendString:PathFindFileName(it)];
			[hashResultStr appendString:@"\r\n"];
		}
		else
		{
			// getFileContent — read the whole file; failure aborts the
			// handler (return FALSE, no edit update).
			FILE *fp = fopen(path, "rb");
			if (!fp)
				return;
			std::string content;
			char data[4096];
			size_t lenFile;
			while ((lenFile = fread(data, 1, sizeof(data), fp)) > 0)
				content.append(data, lenFile);
			fclose(fp);

			[hashResultStr appendString:NppHashHex(_ht, content.data(), content.length())];
			[hashResultStr appendString:@"  "];
			[hashResultStr appendString:PathFindFileName(it)];
			[hashResultStr appendString:@"\r\n"];

			[files2check appendString:it];
			[files2check appendString:@"\r\n"];
		}
	}

	if ([files2check length] != 0 && [hashResultStr length] != 0)
	{
		[TextViewOf(_pathScroll) setString:files2check];
		[TextViewOf(_resultScroll) setString:hashResultStr];
	}
}

// IDC_HASH_TOCLIPBOARD_BUTTON (md5Dlgs.cpp:211-222).
- (void)copyToClipboard:(id)sender
{
	(void)sender;
	NSString *rStr = [TextViewOf(_resultScroll) string];
	if ([rStr length] != 0)
		nppStr2Clipboard(string2wstring(std::string([rStr UTF8String] ?: "")));
}

- (NSTextView *)pathEdit   { return TextViewOf(_pathScroll); }
- (NSTextView *)resultEdit { return TextViewOf(_resultScroll); }

@end
