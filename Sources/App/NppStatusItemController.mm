// NppStatusItemController.mm — the trayIconControler port. See the header for the
// member-by-member mapping and for what is Tier-1 dropped and why.

#import "NppStatusItemController.h"

@interface NppStatusItemController ()
// _isIconShown (trayIconControler.h:39). Same meaning: the shell has the icon.
@property (nonatomic, assign) BOOL isInTray;
// The NOTIFYICONDATA, as far as macOS has one.
@property (nonatomic, strong, nullable) NSStatusItem *statusItem;
@property (nonatomic, strong, nullable) NSMenu *menu;
// The right- and middle-click half of the callback (see -_statusBarMouseDown:). Lives
// exactly as long as the icon does.
@property (nonatomic, strong, nullable) id mouseMonitor;
@end

@implementation NppStatusItemController

- (instancetype)init
{
	self = [super init];
	if (self)
	{
		// trayIconControler.cpp:30 — `_isIconShown = false`. The reference's ctor does
		// not add the icon; neither does this one. Two of its three construction sites
		// are followed by no doTrayIcon(ADD) at all (Notepad_plus.cpp:520-524 builds the
		// object when the MinimizeToTray preference is set and leaves it hidden), and
		// the third is the hide itself (NppBigSwitch.cpp:3126-3133).
		_isInTray = NO;
	}
	return self;
}

// loadTrayIcon (Notepad_plus_Window.h:67-69) —
//
//	DPIManagerV2::loadIcon(hinst, MAKEINTRESOURCE(IDI_M30ICON),
//	                       ::GetSystemMetrics(SM_CXSMICON), ::GetSystemMetrics(SM_CYSMICON), icon)
//
// i.e. the APPLICATION icon (src/icons/npp.ico, the same resource the window and the
// installer use — there is no separate tray asset), drawn at the system's small-icon
// size. macOS's equivalent of "the small icon size for this chrome" is the status
// bar's own height less its padding, which is what a menu-bar image is drawn at. The
// image is not a template: the reference's is the full-colour .ico, so the menu bar
// shows it in colour and does not recolour it for dark mode.
+ (NSImage *)trayIconImage
{
	NSImage *app = NSApp.applicationIconImage;
	const CGFloat thickness = NSStatusBar.systemStatusBar.thickness;
	const CGFloat side = MAX(1.0, round(thickness - 4.0));   // 18pt on a 22pt bar
	if (app == nil || side <= 1.0)
		return app;

	const NSSize sz = NSMakeSize(side, side);
	NSImage *out = [[NSImage alloc] initWithSize:sz];
	[out lockFocus];
	[app drawInRect:NSMakeRect(0, 0, sz.width, sz.height)
	       fromRect:NSZeroRect
	      operation:NSCompositingOperationSourceOver
	       fraction:1.0];
	[out unlockFocus];
	return out;
}

