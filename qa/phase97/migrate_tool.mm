// migrate_tool.mm — the settings carry-over's decision table, run outside the
// editor (qa/phase97's `migration` step).
//
// NppSettingsMigration.mm is compiled straight into this tool: the header needs
// nothing but Foundation, and that is why the seam takes its guards as arguments
// instead of reading the command line and the environment itself. What runs here
// is therefore the production code, not a re-implementation of it — the same
// function, the same file manager, the same staging folder.
//
// Every case gets its own Application Support folder under a temp directory, so
// the runs cannot interfere with each other and none of them can reach the real
// ~/Library. The tool prints one line per check and exits non-zero if any failed.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#import "NppSettingsMigration.h"

#import <Foundation/Foundation.h>

#include <cstdio>
#include <string>
#include <vector>

namespace {

int g_pass = 0;
std::vector<std::string> g_failed;

void check(bool ok, const std::string &what)
{
	if (ok)
	{
		++g_pass;
		printf("  OK   \t%s\n", what.c_str());
	}
	else
	{
		g_failed.push_back(what);
		printf("FAIL   \t%s\n", what.c_str());
	}
}

NSString *g_root = nil;
int g_case = 0;

// A fresh, empty `<tmp>/p97-migrate/case<N>` standing in for
// `~/Library/Application Support`.
NSString *freshCase(const char *what)
{
	++g_case;
	NSString *dir = [[NSString stringWithFormat:@"%@/p97-migrate/case%d", g_root, g_case]
		 stringByStandardizingPath];
	NSFileManager *fm = [NSFileManager defaultManager];
	[fm removeItemAtPath:dir error:nil];
	[fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
	printf("--- case %d: %s\n", g_case, what);
	return dir;
}

void writeFile(NSString *dir, NSString *rel, NSString *content)
{
	NSFileManager *fm = [NSFileManager defaultManager];
	NSString *p = [dir stringByAppendingPathComponent:rel];
	[fm createDirectoryAtPath:[p stringByDeletingLastPathComponent]
		withIntermediateDirectories:YES attributes:nil error:nil];
	[content writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

NSString *readFile(NSString *dir, NSString *rel)
{
	return [NSString stringWithContentsOfFile:[dir stringByAppendingPathComponent:rel]
	                                 encoding:NSUTF8StringEncoding error:nil];
}

// The folder the rebrand renames, and the one it renames it to.
NSString *legacy(NSString *appSupport)
{
	return [appSupport stringByAppendingPathComponent:@"Notepad++"];
}

NSString *fresh(NSString *appSupport)
{
	return [appSupport stringByAppendingPathComponent:@"Textoryx"];
}

BOOL exists(NSString *path)
{
	return [[NSFileManager defaultManager] fileExistsAtPath:path];
}

// Anything left over from a staging pass: `Textoryx.migrating-<pid>`.
BOOL anyStagingLeft(NSString *appSupport)
{
	NSArray *kids = [[NSFileManager defaultManager]
		contentsOfDirectoryAtPath:appSupport error:nil];
	for (NSString *kid in kids)
		if ([kid hasPrefix:@"Textoryx.migrating-"])
			return YES;
	return NO;
}

}   // namespace

int main(int argc, const char *argv[])
{
	@autoreleasepool
	{
		g_root = [NSString stringWithUTF8String:(argc > 1 ? argv[1] : "/tmp")];

		// 1. Nothing under the old name: the normal case for a new install, and
		//    the case that must create nothing at all.
		{
			NSString *as = freshCase("no legacy folder — a new install");
			const NppSettingsMigrationResult r = nppMigrateSettingsTree(as, NO, NO);
			check(r == NppSettingsMigrationSkippedNoLegacy, "result is skipped-no-legacy");
			check(!exists(fresh(as)), "the new folder was not created");
		}

		// 2. The one the owner is in: settings under the old name, nothing under
		//    the new one.
		{
			NSString *as = freshCase("legacy tree, no destination — the first run");
			writeFile(legacy(as), @"config.xml", @"<NotepadPlus>marker-97</NotepadPlus>\n");
			writeFile(legacy(as), @"plugins/Config/whatever.xml", @"x\n");
			const NppSettingsMigrationResult r = nppMigrateSettingsTree(as, NO, NO);
			check(r == NppSettingsMigrationCopied, "result is copied");
			check([readFile(fresh(as), @"config.xml")
				isEqualToString:@"<NotepadPlus>marker-97</NotepadPlus>\n"],
				"the destination holds config.xml with the same bytes");
			check(exists([fresh(as) stringByAppendingPathComponent:@"plugins/Config/whatever.xml"]),
				"a nested folder came across nested");
			check([readFile(legacy(as), @"config.xml")
				isEqualToString:@"<NotepadPlus>marker-97</NotepadPlus>\n"],
				"the source still holds config.xml — a copy, not a move");
			check(!anyStagingLeft(as), "no staging folder was left behind");
		}

		// 3. A destination that already has settings: the carry-over is one
		//    event, not a sync, and it must not overwrite what the person saved.
		{
			NSString *as = freshCase("the destination already has settings");
			writeFile(legacy(as), @"config.xml", @"old\n");
			writeFile(fresh(as), @"config.xml", @"mine\n");
			const NppSettingsMigrationResult r = nppMigrateSettingsTree(as, NO, NO);
			check(r == NppSettingsMigrationSkippedHasSettings,
				"result is skipped-has-settings");
			check([readFile(fresh(as), @"config.xml") isEqualToString:@"mine\n"],
				"the destination's own config.xml is untouched");
			check(!exists([fresh(as) stringByAppendingPathComponent:@"plugins"]),
				"nothing from the legacy tree was added either");
		}

		// 4. The case the editor itself creates: `.../Textoryx` exists but is
		//    empty, because the create-if-missing step runs before the
		//    command-line settings dir is read. Treating it as "already
		//    migrated" is how a person ends up with an empty editor.
		{
			NSString *as = freshCase("the destination exists but is empty");
			[[NSFileManager defaultManager] createDirectoryAtPath:fresh(as)
				withIntermediateDirectories:YES attributes:nil error:nil];
			writeFile(legacy(as), @"config.xml", @"old\n");
			const NppSettingsMigrationResult r = nppMigrateSettingsTree(as, NO, NO);
			check(r == NppSettingsMigrationCopied, "result is copied");
			check([readFile(fresh(as), @"config.xml") isEqualToString:@"old\n"],
				"config.xml moved into the folder that was standing there empty");
			check(!anyStagingLeft(as), "and the staging folder was removed");
		}

		// 5 and 6. The two guards. -settingsDir= chose the tree; a QA launch is
		//          not a person starting to use the product.
		{
			NSString *as = freshCase("-settingsDir= was given");
			writeFile(legacy(as), @"config.xml", @"old\n");
			const NppSettingsMigrationResult r = nppMigrateSettingsTree(as, YES, NO);
			check(r == NppSettingsMigrationSkippedCmdDir, "result is skipped-settingsDir");
			check(!exists(fresh(as)), "the new folder was not created");
			check(exists([legacy(as) stringByAppendingPathComponent:@"config.xml"]),
				"the legacy tree was not read or written");
		}
		{
			NSString *as = freshCase("a QA launch (NPP_QA_* in the environment)");
			writeFile(legacy(as), @"config.xml", @"old\n");
			const NppSettingsMigrationResult r = nppMigrateSettingsTree(as, NO, YES);
			check(r == NppSettingsMigrationSkippedQaRun, "result is skipped-qa-run");
			check(!exists(fresh(as)), "the new folder was not created");
		}

		// 7. A file where the folder should be: not a settings tree.
		{
			NSString *as = freshCase("a plain file named Notepad++");
			writeFile(as, @"Notepad++", @"not a folder\n");
			const NppSettingsMigrationResult r = nppMigrateSettingsTree(as, NO, NO);
			check(r == NppSettingsMigrationSkippedNoLegacy, "result is skipped-no-legacy");
			check(!exists(fresh(as)), "the new folder was not created");
		}

		// 8. A symlink stays a symlink. A plugin folder is a bundle, and a
		//    bundle is a directory people legitimately symlink into place; a
		//    copy that followed the link would turn their plugin tree into a
		//    duplicate they now have to keep in sync.
		{
			NSString *as = freshCase("a symlinked plugin inside the legacy tree");
			writeFile(as, @"elsewhere/MyPlugin.bundle/Contents/Info.plist", @"p\n");
			writeFile(legacy(as), @"config.xml", @"old\n");
			// the symlink's own parent has to exist before the link can be made
			writeFile(legacy(as), @"plugins/keep.txt", @"\n");
			NSError *err = nil;
			[[NSFileManager defaultManager]
				createSymbolicLinkAtPath:[legacy(as) stringByAppendingPathComponent:@"plugins/MyPlugin.bundle"]
                             withDestinationPath:[as stringByAppendingPathComponent:@"elsewhere/MyPlugin.bundle"]
                                         error:&err];
			check(err == nil, "the fixture's symlink was created");
			const NppSettingsMigrationResult r = nppMigrateSettingsTree(as, NO, NO);
			check(r == NppSettingsMigrationCopied, "result is copied");
			NSString *link = [fresh(as) stringByAppendingPathComponent:@"plugins/MyPlugin.bundle"];
			NSString *target = [[NSFileManager defaultManager]
				destinationOfSymbolicLinkAtPath:link error:nil];
			check(target.length > 0,
				"the plugin arrived as the same symlink, not as a copied tree");
		}

		// 9. No Application Support at all — the guard that keeps a failed
		//    lookup from building a path out of an empty string.
		{
			freshCase("no Application Support folder");
			const NppSettingsMigrationResult r = nppMigrateSettingsTree(@"", NO, NO);
			check(r == NppSettingsMigrationSkippedNoLegacy, "result is skipped-no-legacy");
		}

		// 10. The names a log line is made of: distinct, non-empty, and one per
		//     value, so a log that says what happened can be read.
		{
			freshCase("the result names");
			const std::vector<NppSettingsMigrationResult> all = {
				NppSettingsMigrationSkippedCmdDir, NppSettingsMigrationSkippedQaRun,
				NppSettingsMigrationSkippedNoLegacy, NppSettingsMigrationSkippedHasSettings,
				NppSettingsMigrationSkippedNothingToCarry,
				NppSettingsMigrationCopied, NppSettingsMigrationFailedCopy,
				NppSettingsMigrationFailedMove,
			};
			std::vector<std::string> names;
			bool ok = true;
			for (auto r : all)
			{
				const std::string n = NppSettingsMigrationResultName(r);
				if (n.empty() || n == "unknown")
					ok = false;
				names.push_back(n);
			}
			for (size_t i = 0; i < names.size() && ok; ++i)
				for (size_t k = i + 1; k < names.size(); ++k)
					if (names[i] == names[k])
						ok = false;
			check(ok && all.size() == 8,
				"all 8 results have a distinct, readable name");
		}

		// 11. The half-migrated tree, which is the case a real folder taught this
		//     file about itself: the destination holds files — `backup/`, a stray
		//     `session-15996.xml` — but no config.xml, because an earlier run
		//     stopped before bringing it. "Does the destination hold anything"
		//     called that migrated and left the person on defaults; the test is
		//     now config.xml, so the missing files still come across.
		{
			NSString *as = freshCase("the destination holds files but no config.xml");
			writeFile(legacy(as), @"config.xml", @"the person's own\n");
			writeFile(legacy(as), @"shortcuts.xml", @"the person's keys\n");
			writeFile(legacy(as), @"langs.xml", @"the person's languages\n");
			writeFile(fresh(as), @"session-15996.xml", @"already here\n");
			writeFile(fresh(as), @"backup/keep-me.txt", @"the destination's own\n");
			const NppSettingsMigrationResult r = nppMigrateSettingsTree(as, NO, NO);
			check(r == NppSettingsMigrationCopied, "result is copied");
			check([readFile(fresh(as), @"config.xml")
				isEqualToString:@"the person's own\n"],
				"config.xml came across into a folder that was holding files");
			check([readFile(fresh(as), @"shortcuts.xml")
				isEqualToString:@"the person's keys\n"],
				"so did the file that used to be lost behind the first collision");
			check([readFile(fresh(as), @"langs.xml")
				isEqualToString:@"the person's languages\n"],
				"and the one after that — a collision ends one file, not the run");
			check([readFile(fresh(as), @"session-15996.xml")
				isEqualToString:@"already here\n"],
				"the name both trees had kept its own bytes");
			check(exists([fresh(as) stringByAppendingPathComponent:@"backup/keep-me.txt"]),
				"the destination's own folder kept its own contents");
			check(!anyStagingLeft(as), "no staging folder was left behind");
		}

		// 12. The same destination one launch later: still no config.xml (the old
		//     tree never had one — a defaults-only install), but every name it has
		//     is already there. Nothing is left to bring, and saying so is what
		//     stops this copying the tree again on every launch. Only the top level
		//     is compared, which is the point of the last check: a file the old
		//     folder has inside a folder both trees have stays there.
		{
			NSString *as = freshCase("the destination already has every name");
			writeFile(legacy(as), @"themes/NS_Theme.xml", @"t\n");
			writeFile(legacy(as), @"plugins/keep.txt", @"p\n");
			writeFile(fresh(as), @"themes/its-own.xml", @"mine\n");
			writeFile(fresh(as), @"plugins/keep.txt", @"p\n");
			const NppSettingsMigrationResult r = nppMigrateSettingsTree(as, NO, NO);
			check(r == NppSettingsMigrationSkippedNothingToCarry,
				"result is skipped-nothing-to-carry");
			check(!exists([fresh(as) stringByAppendingPathComponent:@"themes/NS_Theme.xml"]),
				"nothing was copied, so the launch did no work at all");
			check([readFile(fresh(as), @"themes/its-own.xml")
				isEqualToString:@"mine\n"],
				"the destination's own file in a shared folder is untouched");
		}

		// 13. The regression the `break` cost: a destination that collides on some
		//     of the names must still bring the rest. The order the staging folder
		//     hands its children back in is the filesystem's, so the check is that
		//     every non-colliding name arrived, whichever order they came in —
		//     under the old loop the first collision abandoned everything after it.
		{
			NSString *as = freshCase("a collision in the middle of the list");
			const char *names[] = { "config.xml", "contextMenu.xml", "langs.xml",
				                    "session.xml", "shortcuts.xml", "stylers.xml" };
			for (auto n : names)
				writeFile(legacy(as), [NSString stringWithUTF8String:n],
					[NSString stringWithFormat:@"%s\n", n]);
			// three of the six already exist at the destination, and none of them
			// is config.xml, so the carry-over runs and collides on three
			for (const char *n : { "contextMenu.xml", "session.xml", "stylers.xml" })
				writeFile(fresh(as), [NSString stringWithUTF8String:n], @"kept\n");
			const NppSettingsMigrationResult r = nppMigrateSettingsTree(as, NO, NO);
			check(r == NppSettingsMigrationCopied, "result is copied");
			int brought = 0;
			for (auto n : names)
			{
				NSString *p = [fresh(as) stringByAppendingPathComponent:
					[NSString stringWithUTF8String:n]];
				if ([[NSFileManager defaultManager] fileExistsAtPath:p])
					++brought;
			}
			check(brought == 6, "all six names are at the destination: three brought, "
				"three kept — none abandoned behind a collision");
			check([readFile(fresh(as), @"config.xml") isEqualToString:@"config.xml\n"],
				"config.xml is the source's, not a default");
			check([readFile(fresh(as), @"session.xml") isEqualToString:@"kept\n"],
				"and the kept ones are still the destination's own");
		}

		printf("migrate: %d passed, %zu failed\n", g_pass, g_failed.size());
	}
	return g_failed.empty() ? 0 : 1;
}
