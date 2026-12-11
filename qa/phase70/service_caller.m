// qa/phase70/service_caller.m — a client that invokes the Services verb by name,
// the way the Finder's Services submenu does.
//
// Phase 68 proved the handoff wire with foreign_peer.c, a binary that is not
// Notepad++ at all; this is the same idea for the other half of Phase 70: nothing in
// here knows anything about Notepad++, it only knows the verb's title. That is what
// makes the test worth having — Launch Services resolves "Edit with Notepad++" from
// the bundle's NSServices declaration, and the message then has to arrive at
// -editWithNotepadPlusPlus:userData:error: and open the file. If the title, the
// NSMessage or the accepted type were wrong, this fails.
//
//   ./service_caller <verb> <file> [<file>...]     -> exit 0 when the verb ran
//
// The verb's own contract is the reference's: the shell extension's command line was
// `"<exe>" "%1"`, so every selected path is handed over and none is dropped.

#import <AppKit/AppKit.h>

int main(int argc, const char *argv[])
{
	@autoreleasepool {
		if (argc < 3) {
			fprintf(stderr, "usage: %s <service title> <file> [<file>...]\n", argv[0]);
			return 2;
		}

		NSMutableArray<NSURL *> *urls = [NSMutableArray array];
		for (int i = 2; i < argc; ++i) {
			NSString *path = [NSString stringWithUTF8String:argv[i]];
			// The Finder offers the item's real path; resolve symlinks the way a
			// /tmp path arrives in practice, so the assertion downstream compares
			// canonical against canonical.
			NSString *real = [path stringByResolvingSymlinksInPath];
			NSURL *url = [NSURL fileURLWithPath:real];
			if (url == nil) {
				fprintf(stderr, "not a usable path: %s\n", argv[i]);
				return 2;
			}
			[urls addObject:url];
		}

		NSPasteboard *pb = [NSPasteboard pasteboardWithName:NSPasteboardNameGeneral];
		[pb clearContents];
		// The modern form of what the Services submenu puts up: the file URLs of the
		// selection. -readObjectsForClasses: sees these; the older
		// NSFilenamesPboardType is what pre-10.6 clients wrote.
		NSInteger written = [pb writeObjects:urls];
		if (written == 0) {
			fprintf(stderr, "the pasteboard refused the file URLs\n");
			return 2;
		}

		NSString *verb = [NSString stringWithUTF8String:argv[1]];
		BOOL ok = NSPerformService(verb, pb);
		printf("service_caller: NSPerformService(\"%s\") -> %s\n",
		       argv[1], ok ? "YES" : "NO");
		if (!ok) {
			// NO means Launch Services found no verb of that name accepting this
			// pasteboard, or the providing app refused it. The harness has a separate
			// check for the daemon's own list (/usr/bin/pbs -dump_pboard), so a
			// failure here says "registered but not reachable" rather than leaving the
			// two causes mixed together.
			printf("service_caller: not registered for this pasteboard, or refused\n");
			return 1;
		}
		printf("service_caller: %lu path(s) handed to the verb\n", (unsigned long)urls.count);
		return 0;
	}
}
