// nppax.m — the accessibility tree of one process, as TSV.
//
// Phase 79's question is "what does a screen reader get from this application".
// The only honest way to ask it is the API a screen reader uses: the Accessibility
// API (AXUIElement), which is what VoiceOver, Switch Control and Cursor
// Reader all sit on. Asking the port's own code what it set is self-confirming —
// the same trap Phase 76 found when an assertion read back the very flag the code
// had just written. So this tool is an outside client: it attaches to a pid, walks
// the tree, and prints what the API answers. If the port never called
// setAccessibilityLabel: but AppKit derived a good label from the control's title,
// this prints the good label, because that is what the user hears.
//
// Two consequences of being an outside client, both of which matter here:
//
//   * The calling process must be trusted for Accessibility (System Settings ▸
//     Privacy & Security ▸ Accessibility). When it is not, every attribute comes
//     back empty rather than the call failing, so this tool says so up front
//     instead of printing a tree of blanks that reads like an empty application.
//   * Attributes are fetched per element, so a deep tree is slow. `--depth` bounds
//     the walk (default 4, which reaches every control of a dialog and stops at
//     table rows), and `--attrs` picks the columns a given check needs.
//
// Output, one line per element, tab-separated:
//
//     <depth>\t<role>\t<subrole>\t<title>\t<description>\t<value>\t<roleDescription>\t<help>\t<enabled>\t<x> <y> <w> <h>[\t<actions>]
//
// Depth is 0 for the window itself. Values are flattened to one line; a newline
// becomes \n so a shell pipeline stays line-oriented.
//
// The actions column is off by default and on with --actions, because it is the
// answer to a different question: "VoiceOver can read it" and "VoiceOver can act on
// it" are separate facts, and a labelled control with no AXPress is the second kind
// of dead end (a user hears "Save button" and cannot press it).
//
// Usage:
//     nppax <pid>                 the process's windows, depth 4
//     nppax <pid> --depth N       bounded depth (0 = windows only)
//     nppax <pid> --win TITLE     only the window whose title contains TITLE
//     nppax <pid> --actions       append the AX action names of every element
//     nppax --status              is THIS process trusted for Accessibility?
//
// Exit status: 0 a tree was printed, 2 not trusted, 1 nothing to walk.

#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <stdio.h>
#import <string.h>

static NSString *attr(AXUIElementRef el, CFStringRef name)
{
	CFTypeRef v = NULL;
	if (AXUIElementCopyAttributeValue(el, name, &v) != kAXErrorSuccess || v == NULL)
		return @"-";
	NSString *s = nil;
	if (CFGetTypeID(v) == CFStringGetTypeID())
		s = (__bridge NSString *)v;
	else if (CFGetTypeID(v) == CFNumberGetTypeID())
		s = [(__bridge NSNumber *)v stringValue];
	else if (CFGetTypeID(v) == CFBooleanGetTypeID())
		s = CFBooleanGetValue((CFBooleanRef)v) ? @"true" : @"false";
	else if (CFGetTypeID(v) == AXValueGetTypeID())
	{
		// Position, size and rectangle arrive as opaque AXValueRef wrappers, and each
		// needs its own getter — a size is not a rect, and answering "-" for the one
		// you forgot is how a 0-height element reads as "no geometry".
		AXValueType t = AXValueGetType(v);
		CGRect r = CGRectZero;
		CGPoint p = CGPointZero;
		CGSize z = CGSizeZero;
		if (t == kAXValueCGRectType && AXValueGetValue(v, kAXValueCGRectType, &r))
			s = [NSString stringWithFormat:@"%.0f %.0f %.0f %.0f",
				r.origin.x, r.origin.y, r.size.width, r.size.height];
		else if (t == kAXValueCGPointType && AXValueGetValue(v, kAXValueCGPointType, &p))
			s = [NSString stringWithFormat:@"%.0f %.0f", p.x, p.y];
		else if (t == kAXValueCGSizeType && AXValueGetValue(v, kAXValueCGSizeType, &z))
			s = [NSString stringWithFormat:@"%.0f %.0f", z.width, z.height];
		else
			s = @"-";
	}
	else if (CFGetTypeID(v) == CFArrayGetTypeID())
	{
		// kAXChildrenAttribute and friends: the count is what a caller wants here,
		// not the elements (the walk prints those).
		s = [NSString stringWithFormat:@"count=%lu", (unsigned long)CFArrayGetCount((CFArrayRef)v)];
	}
	else
		s = @"<other>";
	CFRelease(v);
	return s ?: @"-";
}

