// UpdateDialogs.mm — the helper's three dialogs (Phase 103). See UpdateDialogs.h
// for the wingup resource mapping and the geometry source (gup.rc:29-37
// IDD_YESNONEVERDLG, :85-92 IDD_UPDATE_DLG, :52-57 IDD_PROGRESS_DLG).
//
// The font is the port's dialog font — systemFontOfSize:11, the factor every
// ported dialog uses in place of MS Shell Dlg 8 (NppFindDialog.mm:364,
// NppPreferenceDialog.mm:49); the reference's own font cannot be installed on
// this platform, and the port has never faked it elsewhere either.
//
// The window chrome follows each rc exactly: IDD_YESNONEVERDLG carries
// WS_SYSMENU (gup.rc:30 — its X exists, and the reference's X answers IDCANCEL,
// i.e. Never; this port's X answers No instead, a documented deviation — a
// dismissal that silently disables updates is a trap rather than a behaviour),
// while IDD_UPDATE_DLG and IDD_PROGRESS_DLG carry no WS_SYSMENU (gup.rc:86,
// :53 — no X at all; their only exits are Close and Cancel).
//
// The ObjC classes sit at global scope — Objective-C declarations may not
// appear inside a namespace — and the C++ helpers below them keep the
// anonymous namespace.
//
// Copyright (C)2026 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#include "UpdateDialogs.h"

#include <Cocoa/Cocoa.h>

#include "NppCommon.h"        // wstring2string (NppReleasesUrl is wchar_t)
#include "NppProductName.h"   // NppReleasesUrl — the releases page the links open

// ---------------------------------------------------------------------------
// The ObjC side (global scope).
// ---------------------------------------------------------------------------

// Ends the running modal session — the Close button's and the question
// window's X road (the reference's DEFPUSHBUTTON / IDCANCEL simply end
// DialogBox). As the question window's delegate it also answers the X:
// windowShouldClose ends the session, leaving the answer at its pre-set No
// (the documented deviation — the reference's X would answer IDCANCEL, Never).
@interface NppDialogCloser : NSObject <NSWindowDelegate>
@end
@implementation NppDialogCloser
- (void)closeDialog:(id)sender
{
	(void)sender;
	[NSApp stopModalWithCode:0];
}
- (BOOL)windowShouldClose:(NSWindow *)sender
{
	(void)sender;
	[NSApp stopModalWithCode:0];
	return YES;
}
@end

// The SysLink's click road (winmain.cpp:974-994's NM_CLICK): a text view that
// opens the link attribute under the click, and falls through to the default
// everywhere else.
@interface NppUpdateLinkTextView : NSTextView
@end
@implementation NppUpdateLinkTextView
- (void)mouseDown:(NSEvent *)event
{
	const NSUInteger idx = [self characterIndexForPoint:
		[self convertPoint:[event locationInWindow] fromView:nil]];
	if (idx != NSNotFound && idx < [self.string length])
	{
		NSDictionary *attrs = [self.attributedString attributesAtIndex:idx effectiveRange:NULL];
		NSString *link = attrs[NSLinkAttributeName];
		if ([link isKindOfClass:[NSString class]] && link.length > 0)
		{
			[[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:link]];
			return;
		}
	}
	[super mouseDown:event];
}
@end

// The question dialog's controller: builds the window, runs it modal, hands
// back the answer. The answer carrier is a file-static (the dialog is modal
// and the helper shows one question at a time, the way DialogBoxParam does —
// winmain.cpp:1938).
static nppupdaterhelper::UpdateAnswer g_updateAnswer = nppupdaterhelper::UpdateAnswerNo;

@interface NppUpdateQuestionController : NSObject
- (instancetype)initWithTexts:(const nppupdaterhelper::UpdateDialogTexts &)texts;
- (nppupdaterhelper::UpdateAnswer)run;
- (void)answer:(id)sender;
@end
@implementation NppUpdateQuestionController
{
	NSWindow *_window;
}

