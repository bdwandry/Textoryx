// NppDefaultEditorOffer.mm — see NppDefaultEditorOffer.h for what this is and why one
// extension is the whole offer.
#import "NppDefaultEditorOffer.h"

#import <Cocoa/Cocoa.h>

#import "NppPreferenceDialog.h"   // NppFileAssociationStore — the one Launch Services writer
#import "AppDelegate.h"          // the main window, for the "is there a frame to ask from" guard
#import "NppOwnedDialog.h"       // NppOwnDialogToMainWindow — the Phase-89 z-order rule
#import "NppProductName.h"       // NppProductNameUtf8, the name the offer uses for itself
#include "Parameters.h"           // NppParameters::getCmdSettingsDir()

#include <string>

NSString *const NppDefaultEditorOfferDefaultsKey = @"NppDefaultEditorOfferAnswer";
NSString *const NppDefaultEditorOfferAnswerAccepted = @"accepted";
NSString *const NppDefaultEditorOfferAnswerDeclined = @"declined";

// The one type the offer claims. `.txt` resolves to `public.plain-text`, whose
// extensions the system's own dialog names for itself ("Do you want all documents with
// the extensions .txt and .text to open with …"), so the offer does not have to list
// them and cannot promise a set it did not ask for.
NSString *NppDefaultEditorOfferExtension(void)
{
	return @".txt";
}

NSString *NppDefaultEditorOfferDecisionName(NppDefaultEditorOfferDecision decision)
{
	switch (decision)
	{
		case NppDefaultEditorOfferAsk:				return @"ask";
		case NppDefaultEditorOfferSkippedQaRun:		return @"skipped-qa-run";
		case NppDefaultEditorOfferSkippedAnswered:	return @"skipped-answered";
	}
	return @"unknown";
}

NppDefaultEditorOfferDecision nppDefaultEditorOfferDecision(BOOL qaLaunch, BOOL alreadyAnswered)
{
	// The harness guard is first and absolute: a suite run must not be able to reach a
	// system prompt even if its throwaway settings tree looks exactly like a first run —
	// and it always does, because every harness builds one.
	if (qaLaunch)
		return NppDefaultEditorOfferSkippedQaRun;
	if (alreadyAnswered)
		return NppDefaultEditorOfferSkippedAnswered;
	return NppDefaultEditorOfferAsk;
}

BOOL nppDefaultEditorOfferCountsAsAnswered(NSString *answer)
{
	return answer.length != 0;
}

BOOL nppDefaultEditorOfferWasAnswered(NSUserDefaults *defaults)
{
	return nppDefaultEditorOfferCountsAsAnswered(
		[defaults stringForKey:NppDefaultEditorOfferDefaultsKey]);
}

void nppDefaultEditorOfferRecordAnswer(NSString *answer, NSUserDefaults *defaults)
{
	[defaults setObject:answer forKey:NppDefaultEditorOfferDefaultsKey];
}

// The two sentences. Written to say three things truthfully: what would change, that
// macOS asks as well (so the second dialog is not a surprise), and where the other file
// types live (so the offer is not mistaken for the whole feature).
NSString *NppDefaultEditorOfferMessageText(void)
{
	return [NSString stringWithFormat:@"Open text files in %@?",
	        [NSString stringWithUTF8String:NppProductNameUtf8]];
}

NSString *NppDefaultEditorOfferInformativeText(NSString *currentAppName)
{
	return [NSString stringWithFormat:
		@"Right now, a .txt file opens in “%@”. %@ can take that over, and macOS will "
		@"ask you to confirm it — every application is asked. Any other file type is one "
		@"click in Settings ▸ Preferences ▸ File Association.",
		currentAppName, [NSString stringWithUTF8String:NppProductNameUtf8]];
}

NSString *NppDefaultEditorOfferAcceptButtonTitle(void)
{
	return [NSString stringWithFormat:@"Open Text Files in %@",
	        [NSString stringWithUTF8String:NppProductNameUtf8]];
}

NSString *NppDefaultEditorOfferDeclineButtonTitle(NSString *currentAppName)
{
	return [NSString stringWithFormat:@"Keep Using %@", currentAppName];
}

BOOL nppThisLaunchIsAQaRun(void)
{
	for (NSString *key in NSProcessInfo.processInfo.environment)
	{
		if ([key hasPrefix:@"NPP_QA_"])
			return YES;
	}

	// -settingsDir= is the other half: the harnesses all pass it, and the migration's
	// guard (NppSettingsMigration.mm) treats it the same way for the same reason — a
	// launch that was pointed at a tree a person did not choose is not that person's
	// first run.
	const std::wstring &cmdDir = NppParameters::getInstance().getCmdSettingsDir();
	return !cmdDir.empty();
}