// One line per element. Flattened so TSV stays line-oriented whatever a label
// contains — an accessibility label with a newline is legal and would otherwise
// desynchronise every reader of this output.
static BOOL gActions = NO;
static BOOL gMenuBar = NO;

static void emit(int depth, AXUIElementRef el, NSString *role, NSString *sub, NSString *title,
                 NSString *desc, NSString *value, NSString *roleDesc, NSString *help,
                 NSString *enabled, NSString *rect)
{
	NSString *flat[9] = { role, sub, title, desc, value, roleDesc, help, enabled, rect };
	NSMutableString *line = [[NSMutableString alloc] initWithFormat:@"%d", depth];
	for (int i = 0; i < 9; ++i)
	{
		NSString *f = flat[i] ?: @"-";
		[line appendString:@"\t"];
		[line appendString:[[f stringByReplacingOccurrencesOfString:@"\t" withString:@" "]
			stringByReplacingOccurrencesOfString:@"\n" withString:@"\\n"]];
	}
	if (gActions)
	{
		// The verbs a screen reader is offered for this element.
		CFArrayRef names = NULL;
		NSMutableString *acts = [NSMutableString string];
		if (AXUIElementCopyActionNames(el, &names) == kAXErrorSuccess && names)
		{
			for (CFIndex i = 0; i < CFArrayGetCount(names); ++i)
			{
				if (i)
					[acts appendString:@","];
				[acts appendString:(__bridge NSString *)CFArrayGetValueAtIndex(names, i)];
			}
			CFRelease(names);
		}
		[line appendFormat:@"\t%@", acts.length ? acts : @"-"];
	}
	fputs(line.UTF8String, stdout);
	fputc('\n', stdout);
}

static void walk(AXUIElementRef el, int depth, int maxDepth)
{
	NSString *role = attr(el, kAXRoleAttribute);
	if ([role isEqualToString:@"-"])
		return;   // an element with no role is not in the tree a screen reader sees

	// Position and size are two attributes but one fact: "the label is right and the
	// element is 0x0 off-screen" is a real accessibility defect, and only a
	// screenshot-shaped number catches it.
	NSString *pos = attr(el, kAXPositionAttribute);
	NSString *siz = attr(el, kAXSizeAttribute);
	NSString *rect = [NSString stringWithFormat:@"%@ %@",
		[pos hasPrefix:@"-"] ? @"0 0" : pos, [siz hasPrefix:@"-"] ? @"0 0" : siz];

	emit(depth, el, role, attr(el, kAXSubroleAttribute), attr(el, kAXTitleAttribute),
	     attr(el, kAXDescriptionAttribute), attr(el, kAXValueAttribute),
	     attr(el, kAXRoleDescriptionAttribute), attr(el, kAXHelpAttribute),
	     attr(el, kAXEnabledAttribute), rect);

	if (depth >= maxDepth)
		return;
	CFTypeRef kids = NULL;
	if (AXUIElementCopyAttributeValue(el, kAXChildrenAttribute, &kids) != kAXErrorSuccess || kids == NULL)
		return;
	if (CFGetTypeID(kids) == CFArrayGetTypeID())
	{
		CFArrayRef a = (CFArrayRef)kids;
		for (CFIndex i = 0; i < CFArrayGetCount(a); ++i)
		{
			AXUIElementRef child = (AXUIElementRef)CFArrayGetValueAtIndex(a, i);
			if (AXUIElementGetTypeID() == CFGetTypeID(child))
				walk(child, depth + 1, maxDepth);
		}
	}
	CFRelease(kids);
}

