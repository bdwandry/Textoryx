// tray_clicker — one real mouse click at a global display position, for qa/phase70.
//
// The second mode is a real key: `tray_clicker escape` posts keycode 53 the same way,
// because a menu that is being tracked does not take its keys from System Events. AppleScript's
// `key code 53' goes to the frontmost application, and the app that owns a tray popup is an
// accessory whose window is off screen — so the frontmost application is somebody else and the
// Escape lands nowhere. Measured: the popup stayed up, and every later step of the harness
// queued behind the modal tracker. A posted key event goes to whatever is tracking, exactly
// like the keyboard does.
//
// The tray's three clicks ARE the feature (NppBigSwitch.cpp:3177-3216: left up restores,
// middle up is "New and Paste", right up is TrackPopupMenu), and the accessibility API
// has no verb for either a right click or a middle click — System Events can only press.
// So the harness posts the events itself, through the window server: CGEventPost puts a
// genuine mouse event at a screen position, and the menu bar item, the button, the
// status item's action and the app all see exactly what a hand produces. Nothing inside
// the app is asked to cooperate.
//
//	usage: tray_clicker <x> <y> <left|right|middle>
//	usage: tray_clicker escape
//
// The coordinates are the window server's, i.e. top-left origin, which is what System
// Events reports for `position of menu bar item ...` and what screencapture crops by —
// the same space the whole harness works in.
//
// Needs the harness's shell to be trusted for Accessibility (the same permission that
// lets it post AppleEvents). Without it CGEventPost silently drops the events, which is
// why the harness checks the effect rather than the return value.

#import <ApplicationServices/ApplicationServices.h>
#import <Foundation/Foundation.h>

int main(int argc, const char *const *argv)
{
	@autoreleasepool
	{
		// The one key the harness needs: Escape takes a tracked menu down, and it has to
		// arrive through the window server for the reason at the top of this file.
		if (argc == 2 && strcmp(argv[1], "escape") == 0)
		{
			CGEventRef kdown = CGEventCreateKeyboardEvent(NULL, (CGKeyCode)53, true);
			CGEventRef kup = CGEventCreateKeyboardEvent(NULL, (CGKeyCode)53, false);
			CGEventPost(kCGSessionEventTap, kdown);
			[NSThread sleepForTimeInterval:0.1];
			CGEventPost(kCGSessionEventTap, kup);
			CFRelease(kdown);
			CFRelease(kup);
			[NSThread sleepForTimeInterval:0.4];
			return 0;
		}

		if (argc < 4)
		{
			fprintf(stderr, "usage: %s <x> <y> <left|right|middle> | %s escape\n",
			        argv[0], argv[0]);
			return 2;
		}

		const CGPoint p = CGPointMake(atof(argv[1]), atof(argv[2]));
		const NSString *kind = [NSString stringWithUTF8String:argv[3]];

		CGMouseButton button = kCGMouseButtonLeft;
		CGEventType down = kCGEventLeftMouseDown;
		CGEventType up = kCGEventLeftMouseUp;
		if ([kind isEqualToString:@"right"])
		{
			button = kCGMouseButtonRight;
			down = kCGEventRightMouseDown;
			up = kCGEventRightMouseUp;
		}
		else if ([kind isEqualToString:@"middle"])
		{
			button = kCGMouseButtonCenter;
			down = kCGEventOtherMouseDown;
			up = kCGEventOtherMouseUp;
		}
		else if (![kind isEqualToString:@"left"])
		{
			fprintf(stderr, "tray_clicker: unknown button '%s'\n", argv[3]);
			return 2;
		}

		void (^post)(CGEventType, NSTimeInterval) = ^(CGEventType type, NSTimeInterval before) {
			[NSThread sleepForTimeInterval:before];
			CGEventRef e = CGEventCreateMouseEvent(NULL, type, p, button);
			CGEventPost(kCGSessionEventTap, e);
			CFRelease(e);
		};

		// Move first: the menu bar highlights the item under the cursor, and a status
		// item that never saw the cursor is a different code path than one the user
		// aimed at.
		post(kCGEventMouseMoved, 0.25);
		post(down, 0.15);
		post(up, 0.15);
		// Let the click land before the process exits — the events are queued, not
		// delivered synchronously.
		[NSThread sleepForTimeInterval:0.4];
	}
	return 0;
}
