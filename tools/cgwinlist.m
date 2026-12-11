// cgwinlist.m — every on-screen window, with the id `screencapture -l` needs.
//
// Phase 75 needs a screenshot of a SPECIFIC window, twice: the Windows reference
// running under CrossOver, and the port. Cropping a screen region cannot do that
// job honestly — the region is whatever happens to be on top, which is how five
// Phase-74 captures ended up of someone else's window (and three of them
// byte-identical to each other). Raising the window first is the other obvious
// answer, and it is worse: for the port it needs an activation the Dock rule
// forbids (AGENTS.md constraint 8), and for the reference it means touching the
// user's running application, which is not ours to move.
//
// `screencapture -l<window number>` is the third answer: it asks the window
// server for that window's own bits, so an occluded window photographs exactly as
// it draws and nothing else moves. This tool supplies the number. It is a
// separate 40-line binary rather than a PyObjC call because this machine has no
// Quartz python module, and compiling it at harness time costs about a second.
//
// Output, one line per on-screen window:
//
//     <window number>\t<pid>\t<owner name>\t<title or ->\t<x> <y> <w> <h>\t<layer>
//
// The pid is not decoration. The reference's owner name is literally "Notepad++"
// — the same name the port's own app answers to — so a harness that finds a
// window by owner name alone will happily photograph the wrong application, which
// is the same trap that makes a bare `Notepad` process glob forbidden in
// AGENTS.md. Filter by pid, and use the name only to pick which pid to take.
//
// Usage:
//     cgwinlist                 every window
//     cgwinlist <filter>        owners or titles containing <filter>
//
// Compile:
//     clang -fobjc-arc -framework CoreGraphics -framework Foundation \
//           -o tools/cgwinlist tools/cgwinlist.m

#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

int main(int argc, const char *argv[])
{
	@autoreleasepool
	{
		NSString *filter = argc > 1 ? [NSString stringWithUTF8String:argv[1]] : nil;

		CFArrayRef wins = CGWindowListCopyWindowInfo(
		    kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID);
		if (!wins)
		{
			fprintf(stderr, "cgwinlist: CGWindowListCopyWindowInfo failed\n");
			return 1;
		}

		CFIndex n = CFArrayGetCount(wins);
		for (CFIndex i = 0; i < n; ++i)
		{
			CFDictionaryRef w = (CFDictionaryRef)CFArrayGetValueAtIndex(wins, i);

			// Only real windows: layer 0 is the normal level, and a harness comparing
			// application UI has no business photographing the menu bar (layer 24), the
			// wallpaper (layer -2147483623) or someone's overlay.
			CFNumberRef layerNum = (CFNumberRef)CFDictionaryGetValue(w, kCGWindowLayer);
			int layer = 0;
			if (layerNum)
				CFNumberGetValue(layerNum, kCFNumberIntType, &layer);

			CFStringRef owner = (CFStringRef)CFDictionaryGetValue(w, kCGWindowOwnerName);
			NSString *ownerStr = owner ? (__bridge NSString *)owner : @"?";
			CFStringRef name = (CFStringRef)CFDictionaryGetValue(w, kCGWindowName);
			NSString *title = (name && CFStringGetLength(name)) ? (__bridge NSString *)name : @"-";
			if (filter && [ownerStr rangeOfString:filter options:NSCaseInsensitiveSearch].location
			                   == NSNotFound
			          && [title rangeOfString:filter options:NSCaseInsensitiveSearch].location
			                   == NSNotFound)
				continue;

			CFNumberRef num = (CFNumberRef)CFDictionaryGetValue(w, kCGWindowNumber);
			int wid = 0;
			if (num)
				CFNumberGetValue(num, kCFNumberIntType, &wid);
			CFNumberRef pidNum = (CFNumberRef)CFDictionaryGetValue(w, kCGWindowOwnerPID);
			pid_t pid = 0;
			if (pidNum)
				CFNumberGetValue(pidNum, kCFNumberIntType, &pid);

			CGRect b = CGRectZero;
			CFDictionaryRef bounds = (CFDictionaryRef)CFDictionaryGetValue(w, kCGWindowBounds);
			if (bounds)
				CGRectMakeWithDictionaryRepresentation(bounds, &b);

			printf("%d\t%d\t%s\t%s\t%.0f %.0f %.0f %.0f\t%d\n", wid, pid,
			       ownerStr.UTF8String, title.UTF8String,
			       b.origin.x, b.origin.y, b.size.width, b.size.height, layer);
		}
		CFRelease(wins);
	}
	return 0;
}