int main(int argc, const char *argv[])
{
	@autoreleasepool
	{
		if (argc >= 2 && strcmp(argv[1], "--status") == 0)
		{
			// Prompt-less: a harness asks whether it can see, it does not open a
			// System Settings dialog on the user's screen to find out.
			Boolean trusted = AXIsProcessTrustedWithOptions(
				(__bridge CFDictionaryRef)@{ (__bridge id)kAXTrustedCheckOptionPrompt: @NO });
			printf("trusted=%s\n", trusted ? "yes" : "no");
			return trusted ? 0 : 2;
		}

		pid_t pid = (argc >= 2) ? (pid_t)atoi(argv[1]) : 0;
		int maxDepth = 4;
		NSString *winFilter = nil;
		for (int i = 2; i < argc; ++i)
		{
			if (strcmp(argv[i], "--depth") == 0 && i + 1 < argc)
				maxDepth = atoi(argv[++i]);
			else if (strcmp(argv[i], "--win") == 0 && i + 1 < argc)
				winFilter = [NSString stringWithUTF8String:argv[++i]];
			else if (strcmp(argv[i], "--actions") == 0)
				gActions = YES;
			else if (strcmp(argv[i], "--menubar") == 0)
				gMenuBar = YES;
		}
		if (pid <= 0)
		{
			fputs("usage: nppax <pid> [--depth N] [--win TITLE]\n"
			      "       nppax --status\n", stderr);
			return 1;
		}

		// Not trusted is not an empty tree. Say it loudly, because 400 lines of "-"
		// would otherwise read as "the application exposes nothing", which is a
		// different claim and a much worse one.
		if (!AXIsProcessTrusted())
		{
			fputs("nppax: this process is not trusted for Accessibility, so every "
			      "attribute would come back empty. Grant it in System Settings > "
			      "Privacy & Security > Accessibility.\n", stderr);
			return 2;
		}

		AXUIElementRef app = AXUIElementCreateApplication(pid);

		// The menu bar is not a window, so the walk above would never reach it. A
		// port that draws its own in-window bar (as Notepad++ does) still has to
		// answer the same questions a real menu bar answers, and this is how the
		// reference shape gets read: the system's own AXMenuBar, element for element.
		if (gMenuBar)
		{
			CFTypeRef mb = NULL;
			if (AXUIElementCopyAttributeValue(app, kAXMenuBarAttribute, &mb) != kAXErrorSuccess
			    || mb == NULL)
			{
				fputs("nppax: this process exposes no menu bar (NSApp.mainMenu is unset)\n",
				      stderr);
				CFRelease(app);
				return 1;
			}
			walk((AXUIElementRef)mb, 0, maxDepth);
			CFRelease(mb);
			CFRelease(app);
			return 0;
		}

		CFTypeRef wins = NULL;
		AXError e = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute, &wins);
		if (e != kAXErrorSuccess || wins == NULL || CFArrayGetCount((CFArrayRef)wins) == 0)
		{
			fprintf(stderr, "nppax: pid %d exposes no windows (AX error %d)\n", (int)pid, (int)e);
			CFRelease(app);
			return 1;
		}

		CFArrayRef a = (CFArrayRef)wins;
		for (CFIndex i = 0; i < CFArrayGetCount(a); ++i)
		{
			AXUIElementRef w = (AXUIElementRef)CFArrayGetValueAtIndex(a, i);
			if (winFilter && ![attr(w, kAXTitleAttribute) containsString:winFilter])
				continue;
			walk(w, 0, maxDepth);
		}
		CFRelease(wins);
		CFRelease(app);
		return 0;
	}
}