// doTrayIcon (trayIconControler.cpp:33-45) — verbatim.
- (NppTrayIconResult)doTrayIcon:(NppTrayIconOperation)op
{
	// "if (op != ADD && op != REMOVE) return INCORRECT_OPERATION;"
	if (op != NppTrayIconAdd && op != NppTrayIconRemove)
		return NppTrayIconIncorrectOperation;

	// "if ((_isIconShown && op == ADD) || (!_isIconShown && op == REMOVE))
	//      return OPERATION_INCOHERENT;"
	if ((self.isInTray && op == NppTrayIconAdd) ||
	    (!self.isInTray && op == NppTrayIconRemove))
		return NppTrayIconOperationIncoherent;

	// "::Shell_NotifyIcon(op, &_nid); _isIconShown = !_isIconShown;"
	if (op == NppTrayIconAdd)
	{
		NSStatusItem *item =
		    [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
		if (item == nil)
			return NppTrayIconOperationIncoherent;   // no menu bar to put it on

		self.statusItem = item;

		NSButton *button = item.button;
		button.image = [NppStatusItemController trayIconImage];
		button.imageScaling = NSImageScaleProportionallyUpOrDown;
		// The reference sets NIF_TIP with an EMPTY szTip — all three construction sites
		// pass L"" and no code path ever calls NIM_MODIFY with a tip — so there is no
		// tooltip to carry over. Leaving toolTip nil is the 1:1 answer, not an omission.
		button.toolTip = nil;
		button.accessibilityLabel = @"Notepad++";   // the icon's own name; the reference's
		                                            // empty tip gives a screen reader
		                                            // nothing, and AppKit insists on one

		// The callback. Windows sends NPPM_INTERNAL_MINIMIZED_TRAY to the main window
		// with the mouse message in lParam; AppKit sends one action from the button, and
		// the event says which button. The reference's three cases are all mouse-UP
		// messages, so the action fires on up rather than on AppKit's default of down.
		//
		// The LEFT button is the only one the button can be made to answer: -sendActionOn:
		// records the mask, but a control only begins cell tracking from -mouseDown:, so
		// a right or middle click never reaches the action no matter what mask is set
		// (measured, not assumed — the first version of this file set all three and a real
		// right click on the item did nothing). The other two come from the monitor below.
		button.target = self;
		button.action = @selector(_statusItemClicked:);
		// NSEventMask…, not NSEventType…: -sendActionOn: takes a MASK, and the type
		// constants are one less than their own bits. Passing the type is not a compile
		// error and does not do nothing — it moves the click to another event, which is
		// how this file's first version ended up restoring on mouse-DOWN while its
		// comment said up.
		[button sendActionOn:NSEventMaskLeftMouseUp];

		// The right and middle clicks, which the menu bar item must answer exactly as the
		// reference's callback does. A local event monitor is the only place left: the
		// status item's button is AppKit's own object and cannot be replaced with a
		// subclass, and attaching the menu instead (the other way to get a right-click
		// menu) would make the LEFT click open the menu too, which is not the reference's
		// mapping. The events for a status item are delivered to this process, so a local
		// monitor sees them before the button does.
		//
		// Mouse-DOWN rather than the reference's UP, because that is when macOS opens a
		// menu: a menu that appeared on button-release would lag the pointer by a click
		// and would fight the tracker, which starts on release for nothing (Tier-2).
		__weak NppStatusItemController *weakSelf = self;
		_mouseMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:
		                     (NSEventMaskRightMouseDown | NSEventMaskOtherMouseDown)
		                       handler:^NSEvent *(NSEvent *event) {
			                     NppStatusItemController *aself = weakSelf;
			                     if (aself == nil)
				                     return event;
			                     const BOOL ours = [aself _isOurStatusBarEvent:event];
			                     if (NSProcessInfo.processInfo.environment[@"NPP_QA_PHASE70"] != nil)
			                     {
				                     // The window is logged too: "the monitor fired but on a
				                     // different window" and "the monitor never fired" are
				                     // different failures, and the harness has to be able to
				                     // tell them apart from the log alone.
				                     NSString *where = ours ? @"on"
				                         : [NSString stringWithFormat:@"outside (window=%@)",
				           	                    NSStringFromClass(event.window.class)];
				                     NSLog(@"p70-qa: %@ %@ the status bar's window",
				                           event.type == NSEventTypeRightMouseDown
				                             ? @"right mouse down" : @"middle mouse down", where);
			                     }
			                     if (!ours)
				                     return event;
			                     [aself _statusBarMouseDown:event];
			                     return nil;   // swallowed: this click belongs to the tray
		                     }];
	}
	else
	{
		if (self.mouseMonitor != nil)
		{
			[NSEvent removeMonitor:self.mouseMonitor];
			self.mouseMonitor = nil;
		}
		[NSStatusBar.systemStatusBar removeStatusItem:self.statusItem];
		self.statusItem = nil;
	}

	self.isInTray = !self.isInTray;
	return NppTrayIconOk;
}

// reAddTrayIcon (trayIconControler.cpp:47-60) — verbatim, including the -1 for "there
// is nothing to re-add" and the deliberate delete first ("we only re-add the tray icon
// when it has been lost and no longer exists, but we still delete it first to ensure
// it's not duplicated due to an incorrect call or something").
- (NSInteger)reAddTrayIcon
{
	if (!self.isInTray)
		return -1;

	[self doTrayIcon:NppTrayIconRemove];
	self.isInTray = NO;   // the reference's own reset — redundant with REMOVE, kept
	return [self doTrayIcon:NppTrayIconAdd];
}

- (BOOL)statusItemDroppedByTheSystem
{
	// "the shell no longer holds it" == the item's view is no longer in a window. On
	// Windows that is what WM_TASKBARCREATED tells the process; see the header.
	if (self.statusItem == nil)
		return NO;
	return self.statusItem.button.window == nil;
}

- (NSMenu *)trayMenu
{
	// LoadMenu(IDR_SYSTRAYPOPUP_MENU) + GetSubMenu(hmenu, 0) (NppBigSwitch.cpp:3205-3206).
	// The port builds the one instance here and keeps it; the dispatcher fills the rows
	// and re-runs changeLangTrayIconContexMenu on every showing, which is the part that
	// has to happen per showing on Windows.
	if (_menu == nil)
		_menu = [[NSMenu alloc] initWithTitle:@"TrayIcon"];   // the rc's POPUP name
	return _menu;
}

