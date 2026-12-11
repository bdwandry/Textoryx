// NppStringInputPanel.mm — see NppStringInputPanel.h.
//
// Layout mirrors the reference StringDlg template (IDD_STRING_DLG): a static
// label above a full-width edit, OK/Cancel bottom-right, centered over the
// app window (StringDlg's goToCenter). An NSAlert was the first attempt but
// its width tracks the (short) message text and clips the accessory field,
// so the panel is laid out directly — same Tier-1 dialog mapping, fixed
// width like the Win32 dialog.
#include "NppStringInputPanel.h"

#import "NppChromeAccessibility.h"

#include <cwchar>
#include <string>

#include "NppCommon.h" // wstring2string (UTF-32 wchar_t -> UTF-8)

@implementation NppStringInputPanel
{
	std::wstring _title;
	std::wstring _label;
	std::wstring _initial;
	std::wstring _restrictedChars;
	NSInteger _maxLength;
	NSTextField *_field;
	NSWindow *_panel;
}

- (instancetype)initWithTitle:(const wchar_t *)title
                        label:(const wchar_t *)label
                      initial:(const wchar_t *)initial
                    maxLength:(NSInteger)maxLength
              restrictedChars:(const wchar_t *)restrictedChars
{
	self = [super init];
	if (self)
	{
		_title = title != nullptr ? title : L"";
		_label = label != nullptr ? label : L"";
		_initial = initial != nullptr ? initial : L"";
		_maxLength = maxLength;
		_restrictedChars = restrictedChars != nullptr ? restrictedChars : L"";
	}
	return self;
}

// The reference's wchar_t* → NSString hop (it goes through the rc dialog
// templates; the port keeps the same conversions at the same seam). UTF-32
// wchar_t must go through UTF-8 — reading it as unichar* truncates (the
// same NppNSStringFromW rule as the dispatcher).
+ (NSString *)nsFromW:(const wchar_t *)w
{
	return [NSString stringWithUTF8String:wstring2string(std::wstring(w)).c_str()];
}

- (void)_accept:(id)sender
{
	[NSApp stopModalWithCode:NSModalResponseOK];	// IDOK
}

- (void)_reject:(id)sender
{
	[NSApp stopModalWithCode:NSModalResponseCancel];	// IDCANCEL
}

// WS_SYSMENU close box on the DS_MODALFRAME template: the X is another
// IDCANCEL. Returning NO keeps the modal loop (which owns the window) alive
// until stopModalWithCode unwinds it.
- (BOOL)windowShouldClose:(NSWindow *)sender
{
	[NSApp stopModalWithCode:NSModalResponseCancel];
	return NO;
}

// The panel, or nil until -runModal (or -buildWindow) has built it. Phase 79's dump
// asks for the build first and then reads the panel's tab order without opening it
// (see NppChromeAccessibility.h's note on NppInstallDialogKeyLoop).
- (NSWindow *)window
{
	return _panel;
}