- (instancetype)initWithTexts:(const nppupdaterhelper::UpdateDialogTexts &)texts
{
	if ((self = [super init]) != nil)
	{
		// The port's single DLU factor — NppFindDialog.mm:29's 1.5 pt/DLU.
		constexpr CGFloat kDLU = 1.5;
		const CGFloat winW = 304 * kDLU;   // 456 pt — gup.rc:29
		const CGFloat winH = 94 * kDLU;    // 141 pt

		NSWindow *win = [[NSWindow alloc]
			initWithContentRect:NSMakeRect(0, 0, winW, winH)
			         styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
			           backing:NSBackingStoreBuffered
			                 defer:NO];
		[win setTitle:[NSString stringWithUTF8String:texts.title.c_str()]];
		[win center];   // goToScreenCenter (wingup winmain.cpp:854)
		_window = win;

		// The question + the two version lines: one label, the reference's
		// single LTEXT (gup.rc:32 — 15,15 273x50 DLU) carrying the text
		// winmain.cpp:1927-1930 assembles.
		NSTextField *message = [[NSTextField alloc]
			initWithFrame:NSMakeRect(15 * kDLU, winH - 15 * kDLU - 50 * kDLU,
			                         273 * kDLU, 50 * kDLU)];
		[message setStringValue:[NSString stringWithUTF8String:texts.message.c_str()]];
		[message setEditable:NO];
		[message setSelectable:NO];
		[message setBordered:NO];
		[message setDrawsBackground:NO];
		[message setFont:[NSFont systemFontOfSize:11]];
		[message setLineBreakMode:NSLineBreakByWordWrapping];

		// The four buttons in the rc's order and coordinates (gup.rc:33-36:
		// Yes@24, Yes (Silent)@89, No@154, Never@219 — all y=70 60x14). The
		// tags carry the Win32 ids' meaning: 1 IDYES, 2 IDOK, 3 IDNO, 4 IDCANCEL.
		const CGFloat btnY = winH - 70 * kDLU - 14 * kDLU;
		const CGFloat btnW = 60 * kDLU;
		const CGFloat btnH = 14 * kDLU;

		NSView *content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, winW, winH)];
		[content addSubview:message];

		struct { const char *title; NSInteger tag; } buttons[4] = {
			{ texts.yesButton.c_str(), 1 },
			{ texts.yesSilentButton.c_str(), 2 },
			{ texts.noButton.c_str(), 3 },
			{ texts.neverButton.c_str(), 4 },
		};
		const CGFloat xs[4] = { 24 * kDLU, 89 * kDLU, 154 * kDLU, 219 * kDLU };
		for (int i = 0; i < 4; ++i)
		{
			NSButton *button = [[NSButton alloc]
				initWithFrame:NSMakeRect(xs[i], btnY, btnW, btnH)];
			[button setTitle:[NSString stringWithUTF8String:buttons[i].title]];
			[button setBezelStyle:NSBezelStyleRounded];
			[button setFont:[NSFont systemFontOfSize:11]];
			[button setTarget:self];
			[button setAction:@selector(answer:)];
			[button setTag:buttons[i].tag];
			[content addSubview:button];
		}

		[_window setContentView:content];
		// The X road (see the file header): ends the session, answer stays No.
		[_window setDelegate:[[NppDialogCloser alloc] init]];
	}
	return self;
}

- (void)answer:(id)sender
{
	switch ([sender tag])
	{
		case 1:  g_updateAnswer = nppupdaterhelper::UpdateAnswerYes;        break;  // IDYES
		case 2:  g_updateAnswer = nppupdaterhelper::UpdateAnswerYesSilent;  break;  // IDOK
		case 3:  g_updateAnswer = nppupdaterhelper::UpdateAnswerNo;         break;  // IDNO
		default: g_updateAnswer = nppupdaterhelper::UpdateAnswerNever;      break;  // IDCANCEL
	}
	[NSApp stopModalWithCode:0];
}

- (nppupdaterhelper::UpdateAnswer)run
{
	g_updateAnswer = nppupdaterhelper::UpdateAnswerNo;
	[_window makeKeyAndOrderFront:nil];
	[NSApp activateIgnoringOtherApps:YES];
	[NSApp runModalForWindow:_window];
	const nppupdaterhelper::UpdateAnswer answer = g_updateAnswer;
	[_window orderOut:nil];
	return answer;
}

@end

// The progress dialog's controller: the window + the bar + the Cancel road.
@interface NppProgressDialogController : NSObject
@property (nonatomic, strong) NSWindow *window;
@property (nonatomic, strong) NSProgressIndicator *bar;
@property (nonatomic, copy) void (^cancelBlock)(void);
- (void)cancel:(id)sender;
@end
@implementation NppProgressDialogController
- (void)cancel:(id)sender
{
	(void)sender;
	if (self.cancelBlock)
		self.cancelBlock();
	[NSApp stopModalWithCode:0];
}
@end

// ---------------------------------------------------------------------------
// The C++ side.
// ---------------------------------------------------------------------------