// The one event the button itself reports: the left mouse up. The reference's
// WM_LBUTTONUP case (NppBigSwitch.cpp:3183-3192) grabs focus, shows the window, restores
// the floating containers and the hidden dialogs, removes the icon unless this instance
// was started with -systemtray, and sends WM_SIZE. All of that is the dispatcher's
// business; here it is one callback.
- (void)_statusItemClicked:(id)sender
{
	(void)sender;

	// Gated on the harness's own variable, so a normal launch logs nothing about clicks.
	// The harness could not otherwise tell a left click from a restore that came from the
	// Dock tile or the handoff.
	if (NSProcessInfo.processInfo.environment[@"NPP_QA_PHASE70"] != nil)
		NSLog(@"p70-qa: left mouse up on the status item");

	if (self.clickHandler != nil)
		self.clickHandler(NppTrayClickLeftUp);
}

// Is this mouse event for our menu-bar item? A local monitor sees every right and middle
// click the process receives — in the editor, on a tab, in a dialog — and only the ones
// that land on the status item's own window belong to the tray. The status bar's window
// is the whole test: nothing else in the process shares it.
- (BOOL)_isOurStatusBarEvent:(NSEvent *)event
{
	NSView *button = self.statusItem.button;
	return button != nil && event.window == button.window;
}

// The right and middle clicks (NppBigSwitch.cpp:3194-3213).
- (void)_statusBarMouseDown:(NSEvent *)event
{
	if (event.type == NSEventTypeRightMouseDown)
	{
		// WM_RBUTTONUP — SetForegroundWindow, TrackPopupMenu, PostMessage(WM_NULL). The
		// reference's branch shows the menu and does nothing else: no restore, no focus
		// change, so an instance hidden in the tray stays hidden through a right click.
		// The dispatcher's case for it is empty for the same reason, and is still
		// reached, so the tray's one callback stays the one place all three clicks are
		// recorded.
		[self showTrayMenu];
		if (self.clickHandler != nil)
			self.clickHandler(NppTrayClickRightUp);
	}
	else if (event.type == NSEventTypeOtherMouseDown)
	{
		// WM_MBUTTONUP — command(IDM_SYSTRAYPOPUP_NEW_AND_PASTE), and nothing else.
		if (self.clickHandler != nil)
			self.clickHandler(NppTrayClickMiddleUp);
	}
}

// TrackPopupMenu(hTrayIconMenu, TPM_LEFTALIGN, p.x, p.y, 0, hwnd, NULL) at the cursor
// (NppBigSwitch.cpp:3211). Exposed because a QA harness has no mouse: it can put up the
// menu exactly as a right click does and shoot the same rows.
- (void)showTrayMenu
{
	NSStatusItem *item = self.statusItem;

	// LoadMenu + changeLangTrayIconContexMenu, in the reference's order, inside the
	// showing (NppBigSwitch.cpp:3205-3207).
	if (self.menuBuilder != nil)
		self.menuBuilder();

	NSMenu *menu = self.trayMenu;
	if (item == nil || menu.numberOfItems == 0)
		return;   // nothing to track — the reference's LoadMenu failing, which it does
	              // only when the resource is missing

	NSView *button = item.button;
	if (button == nil)
		return;

	// NSMenu's own tracking call is the TrackPopupMenu counterpart: it runs the tracker
	// inline and returns when the menu comes down, and the chosen row reaches the item's
	// target the same way TrackPopupMenu's WM_COMMAND does.
	//
	// It is NOT the other way round — `statusItem.menu = menu` also shows the rows, but
	// while a menu is attached the button stops sending its action for EVERY click, and
	// the reference's left and middle clicks are actions, not menus. So the menu is
	// never attached, and this call is what puts it up.
	//
	// The anchor is the button, not the cursor: macOS anchors a status item's menu to
	// the item, and the menu cannot be torn loose to a cursor position the way
	// TPM_LEFTALIGN at GetCursorPos can (Tier-2). The point is the button's bottom-left
	// corner — the menu's top-left corner goes there, which is the left-aligned hang
	// below the icon that TPM_LEFTALIGN produces.
	const NSRect b = button.bounds;
	const CGFloat y = button.isFlipped ? NSMaxY(b) : NSMinY(b);
	const BOOL chosen = [menu popUpMenuPositioningItem:nil
	                                        atLocation:NSMakePoint(NSMinX(b), y)
	                                            inView:button];
	if (NSProcessInfo.processInfo.environment[@"NPP_QA_PHASE70"] != nil)
		NSLog(@"p70-qa: the tray popup tracking ended with %@ (policy=%ld)",
		      chosen ? @"a row chosen" : @"no row chosen", (long)NSApp.activationPolicy);
}

@end
