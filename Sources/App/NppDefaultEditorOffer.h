// NppDefaultEditorOffer.h — the first-run offer to become the default text editor.
//
// Why this exists at all. On Windows the question is answered by the installer and by
// the registry: the installer's context-menu handler is registered for every item type
// (installer/nppSetup.nsi:367-411) and the File Association page writes
// `HKCR\<ext>\shell\open\command` per extension (regExtDlg.cpp:339-379), so double
// clicking a `.txt` reaches notepad++.exe because a key says so. macOS has no registry
// to write: the handler for a content type is one user-level choice in Launch Services,
// and the only way to change it is `NSWorkspace`'s
// setDefaultApplicationAtURL:toOpenContentType:completionHandler: — which, for a type
// another application already owns, asks the person first ("the system will ask the user
// asynchronously before invoking the completion handler", NSWorkspace.h:140).
//
// The port has had the mechanism since Phase 56 (NppFileAssociationStore, driven from
// the reference's own File Association page). What it never had was the moment Phase 56
// could not provide: an *installation*. A DMG drag-to-Applications install runs no setup
// program, so nothing ever asked a new user the question the Windows installer's
// components page asks, and Textoryx sat in `LSHandlerRank = Alternate`
// (Sources/App/Info.plist) — offered in "Open With…", never the default. This is that
// missing moment: asked once per user — the answer lives in NSUserDefaults, so "not now"
// is remembered as surely as "yes" — in the
// person's own words, with the system's confirmation on top of it.
//
// Scope, and why it is one extension. The system asks once per content type it needs
// consent for — measured on 2026-12-15, three calls produced three separate dialogs. The
// 76 extensions of `defExtArray` would therefore be a wall of dialogs, which is not an
// offer but an ambush. So the offer claims `public.plain-text` (what `.txt` is), the one
// type the owner asked for by name, and points at Settings ▸ Preferences ▸ File
// Association for every other type — the reference's own page, where each takeover is
// one deliberate click and one deliberate prompt.
//
// Never asked twice, and never asked by a harness. The answer is remembered per user
// (NSUserDefaults, the native home for a per-user choice; the Windows settings tree keeps
// its Windows-only file set), and a launch that belongs to a harness — anything carrying
// an `NPP_QA_*` variable or `-settingsDir=` — is refused outright. That guard is not
// politeness: the prompt is a real window on the person's screen, and a suite that
// popped one on every launch would be the second thing on their screen all day.
//
// Copyright (C)2026 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Foundation/Foundation.h>

// AppKit's alert, forward-declared so this header stays importable from a file that has
// not pulled Cocoa in (and from one that has, which is every caller today).
@class NSAlert;

NS_ASSUME_NONNULL_BEGIN

// What the offer does with the two facts it is given. The facts, not the world: the
// decision is a function so the gate can read every branch without a dialog, a system
// prompt, or a settings tree.
typedef NS_ENUM(NSInteger, NppDefaultEditorOfferDecision) {
    NppDefaultEditorOfferAsk = 0,          // a person's launch, and nobody has answered yet
    NppDefaultEditorOfferSkippedQaRun,     // a harness instance (NPP_QA_* or -settingsDir=)
    NppDefaultEditorOfferSkippedAnswered,  // the person already chose, either way
};

FOUNDATION_EXPORT NSString *NppDefaultEditorOfferDecisionName(NppDefaultEditorOfferDecision decision);

// The decision itself. `qaLaunch` is "this launch belongs to a harness";
// `alreadyAnswered` is "the person has seen this dialog before" (see
// nppDefaultEditorOfferWasAnswered).
FOUNDATION_EXPORT NppDefaultEditorOfferDecision nppDefaultEditorOfferDecision(BOOL qaLaunch,
		                                                                     BOOL alreadyAnswered);

// The answer, remembered per user. Two answers exist because "not now" is a decision
// too: an offer that comes back on every launch is a nag, and the owner asked for an
// option at setup, not a reminder.
FOUNDATION_EXPORT NSString *const NppDefaultEditorOfferDefaultsKey;
FOUNDATION_EXPORT NSString *const NppDefaultEditorOfferAnswerAccepted;
FOUNDATION_EXPORT NSString *const NppDefaultEditorOfferAnswerDeclined;

// The rule the storage rests on: an answer of any length is an answer, so "declined"
// keeps the person from being asked again exactly as "accepted" does. Exposed because
// the storage itself is one `setObject:forKey:` into the person's real preferences, and
// there is no public way to build a scratch NSUserDefaults to test against — a test must
// not write real preferences to prove a rule this small, so it proves this one instead.
FOUNDATION_EXPORT BOOL nppDefaultEditorOfferCountsAsAnswered(NSString *_Nullable answer);

FOUNDATION_EXPORT BOOL nppDefaultEditorOfferWasAnswered(NSUserDefaults *defaults);
FOUNDATION_EXPORT void nppDefaultEditorOfferRecordAnswer(NSString *answer, NSUserDefaults *defaults);

// The extension the offer takes, and the text it says. Exposed because the harness
// checks the wording — an offer that promises more than one content type can deliver is
// the kind of claim this port is asked to prove, not to hope.
FOUNDATION_EXPORT NSString *NppDefaultEditorOfferExtension(void);
FOUNDATION_EXPORT NSString *NppDefaultEditorOfferMessageText(void);
FOUNDATION_EXPORT NSString *NppDefaultEditorOfferInformativeText(NSString *currentAppName);
FOUNDATION_EXPORT NSString *NppDefaultEditorOfferAcceptButtonTitle(void);
FOUNDATION_EXPORT NSString *NppDefaultEditorOfferDeclineButtonTitle(NSString *currentAppName);

// Does this launch belong to a harness? Any NPP_QA_* variable in the environment, or a
// -settingsDir= that put the settings tree somewhere a person did not choose.
FOUNDATION_EXPORT BOOL nppThisLaunchIsAQaRun(void);

// The decision as the production call computes it from the real world: the environment,
// the command line, and the remembered answer. Split out because a harness must be able
// to read the same answer a person's launch gets — the one that keeps it off the
// person's screen — without being able to cause the dialog itself.
FOUNDATION_EXPORT NppDefaultEditorOfferDecision nppDefaultEditorOfferWorldDecision(void);

// The dialog, assembled and NOT drawn. It exists because "the strings are right" and
// "the person sees a usable dialog" are different claims: the second one is about the
// button list and its order — which button a Return key answers, which one the safe
// choice is — and a button list is checkable on the object without ordering a window in.
// Nothing here attaches or presents: `NppOwnDialogToMainWindow` uses
// -addChildWindow:ordered:, which orders the child window, so calling it from a harness
// would put the dialog on the person's screen. The caller that means to show it does that
// itself, and only it.
FOUNDATION_EXPORT NSAlert *_Nullable nppDefaultEditorOfferBuildAlert(void);

// The production call, from AppDelegate once the boot is over. Asks nothing when the
// decision says to stay out of the way, when the type is Textoryx already, or when the
// main window is off screen (the tray's road, and the two silent command-line modes that
// exit before this point anyway).
FOUNDATION_EXPORT void nppOfferBecomingTheDefaultTextEditor(void);

NS_ASSUME_NONNULL_END
