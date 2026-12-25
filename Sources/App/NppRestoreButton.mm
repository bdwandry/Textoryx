// NppRestoreButton.mm — Phase 104. See the header for what this is the port
// of and the two transcriptions it carries.

#import "NppRestoreButton.h"
#import "NppSpecialView.h"   // buttonStatus_* (lesDlgs.h:28-31)
#import "menuCmdID.h"        // IDM_VIEW_* (vendored byte-identical)

// The owned window: borderless (the reference's WS_POPUP), key-capable for
// the reason NppDockFloatWindow overrides the same two answers
// (NppDockingContainerView.mm:140-141).
@implementation NppRestoreButtonWindow
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return YES; }
@end

@implementation NppRestoreButton

- (instancetype)init
{
	if ((self = [super init]))
	{
		_buttonStatus = buttonStatus_nada;	// lesDlgs.h:58
	}
	return self;
}

- (int)getButtonStatus
{
	return _buttonStatus;	// lesDlgs.h:40-42
}

- (void)setButtonStatus:(int)buttonStatus
{
	_buttonStatus = buttonStatus;	// lesDlgs.h:43-45
}

- (void)doDialog
{
	// lesDlgs.cpp:95-97 — create once, then show.
	if (_window == nil)
	{
		// IDD_BUTTON_DLG's 12×10 dialog units ≈ 18×13 pt at the two
		// programs' own scales (the header's second transcription).
		_window = [[NppRestoreButtonWindow alloc]
			initWithContentRect:NSMakeRect(0, 0, 18, 13)
			          styleMask:NSWindowStyleMaskBorderless
			             backing:NSBackingStoreBuffered
			               defer:NO];
		_window.releasedWhenClosed = NO;
		_window.hasShadow = NO;	// WS_POPUP without WS_THICKFRAME

		// The resource's one control: PUSHBUTTON "+", IDC_RESTORE_BUTTON
		// (Notepad_plus.rc:1497), filling the dialog (0,0,12,10).
		NSButton *button = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 18, 13)];
		[button setTitle:@"+"];
		[button setBezelStyle:NSBezelStyleSmallSquare];
		[button setFont:[NSFont systemFontOfSize:9]];
		[button setTarget:self];
		[button setAction:@selector(_pressed:)];
		[_window setContentView:button];
	}
	[self display:YES];
}

// lesDlgs.cpp:54-88 — the click: read the status bits, pick the command in
// the reference's order (Distraction Free, then Post-It out of a
// Post-It+FullScreen pair, then FullScreen, then Post-It), send it to the
// parent, then display(false) — which, with the status the toggles leave
// behind, is what keeps the button up while another mode still names it.
- (void)_pressed:(id)sender
{
	(void)sender;
	int bs = [self getButtonStatus];

	BOOL isDistractionFree = (bs & buttonStatus_distractionFree) != 0;
	BOOL isFullScreen      = (bs & buttonStatus_fullscreen) != 0;
	BOOL isPostIt          = (bs & buttonStatus_postit) != 0;
	int cmd = 0;
	if (isDistractionFree)
	{
		cmd = IDM_VIEW_DISTRACTIONFREE;
	}
	else if (isFullScreen && isPostIt)
	{
		// remove postit firstly — the reference's own comment
		cmd = IDM_VIEW_POSTIT;
	}
	else if (isFullScreen)
	{
		cmd = IDM_VIEW_FULLSCREENTOGGLE;
	}
	else if (isPostIt)
	{
		cmd = IDM_VIEW_POSTIT;
	}
	if (cmd != 0 && _onClick != nil)
		_onClick(cmd);
	[self display:NO];
}

// lesDlgs.h:47-54 — verbatim, quirk included: display(false) keeps the
// button shown whenever the status still names a mode.
- (void)display:(BOOL)toShow
{
	if (_window == nil)
		return;	// nothing created yet — the reference's ShowWindow on a
	            // not-yet-created dialog has nothing to show either
	if (toShow)
		[_window orderFrontRegardless];	// the port never activates (AGENTS.md 8)
	else
	{
		if (_buttonStatus != buttonStatus_nada)
			[_window orderFrontRegardless];
		else
			[_window orderOut:nil];
	}
}

- (nullable NSWindow *)window
{
	return _window;
}

@end
