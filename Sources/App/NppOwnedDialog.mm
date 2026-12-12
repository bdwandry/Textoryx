// NppOwnedDialog.mm — see NppOwnedDialog.h for the rules this implements.
#import "NppOwnedDialog.h"

#import "AppDelegate.h"

// The port's one main window, through the delegate that owns it.
static NSWindow *nppTheMainWindow(void)
{
	if (![NSApp.delegate isKindOfClass:[AppDelegate class]])
		return nil;
	return [(AppDelegate *)NSApp.delegate mainWindow];
}

// Every dialog this file has attached, in attach order. The frame needs them
// when it comes back on screen (NppReattachOwnedDialogsToFrame), and it cannot
// have remembered them itself, because detaching them is the port's own doing:
// keeping a dialog out of the Dock's tile takes it out of the frame's child
// list (NppDetachVisibleOwnedDialogs), and a frame that no longer holds its
// dialogs has nothing left to walk when it is back. Measured 2026-12-12 with
// every hook this phase adds turned off: AppKit does keep the child
// relationship through a tile trip, and it also takes the dialog into the tile
// and brings it back BELOW the frame — holding on to the child list is not the
// same as keeping the owned rule. So the ownership lives here, where the
// frame's own state cannot lose it.
//
// Weak on purpose. The dialogs live exactly as long as their owners — the
// dispatcher's members, AppKit's About panel — so a strong list here would
// outlive them, and a dangling pointer in a list that is walked on every
// restore is a crash waiting for a closed dialog.
static NSPointerArray *nppOwnedDialogs(void)
{
	static NSPointerArray *registry;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{ registry = [NSPointerArray weakObjectsPointerArray]; });
	return registry;
}

static BOOL nppOwnedDialogIsRegistered(NSWindow *dialog)
{
	NSPointerArray *a = nppOwnedDialogs();
	void *p = (__bridge void *)dialog;
	for (NSUInteger i = 0; i < a.count; ++i)
		if ([a pointerAtIndex:i] == p)
			return YES;
	return NO;
}

void NppOwnDialogToMainWindow(NSWindow *dialog)
{
	if (!dialog)
		return;
	NSWindow *main = nppTheMainWindow();
	if (!main || main == dialog)
		return;
	// -addChildWindow:ordered: re-places an already attached child; the
	// containsObject guard keeps a dialog's show method (called on every open)
	// from re-ordering the parent's child list on every keystroke-free reopen.
	if (![main.childWindows containsObject:dialog])
		[main addChildWindow:dialog ordered:NSWindowAbove];
	if (!nppOwnedDialogIsRegistered(dialog))
		[nppOwnedDialogs() addPointer:(__bridge void *)dialog];
}

NSArray<NSWindow *> *NppDetachVisibleOwnedDialogs(void)
{
	NSWindow *main = nppTheMainWindow();
	if (!main)
		return @[];
	// Copy first: removeChildWindow: mutates childWindows while walking it.
	NSMutableArray<NSWindow *> *detached = [NSMutableArray array];
	for (NSWindow *c in [main.childWindows copy])
	{
		if (!c.isVisible)
			continue;   // already hidden — the parent's hide cannot hide it more
		[main removeChildWindow:c];
		[detached addObject:c];
	}
	return detached;
}

void NppReattachOwnedDialogsToFrame(void)
{
	NSWindow *main = nppTheMainWindow();
	if (!main)
		return;
	NSPointerArray *a = nppOwnedDialogs();
	[a compact];   // drop the slots of dialogs that have been deallocated
	for (NSUInteger i = 0; i < a.count; ++i)
	{
		NSWindow *c = (__bridge NSWindow *)[a pointerAtIndex:i];
		// Only what is on screen: a dialog the tray hid with minimizeDialogs(),
		// or one the user closed while the frame was away, stays hidden.
		//
		// Unconditional on purpose, unlike NppOwnDialogToMainWindow: an already
		// attached child is re-placed above the parent here, and that is the
		// point. -[NSWindow deminiaturize:] raises the owner without consulting
		// the children it already has (measured 2026-12-12: a dialog attached
		// from -windowDidDeminiaturize: is in the child list and still under the
		// frame until the attach is said again), so the caller that re-attaches
		// on the frame's way back needs the re-place, not a no-op.
		if (c && c.isVisible && c != main)
			[main addChildWindow:c ordered:NSWindowAbove];
	}
}
