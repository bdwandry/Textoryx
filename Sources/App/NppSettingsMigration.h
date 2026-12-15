// NppSettingsMigration.h — carry the settings tree over from the folder this
// product's former name left behind.
//
// The port used to be called Notepad++, so its settings lived (and, for anyone
// who ran an earlier build, still live) in
// `~/Library/Application Support/Notepad++`. The product is Textoryx now, and
// its settings live in `~/Library/Application Support/Textoryx`
// (NppProductName.h's `NppSettingsFolderName`). Without a carry-over, a person
// who had been using the port would open the renamed app and find an empty
// editor: no config.xml, no session, no themes, no bookmarks, no plugins.
//
// Called from Sources/App/main.mm once, right after `_userPath` is derived and
// before `NppParameters::load()` reads config.xml out of it.
//
// The two functions are split so the rule can be tested without an editor.
// `nppMigrateSettingsTree()` takes the folder it works in and the two guard
// flags as arguments; `nppMigrateLegacySettingsDir()` is the production call
// that reads the real Application Support folder and the environment. Nothing
// here needs `NppParameters`: the caller has already turned the command line
// into one bool, and that is what keeps this header includable from a test
// tool (`qa/phase97/migrate_tool.mm` compiles this file on its own).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#import <Foundation/Foundation.h>

// What a migration attempt did. The value is logged, and it is what the gate
// compares against — a function that only returns "it happened" cannot tell a
// run that correctly stayed out of the way from one that silently failed.
typedef NS_ENUM(NSInteger, NppSettingsMigrationResult) {
	NppSettingsMigrationSkippedCmdDir = 0,	// -settingsDir= chose the tree
	NppSettingsMigrationSkippedQaRun,		// a QA launch (NPP_QA_* in the environment)
	NppSettingsMigrationSkippedNoLegacy,	// no folder under the old name
	NppSettingsMigrationSkippedHasSettings,	// the destination is a settings tree
	NppSettingsMigrationSkippedNothingToCarry,	// every name it has, it already has
	NppSettingsMigrationCopied,
	NppSettingsMigrationFailedCopy,
	NppSettingsMigrationFailedMove,
};

// Carries `<appSupport>/Notepad++` over to `<appSupport>/Textoryx` — once, and
// only when it is safe to. `cmdSettingsDirGiven` and `isQaRun` are the two
// guards, as arguments rather than as reads, so a test can hold either one.
//
//   * `cmdSettingsDirGiven` — `-settingsDir=` is the first priority of the user
//     directory ladder when _cmdSettingsDir is set (Parameters.cpp:1408-1424),
//     so the caller has already
//     chosen a tree and copying someone else's into it would be a surprise. It
//     is also what keeps the harnesses out of the real folder: each one passes
//     the flag.
//   * `isQaRun` — the same reason stated plainly: a harness that sets
//     `NPP_QA_SKIP_SELFTEST` or `NPP_QA_INSTANCE_DIR` is not a person starting
//     to use the product.
//
// Both guards are best effort, and it is worth being exact about why that is
// acceptable. They read the environment, and an environment does not survive
// every way this product can start itself: the two relaunches go out through
// `openApplicationAtURL:` (`relaunchAfterQuit` in Sources/App/AppDelegate.mm,
// after Plugins Admin finishes; `-multiInst` in
// Sources/App/NppCommandDispatcher.mm:7296), and LaunchServices starts that
// process from launchd, so the child inherits neither the `NPP_QA_*` variables
// nor a `-settingsDir=`. One of those children did carry the owner's real tree
// over, mid-sweep, while every harness witness reported the folder unchanged.
// What makes that survivable is not the guards: it is that the operation is a
// copy that destroys nothing and, now the destination test asks for config.xml,
// is re-runnable until it is finished. A launch that should have stayed out of
// the real folder can therefore only ever complete the carry-over, never damage
// it — and `qa/phase97`'s `carryover` step reads the real folder's state from
// the outside, so "it finished" is a measured fact rather than an assumption
// about which launches ran.
//   * a destination that is already a *settings tree* is a first run that happened
//     earlier. The carry-over is a one-time event, not a sync, and it must never
//     overwrite a file the user has edited since. Two things do not count as a
//     settings tree, and both were learned the hard way:
//       - An *empty* destination. The editor creates `.../Textoryx` before it reads
//         the command-line settings dir (the create-if-missing step at
//         Parameters.cpp:286's `nppDoesDirectoryExist`/`mkdir`, the reference's
//         `CreateDirectory`), so a harness launch can leave the name standing there
//         with nothing in it, and treating that as "already migrated" is how a
//         person ends up with an empty editor.
//       - A destination that holds *some* files but no `config.xml`. The first
//         version of this file asked "does the destination hold anything", and a
//         real tree answered it the wrong way: `backup/`, `themes/`, `plugins/` and
//         six `session-*.xml` had come across while `config.xml`, `shortcuts.xml`,
//         `langs.xml`, `stylers.xml`, `contextMenu.xml` and `session.xml` had not.
//         That folder is a carry-over that stopped halfway, not a first run, and
//         once it counted as migrated no later launch brought the missing files —
//         the person gets default settings, their real `config.xml` stays under the
//         old name, and the log says "copied". So the question is the one the
//         editor itself asks: is there a `config.xml` (`Parameters.cpp:409` reads
//         it first)? If not, keep carrying.
//   * a destination that is not a settings tree but already holds every name the
//     source has has nothing left to come across, and saying so stops a
//     defaults-only install (whose old folder never had a `config.xml` either)
//     from re-copying the tree on every launch.
//   * no legacy folder means nothing to do.
//
// The source is copied, never moved: a person who installs Textoryx and then
// goes back to an older build must not find their settings gone, and a copy that
// fails halfway leaves the original intact. The copy is staged in a sibling
// folder and moved into place from there, so a crash, or a second instance
// starting at the same moment, cannot leave a half-built tree at the
// destination's name. Where a name exists on both sides the destination keeps
// its own file — `moveItemAtPath:` will not overwrite, and the file already
// there is the one that tree has been reading — but that is one file's bad luck,
// not the run's: every other name still comes across, and the ones that did not
// are named in the log rather than dropped, because a silent halfway result is
// exactly what the two tests above exist to catch.
NppSettingsMigrationResult nppMigrateSettingsTree(NSString *appSupport,
												  BOOL cmdSettingsDirGiven,
												  BOOL isQaRun);

// The production call: the real Application Support folder, the real
// environment. `cmdSettingsDirGiven` is
// `!nppParameters.getCmdSettingsDir().empty()`. Logs what it did — silence is
// right for the three skip cases a normal launch never reaches, and the log
// lines are what `qa/phase97` reads back.
void nppMigrateLegacySettingsDir(BOOL cmdSettingsDirGiven);

// The result as a word, for the log and for a test's failure message.
const char *NppSettingsMigrationResultName(NppSettingsMigrationResult r);