namespace nppupdaterhelper
{

namespace
{

// The helper is a plain executable, so it owns its NSApplication lifecycle:
// created lazily, only by the roads that draw something, and as an accessory —
// the reference's dialogs are WS_EX_TOOLWINDOW (gup.rc:31, no taskbar entry),
// and an accessory app is the macOS shape of "a window with no Dock presence".
// The policy is set once at creation and never changed, so no activation flip
// ever materializes a Dock tile (AGENTS.md hard constraint 8).
NSApplication *ensureApp()
{
	static NSApplication *app = nil;
	if (app == nil)
	{
		app = [NSApplication sharedApplication];
		[app setActivationPolicy:NSApplicationActivationPolicyAccessory];
	}
	return app;
}

} // namespace

void ensureHelperApp()
{
	ensureApp();
}

UpdateAnswer showUpdateAvailableDialog(const UpdateDialogTexts &texts)
{
	ensureApp();
	NppUpdateQuestionController *controller =
		[[NppUpdateQuestionController alloc] initWithTexts:texts];
	return [controller run];
}

// ---------------------------------------------------------------------------
// IDD_UPDATE_DLG — "No update" (the manual road's answer when nothing is out).
// ---------------------------------------------------------------------------

void showNoUpdateDialog(const std::string &title)
{
	ensureApp();

	constexpr CGFloat kDLU = 1.5;
	const CGFloat winW = 200 * kDLU;   // 300 pt — gup.rc:85
	const CGFloat winH = 110 * kDLU;   // 165 pt
	// No WS_SYSMENU (gup.rc:86) — no X; Close is the only exit.
	NSWindow *win = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, winW, winH)
		         styleMask:NSWindowStyleMaskTitled
		           backing:NSBackingStoreBuffered
		                 defer:NO];
	[win setTitle:[NSString stringWithUTF8String:title.c_str()]];
	[win center];

	// The reference's text (gup.rc:90) with its two links: "more info" pointed
	// at the manual's upgrading page and "Go to the download page" at the
	// download page; this product's two point at the repository and at its
	// releases page (NppReleasesUrl).
	NSDictionary<NSAttributedStringKey, id> *fontAttrs =
		@{NSFontAttributeName: [NSFont systemFontOfSize:11]};
	NSMutableAttributedString *text =
		[[NSMutableAttributedString alloc]
			initWithString:@"No update is available\n"
			               @"or the newest version is not triggered yet for updating "
			               @"(more info).\n\n"
			               @"Go to the download page to update Textoryx manually."
			attributes:fontAttrs];

	const std::string releasesUrl = wstring2string(NppReleasesUrl);
	const NSRange moreInfo = [text.string rangeOfString:@"more info"];
	if (moreInfo.location != NSNotFound)
		[text addAttribute:NSLinkAttributeName
		            value:@"https://github.com/bdwandry/Textoryx" range:moreInfo];
	const NSRange downloadPage = [text.string rangeOfString:@"Go to the download page"];
	if (downloadPage.location != NSNotFound)
		[text addAttribute:NSLinkAttributeName
		            value:[NSString stringWithUTF8String:releasesUrl.c_str()]
		            range:downloadPage];

	NppUpdateLinkTextView *view = [[NppUpdateLinkTextView alloc]
		initWithFrame:NSMakeRect(10 * kDLU, winH - 10 * kDLU - 70 * kDLU,
		                         150 * kDLU, 70 * kDLU)];
	// NSTextStorage is an NSMutableAttributedString (its own header says so),
	// so the attributed text goes in through the storage's insert.
	[view.textStorage replaceCharactersInRange:NSMakeRange(0, 0)
	                       withAttributedString:text];
	[view setEditable:NO];
	[view setSelectable:NO];
	[view setDrawsBackground:NO];

	// Close — the reference's DEFPUSHBUTTON (gup.rc:91: 68,90 50x14).
	NppDialogCloser *closer = [[NppDialogCloser alloc] init];
	NSButton *close = [[NSButton alloc]
		initWithFrame:NSMakeRect(68 * kDLU, winH - 90 * kDLU - 14 * kDLU,
		                         50 * kDLU, 14 * kDLU)];
	[close setTitle:@"Close"];
	[close setBezelStyle:NSBezelStyleRounded];
	[close setFont:[NSFont systemFontOfSize:11]];
	[close setTarget:closer];
	[close setAction:@selector(closeDialog:)];

	NSView *content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, winW, winH)];
	[content addSubview:view];
	[content addSubview:close];
	[win setContentView:content];

	[win makeKeyAndOrderFront:nil];
	[NSApp activateIgnoringOtherApps:YES];
	[NSApp runModalForWindow:win];
	[win orderOut:nil];
}

