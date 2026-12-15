// NppSettingsMigration.mm — see NppSettingsMigration.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#import "NppSettingsMigration.h"

#import <Cocoa/Cocoa.h>

#include <cstdlib>
#include <unistd.h>   // ::getpid — the staging folder's suffix

#include "NppProductName.h"

namespace
{

// The folder this product's former name left behind. A literal on purpose: it
// names the *previous* product name, so it must not read NppProductName — and it
// is the only place in the tree that still spells that name in a path.
constexpr const char kLegacyFolderName[] = "Notepad++";

// The file that says a folder is a settings tree. `NppParameters::load()` reads
// config.xml first of everything (Parameters.cpp:404-409), and it is the file a
// person's settings are judged by: their theme, their shortcuts, their session
// behaviour, their backup policy. A folder without it has not been configured,
// whatever else sits beside it — which is why "holds any file at all" is not the
// test (see the header).
constexpr const char kSettingsMarkerName[] = "config.xml";

// The staging name, suffixed with the pid so two instances starting at the same
// moment cannot stage into the same folder.
NSString *stagingPath(NSString *parent)
{
	return [parent stringByAppendingPathComponent:
		[NSString stringWithFormat:@"Textoryx.migrating-%d",
			static_cast<int>(::getpid())]];
}

// Is this folder a settings tree? See kSettingsMarkerName.
BOOL holdsSettingsTree(NSString *path)
{
	return [[NSFileManager defaultManager]
		fileExistsAtPath:[path stringByAppendingPathComponent:
			@(kSettingsMarkerName)]];
}

// Does the destination already hold every name the source's top level has? If it
// does, the carry-over has nothing left to bring and a later launch must not
// repeat the copy. Only the top level is compared, and deliberately so: this is
// a one-time carry-over, not a sync, so a file the person added inside `themes/`
// after the move belongs to the destination now and walking the source again to
// look for it would be the sync this function is not.
//
// An unreadable or empty source answers "nothing to carry" — the safe answer,
// because it leaves the destination exactly as it is.
BOOL holdsNothingToCarry(NSString *legacy, NSString *fresh)
{
	NSFileManager *fm = [NSFileManager defaultManager];
	NSArray *names = [fm contentsOfDirectoryAtPath:legacy error:nil];
	if (names.count == 0)
		return YES;
	for (NSString *name in names)
	{
		if (![fm fileExistsAtPath:[fresh stringByAppendingPathComponent:name]])
			return NO;
	}
	return YES;
}

}   // namespace

const char *NppSettingsMigrationResultName(NppSettingsMigrationResult r)
{
	switch (r)
	{
		case NppSettingsMigrationSkippedCmdDir:		return "skipped-settingsDir";
		case NppSettingsMigrationSkippedQaRun:		return "skipped-qa-run";
		case NppSettingsMigrationSkippedNoLegacy:	return "skipped-no-legacy";
		case NppSettingsMigrationSkippedHasSettings: return "skipped-has-settings";
		case NppSettingsMigrationSkippedNothingToCarry: return "skipped-nothing-to-carry";
		case NppSettingsMigrationCopied:				return "copied";
		case NppSettingsMigrationFailedCopy:			return "failed-copy";
		case NppSettingsMigrationFailedMove:			return "failed-move";
	}
	return "unknown";
}