// The panel and its controls — StringDlg::create. The reference builds the dialog on
// every doDialog (myCreateDialogParam inside Shortcut::doDialog's shape), so this is
// called from -runModal rather than from -init like the dialogs that are created once.
// It is a method for the same reason the other dialogs' build steps are: qa/phase79's
// dump reads a dialog's tab order out of its controls, and the reference's tab order is
// a fact of the template, not of the panel being on screen.
- (void)buildWindow
{
	_panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 360, 108)
	                                    styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
	                                      backing:NSBackingStoreBuffered
	                                        defer:NO];
	_panel.title = [NppStringInputPanel nsFromW:_title.c_str()];
	_panel.releasedWhenClosed = NO;
	_panel.movableByWindowBackground = NO;
	_panel.delegate = self;

	NSTextField *staticLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(16, 74, 328, 17)];
	staticLabel.stringValue = [NppStringInputPanel nsFromW:_label.c_str()];
	staticLabel.drawsBackground = NO;
	staticLabel.editable = NO;
	staticLabel.selectable = NO;
	staticLabel.bezeled = NO;
	[_panel.contentView addSubview:staticLabel];

	_field = [[NSTextField alloc] initWithFrame:NSMakeRect(16, 44, 328, 24)];
	_field.stringValue = [NppStringInputPanel nsFromW:_initial.c_str()];
	_field.delegate = self;
	[_panel.contentView addSubview:_field];

	// StringDlg's OK/Cancel (DEFPUSHBUTTON IDOK + IDCANCEL); macOS lays the
	// pair out right-aligned with Cancel left of the default OK.
	NSButton *cancel = [[NSButton alloc] initWithFrame:NSMakeRect(176, 10, 82, 28)];
	cancel.title = @"Cancel";	// common-cancel (localization: Phase 61)
	cancel.bezelStyle = NSBezelStyleRounded;
	cancel.target = self;
	cancel.action = @selector(_reject:);
	cancel.keyEquivalent = @"\e";	// Esc = Cancel (the dialog's IDCANCEL)
	[_panel.contentView addSubview:cancel];

	NSButton *ok = [[NSButton alloc] initWithFrame:NSMakeRect(266, 10, 78, 28)];
	ok.title = @"OK";			// common-ok
	ok.bezelStyle = NSBezelStyleRounded;
	ok.target = self;
	ok.action = @selector(_accept:);
	ok.keyEquivalent = @"\r";	// Enter = OK (the dialog's DEFPUSHBUTTON)
	[_panel.contentView addSubview:ok];
}

- (nullable NSString *)runModal
{
	[self buildWindow];

	// IDD_STRING_DLG is 270x85 dialog units (≈ 380x110 pt on Windows); the
	// port uses the same proportions in points. AppKit's content view
	// measures y from the bottom, so the button row is the low band.

	// goToCenter(SWP_SHOWWINDOW | SWP_NOSIZE) — center over the app window.
	NSWindow *parent = NSApp.keyWindow ?: NSApp.mainWindow;
	if (parent != nil)
	{
		const NSRect p = [parent frame];
		const NSRect s = [_panel frame];
		[_panel setFrameOrigin:NSMakePoint(NSMidX(p) - NSMidX(s),
		                                   NSMidY(p) - NSMidY(s))];
	}
	else
	{
		[_panel center];
	}

	// Phase 79 — the dialog's Tab order (Win32's IsDialogMessage over the .rc tab
	// stops). Installed before the explicit focus below so that focus stays the
	// reference's choice: the loop only fills in initialFirstResponder when nothing
	// else has claimed it.
	NppInstallDialogKeyLoop(_panel);
	[_panel makeFirstResponder:_field];
	[_field selectText:nil];	// the reference edit preselects the name

	const NSInteger result = [NSApp runModalForWindow:_panel];
	[_panel orderOut:nil];

	return result == NSModalResponseOK ? _field.stringValue : nil;
}

// StringDlg::CustomEditProc::isAllowed + HandlePaste (UserDefineDialog.cpp:
// 1718-1795) — restricted characters (filenameReservedChars, which include
// '\t') never make it into the field; the same rule is applied to the whole
// string after any edit or paste. EM_SETLIMITTEXT → _maxLength trim.
- (void)controlTextDidChange:(NSNotification *)note
{
	NSString *current = _field.stringValue;
	NSMutableString *cleaned = [NSMutableString stringWithCapacity:current.length];
	NSCharacterSet *restricted = [NSCharacterSet characterSetWithCharactersInString:
		[NppStringInputPanel nsFromW:_restrictedChars.c_str()]];
	for (NSUInteger i = 0; i < current.length; ++i)
	{
		const unichar c = [current characterAtIndex:i];
		if ([restricted characterIsMember:c])
			continue;
		if (_maxLength > 0 && cleaned.length >= _maxLength)
			break;
		[cleaned appendFormat:@"%C", c];
	}
	if (![cleaned isEqualToString:current])
		_field.stringValue = cleaned;	// re-entrant call is a no-op (already clean)
}

@end