void showDownloadErrorBox(const std::string &title, const std::string &message)
{
	ensureApp();
	NSAlert *alert = [[NSAlert alloc] init];
	[alert setMessageText:[NSString stringWithUTF8String:title.c_str()]];
	[alert setInformativeText:[NSString stringWithUTF8String:message.c_str()]];
	[alert addButtonWithTitle:@"OK"];
	[alert runModal];
}

void showDownloadStoppedBox(const std::string &title, const std::string &message)
{
	ensureApp();
	NSAlert *alert = [[NSAlert alloc] init];
	[alert setMessageText:[NSString stringWithUTF8String:title.c_str()]];
	[alert setInformativeText:[NSString stringWithUTF8String:message.c_str()]];
	[alert addButtonWithTitle:@"OK"];
	[alert runModal];
}

// ---------------------------------------------------------------------------
// IDD_PROGRESS_DLG — the download progress box.
// ---------------------------------------------------------------------------

void ProgressDialog::begin()
{
	ensureApp();
	NppProgressDialogController *controller = [[NppProgressDialogController alloc] init];

	constexpr CGFloat kDLU = 1.5;
	const CGFloat winW = 285 * kDLU;   // 427.5 pt — gup.rc:52
	const CGFloat winH = 39 * kDLU;    // 58.5 pt
	// No WS_SYSMENU (gup.rc:53) — Cancel is the only exit.
	controller.window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, winW, winH)
		         styleMask:NSWindowStyleMaskTitled
		           backing:NSBackingStoreBuffered
		                 defer:NO];
	[controller.window center];   // no CAPTION in the rc

	// The bar: wingup creates it programmatically at 20,20 280x17
	// (winmain.cpp:773-780), range 0-100 — the rc carries only Cancel.
	controller.bar = [[NSProgressIndicator alloc]
		initWithFrame:NSMakeRect(20 * kDLU, winH - 20 * kDLU - 17 * kDLU,
		                         280 * kDLU, 17 * kDLU)];
	[controller.bar setStyle:NSProgressIndicatorStyleBar];
	[controller.bar setMinValue:0];
	[controller.bar setMaxValue:1];
	[controller.bar setIndeterminate:NO];
	[controller.bar setDisplayedWhenStopped:NO];

	// Cancel runs the caller's road (which cancels the download task) and ends
	// the session; the download's own completion then calls stop(), which is a
	// no-op on an ended session.
	ProgressDialog *selfHolder = this;
	controller.cancelBlock = ^{
		selfHolder->_cancelled = true;
		if (selfHolder->onCancel)
			selfHolder->onCancel();
	};

	NSButton *cancel = [[NSButton alloc]
		initWithFrame:NSMakeRect(227 * kDLU, winH - 11 * kDLU - 14 * kDLU,
		                         50 * kDLU, 14 * kDLU)];
	[cancel setTitle:@"Cancel"];
	[cancel setBezelStyle:NSBezelStyleRounded];
	[cancel setFont:[NSFont systemFontOfSize:11]];
	[cancel setTarget:controller];
	[cancel setAction:@selector(cancel:)];

	NSView *content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, winW, winH)];
	[content addSubview:controller.bar];
	[content addSubview:cancel];
	[controller.window setContentView:content];

	_controller = (__bridge void *)controller;
	[controller.window makeKeyAndOrderFront:nil];
	[NSApp activateIgnoringOtherApps:YES];
	[NSApp runModalForWindow:controller.window];
	[controller.window orderOut:nil];
	_controller = nullptr;
}

void ProgressDialog::setProgress(double fraction)
{
	NppProgressDialogController *controller =
		(__bridge NppProgressDialogController *)_controller;
	if (controller == nil)
		return;
	dispatch_async(dispatch_get_main_queue(), ^{
		controller.bar.doubleValue = fraction;
	});
}

void ProgressDialog::stop()
{
	NppProgressDialogController *controller =
		(__bridge NppProgressDialogController *)_controller;
	if (controller == nil)
		return;
	dispatch_async(dispatch_get_main_queue(), ^{
		[NSApp stopModalWithCode:0];
	});
}

void ProgressDialog::end()
{
	// Main thread, after begin() has returned: the handle goes empty so a
	// delegate callback still in flight (the session was just invalidated, but
	// a didWriteData may already be queued) reads nil instead of touching a
	// stack object that is about to die. The blocks already dispatched hold
	// their own strong reference to the controller, so nothing they touch
	// dangles either.
	_controller = nullptr;
}

} // namespace nppupdaterhelper