NppSettingsMigrationResult nppMigrateSettingsTree(NSString *appSupport,
												 BOOL cmdSettingsDirGiven,
												 BOOL isQaRun)
{
	if (cmdSettingsDirGiven)
		return NppSettingsMigrationSkippedCmdDir;
	if (isQaRun)
		return NppSettingsMigrationSkippedQaRun;
	if (appSupport.length == 0)
		return NppSettingsMigrationSkippedNoLegacy;

	NSFileManager *fm = [NSFileManager defaultManager];
	NSString *legacy = [appSupport stringByAppendingPathComponent:@(kLegacyFolderName)];
	NSString *fresh = [appSupport stringByAppendingPathComponent:@(NppProductNameUtf8)];

	BOOL isDir = NO;
	if (![fm fileExistsAtPath:legacy isDirectory:&isDir] || !isDir)
		return NppSettingsMigrationSkippedNoLegacy;
	if ([fm fileExistsAtPath:fresh])
	{
		if (holdsSettingsTree(fresh))
			return NppSettingsMigrationSkippedHasSettings;
		if (holdsNothingToCarry(legacy, fresh))
			return NppSettingsMigrationSkippedNothingToCarry;
	}

	// Stage, then move. `copyItemAtURL:` preserves attributes and keeps symlinks
	// as symlinks, which matters here: a plugin folder is a bundle, and a bundle
	// is a directory a person may well have symlinked into place.
	NSError *err = nil;
	NSString *stage = stagingPath(appSupport);
	if (![fm copyItemAtURL:[NSURL fileURLWithPath:legacy]
		toURL:[NSURL fileURLWithPath:stage]
		 error:&err])
	{
		NSLog(@"NppSettings: could not copy %@ — starting with an empty settings "
			  @"folder (%@)", legacy, err.localizedDescription);
		[fm removeItemAtPath:stage error:nil];
		return NppSettingsMigrationFailedCopy;
	}

	// The destination either does not exist, in which case the staged copy takes
	// its name, or it exists and is empty, in which case the staged children move
	// into it and the empty folder keeps its name. The second half is not
	// tidiness: `moveItemAtURL:` refuses to overwrite a directory, so this is the
	// only way a folder the editor made before the settings dir was known can
	// still receive the tree.
	NSArray *staged = [fm contentsOfDirectoryAtPath:stage error:nil];
	if (![fm fileExistsAtPath:fresh])
	{
		if (![fm moveItemAtURL:[NSURL fileURLWithPath:stage]
			toURL:[NSURL fileURLWithPath:fresh]
			 error:&err])
		{
			// The realistic cause is the second instance of this launch winning
			// the same race. Its tree is the one that stays; drop the stage
			// either way — the next launch finds a destination with settings in
			// it and stays out.
			NSLog(@"NppSettings: staged copy of %@ could not take %@'s place (%@) "
				  @"— the staging copy is discarded", legacy, fresh,
				  err.localizedDescription);
			[fm removeItemAtPath:stage error:nil];
			return NppSettingsMigrationFailedMove;
		}
	}
	else
	{
		// The destination exists and is not a settings tree, so what is in it is
		// this product's own doing: the folder `Parameters.cpp:286` creates, and
		// whatever a launch wrote before it ever got as far as config.xml. Bring
		// across everything the source has that the destination does not, and let
		// the destination keep its own file where a name exists on both sides —
		// `moveItemAtPath:` will not overwrite, and the file already there is the
		// one that tree has been reading.
		//
		// A collision is that one file's bad luck, not the run's. This loop used to
		// `break` on the first failure, and the staging folder was then deleted
		// whole, so a single existing name cost every remaining child its copy —
		// and the destination, now holding files, answered the old "does it hold
		// anything" test as migrated, so no later launch tried again. Six files
		// stayed behind on a real tree that way while the log said "copied". Name
		// what did not come across instead; the counts are the report.
		NSMutableArray<NSString *> *kept = [NSMutableArray array];
		NSUInteger moved = 0;
		for (NSString *kid in staged)
		{
			if (![fm moveItemAtPath:[stage stringByAppendingPathComponent:kid]
				toPath:[fresh stringByAppendingPathComponent:kid]
				 error:&err])
			{
				[kept addObject:kid];
				continue;
			}
			++moved;
		}
		[fm removeItemAtPath:stage error:nil];
		if (moved == 0 && kept.count > 0)
			return NppSettingsMigrationFailedMove;
		if (kept.count > 0)
		{
			NSLog(@"NppSettings: copied %@ into the existing %@ — %lu item(s) came "
				  @"across, %lu stayed as they are (%@). The original is untouched.",
				  legacy, fresh, static_cast<unsigned long>(moved),
				  static_cast<unsigned long>(kept.count),
				  [kept componentsJoinedByString:@", "]);
			return NppSettingsMigrationCopied;
		}
		NSLog(@"NppSettings: copied %@ into the existing %@ (%lu item(s), the "
			  @"original is untouched)", legacy, fresh,
			  static_cast<unsigned long>(moved));
		return NppSettingsMigrationCopied;
	}

	// The source is left exactly where it was, for the reason in the header: a
	// copy, not a move. Counting the files is not bookkeeping for its own sake —
	// it is the number a person compares against what they had, when the first
	// thing the renamed app asks them to trust is that nothing was lost.
	NSArray *all = [fm subpathsOfDirectoryAtPath:fresh error:nil];
	NSLog(@"NppSettings: copied %@ to %@ (%lu item(s), the original is untouched)",
		  legacy, fresh, static_cast<unsigned long>(all.count));
	return NppSettingsMigrationCopied;
}

void nppMigrateLegacySettingsDir(BOOL cmdSettingsDirGiven)
{
	NSString *appSupport = NSSearchPathForDirectoriesInDomains(
		NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;

	const NppSettingsMigrationResult r = nppMigrateSettingsTree(
		appSupport, cmdSettingsDirGiven,
		getenv("NPP_QA_SKIP_SELFTEST") != nullptr
			|| getenv("NPP_QA_INSTANCE_DIR") != nullptr);

	// Only the interesting outcomes get a line. A person's first launch says what
	// came across (the `Copied` paths log it themselves), and a failure says why.
	// Everything else stays quiet — including `skipped-has-settings`, which the
	// first version of this function logged on every launch after the first: a
	// line that appears at every launch is a line that teaches the reader to
	// ignore the log, and the one line worth reading ("here is what came across")
	// would have been buried in it.
	if (r == NppSettingsMigrationFailedCopy || r == NppSettingsMigrationFailedMove)
	{
		NSLog(@"NppSettings: the carry-over from the previous name did not finish "
			  @"(%s)", NppSettingsMigrationResultName(r));
	}
}