// Who opens .txt today, by the name a person would use for it. The bundle's own display
// name when it has one, the file name otherwise (a command-line tool with no bundle
// answers nil for both, and the lastPathComponent is the only thing worth saying then).
static NSString *NppCurrentHandlerDisplayName(void)
{
	NSURL *url = [[NppFileAssociationStore sharedStore]
		handlerURLForExtension:NppDefaultEditorOfferExtension()];
	if (!url)
		return @"another application";

	NSBundle *b = [NSBundle bundleWithURL:url];
	NSString *name = [b objectForInfoDictionaryKey:@"CFBundleDisplayName"];
	if (name.length == 0)
		name = [b objectForInfoDictionaryKey:@"CFBundleName"];
	if (name.length == 0)
	{
		name = url.lastPathComponent;
		if ([name.pathExtension isEqualToString:@"app"])
			name = name.stringByDeletingPathExtension;
	}
	return name.length ? name : @"another application";
}

NppDefaultEditorOfferDecision nppDefaultEditorOfferWorldDecision(void)
{
	return nppDefaultEditorOfferDecision(nppThisLaunchIsAQaRun(),
	                                     nppDefaultEditorOfferWasAnswered(
	                                         NSUserDefaults.standardUserDefaults));
}

// The dialog, assembled and not drawn — see the header. Two things in here are worth
// the reading, and both are pinned by qa/phase101:
//
//   * the button ORDER, because the first button is the one Return answers; and
//   * the DEFAULT button, which is deliberately NOT the first one. Taking over a file
//     type is reversible and it is what the person asked for, but it is still a change to
//     their machine, and the system's own consent dialog on the other side of this answer
//     makes the conservative choice its default ("Keep Using TextEdit" / "Use <app>").
//     Matching that is the difference between an offer and a trap you can fall into with
//     a keystroke.
NSAlert *nppDefaultEditorOfferBuildAlert(void)
{
	NSString *const current = NppCurrentHandlerDisplayName();

	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = NppDefaultEditorOfferMessageText();
	alert.informativeText = NppDefaultEditorOfferInformativeText(current);
	[alert addButtonWithTitle:NppDefaultEditorOfferAcceptButtonTitle()];
	[alert addButtonWithTitle:NppDefaultEditorOfferDeclineButtonTitle(current)];
	alert.alertStyle = NSAlertStyleInformational;
	// The first button answers Return; this moves that to the second one.
	alert.window.defaultButtonCell = (NSButtonCell *)alert.buttons.lastObject.cell;
	return alert;
}

void nppOfferBecomingTheDefaultTextEditor(void)
{
	const NppDefaultEditorOfferDecision decision = nppDefaultEditorOfferWorldDecision();

	if (decision != NppDefaultEditorOfferAsk)
		return;

	NppFileAssociationStore *store = [NppFileAssociationStore sharedStore];
	store.applicationBundleId = [[NSBundle mainBundle] bundleIdentifier];
	NSString *ext = NppDefaultEditorOfferExtension();

	// Nothing to offer when the answer is already the one the offer would give: the
	// person took it from the File Association page, or from Finder's "Change All…".
	// Remember that and stop asking, rather than asking every launch for a type this app
	// already owns.
	if ([store isExtension:ext handledByThisApplication:store.applicationBundleId])
	{
		nppDefaultEditorOfferRecordAnswer(NppDefaultEditorOfferAnswerAccepted,
		                                  NSUserDefaults.standardUserDefaults);
		NSLog(@"NppDefaultEditor: %@ already opens here, so nothing was asked", ext);
		return;
	}

	// An offer needs a frame to be asked from. The tray's road puts the window off screen
	// (NppBigSwitch.cpp:3138's counterpart), and a dialog with no window behind it is a
	// box appearing out of nowhere.
	if (![NSApp.delegate isKindOfClass:[AppDelegate class]])
		return;
	NSWindow *mainWindow = [(AppDelegate *)NSApp.delegate mainWindow];
	if (mainWindow == nil || !mainWindow.isVisible)
		return;

	const NSAlert *const alert = nppDefaultEditorOfferBuildAlert();

	// Attached to the frame, so it cannot be lost behind it (the owned-dialog rule of
	// Phase 89 — NppOwnedDialog.h). This is the point the dialog becomes visible: the
	// builder alone never does that, which is what lets the harness read the button list.
	NppOwnDialogToMainWindow(alert.window);

	const NSModalResponse answer = [alert runModal];

	if (answer != NSAlertFirstButtonReturn)
	{
		nppDefaultEditorOfferRecordAnswer(NppDefaultEditorOfferAnswerDeclined,
		                                  NSUserDefaults.standardUserDefaults);
		NSLog(@"NppDefaultEditor: the offer was declined, %@ keeps its current handler",
		      NppDefaultEditorOfferExtension());
		return;
	}

	nppDefaultEditorOfferRecordAnswer(NppDefaultEditorOfferAnswerAccepted,
	                                  NSUserDefaults.standardUserDefaults);

	// The write. Asynchronous on purpose: for a type another application owns, the
	// system asks the person before it answers, and the answer is what gets logged —
	// "the button was clicked" is not "the type moved". See NppLogFileAssociationWrite.
	[store registerExtension:ext completion:^(BOOL applied) {
		NSLog(@"NppDefaultEditor: the offer was accepted and the system was asked about "
		      @"%@ (%@)", ext, applied ? @"it is Textoryx now" : @"the handler is unchanged");
	}];
}
