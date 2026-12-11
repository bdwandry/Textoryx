// NppMacShellProvider.mm — see NppMacShellProvider.h for the Tier map.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#include "NppMacShellProvider.h"

#import <Cocoa/Cocoa.h>

#include <sys/stat.h>
#include <unistd.h>
#include <cstring>
#include <string>

namespace
{
	// The wide/NSString pair (wchar_t is UTF-32 here, so the NSData round trip
	// is the safe conversion — the per-file convention).
	NSString *NSStringFromW(const wchar_t *w)
	{
		if (w == nullptr || w[0] == L'\0')
			return @"";
		const size_t len = std::wcslen(w);
		NSData *d = [NSData dataWithBytes:w length:len * sizeof(wchar_t)];
		NSString *s = [[NSString alloc] initWithData:d encoding:NSUTF32LittleEndianStringEncoding];
		return s ?: @"";
	}

	std::wstring WFromNSString(NSString *s)
	{
		if (s.length == 0)
			return std::wstring();
		NSData *d = [s dataUsingEncoding:NSUTF32LittleEndianStringEncoding];
		std::wstring out(d.length / sizeof(wchar_t), L'\0');
		if (d.length)
			std::memcpy(out.data(), d.bytes, d.length);
		return out;
	}

	// The value a successful ShellExecute answers with: anything above 32
	// (RunDlg.cpp:241-244). The port has no HINSTANCE, so it answers with the
	// smallest number that passes the test.
	constexpr int kShellLaunched = npp::kShellExecuteSuccessAbove + 1;

	// NSTask does not keep the child alive on the port's behalf — the running
	// tasks are held here until they exit (removed on the main queue, the only
	// thread that touches the array).
	NSMutableArray *runningTasks()
	{
		static NSMutableArray *tasks = nil;
		static dispatch_once_t once;
		dispatch_once(&once, ^{ tasks = [NSMutableArray array]; });
		return tasks;
	}

	// The directory the child runs in. The reference hands cwd2Exec straight to
	// ShellExecute, whose "." is the parent's own working directory; NSTask's
	// cwd must be absolute, so a relative answer is resolved against the same.
	NSString *absoluteCwd(NSString *cwd)
	{
		if (cwd.length == 0)
			cwd = @".";
		if ([cwd hasPrefix:@"/"])
			return [cwd stringByStandardizingPath];
		// "." and ".." are folded away (the reference's ShellExecute hands the
		// string to CreateProcess, which resolves them the same way).
		return [[NSFileManager defaultManager].currentDirectoryPath
			 stringByAppendingPathComponent:cwd].stringByStandardizingPath;
	}

	// The $PATH half of the bare-name case (Windows searches %PATH% the same
	// way, and the Run dialog's documentation uses "cmd" style entries).
	NSString *searchPathFor(NSString *name)
	{
		if (name.length == 0 || [name rangeOfString:@"/"].location != NSNotFound)
			return nil;

		const char *pathEnv = ::getenv("PATH");
		NSString *pathList = (pathEnv != nullptr) ? [NSString stringWithUTF8String:pathEnv] : nil;
		if (pathList.length == 0)
			pathList = @"/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin";

		NSFileManager *fm = [NSFileManager defaultManager];
		for (NSString *dir in [pathList componentsSeparatedByString:@":"])
		{
			if (dir.length == 0)
				continue;
			NSString *candidate = [dir stringByAppendingPathComponent:name];
			if ([fm isExecutableFileAtPath:candidate])
				return candidate;
		}
		return nil;
	}

	// The NSTask path: an existing executable, or a name $PATH resolves to one.
	// args is the child's command line, split with the CommandLineToArgvW rules
	// its C runtime would have used (NppRunCommand.h).
	int launchExecutable(NSString *executable, NSString *args, NSString *cwd)
	{
		NSTask *task = [[NSTask alloc] init];

		NSMutableArray<NSString *> *argv = [NSMutableArray array];
		for (const std::wstring &a : npp::commandLineToArgv(WFromNSString(args)))
		{
			if (a.empty())
			{
				[argv addObject:@""];
				continue;
			}
			NSData *d = [NSData dataWithBytes:a.c_str() length:a.size() * sizeof(wchar_t)];
			NSString *s = [[NSString alloc] initWithData:d encoding:NSUTF32LittleEndianStringEncoding];
			[argv addObject:s ?: @""];
		}
		if (argv.count)
			task.arguments = argv;
		task.executableURL = [NSURL fileURLWithPath:executable];
		task.currentDirectoryURL = [NSURL fileURLWithPath:absoluteCwd(cwd) isDirectory:YES];

		@try
		{
			[task launch];
		}
		@catch (NSException *exception)
		{
			// NSTask reports a missing file and a non-runnable file the same
			// way; the reference's answer for an unresolvable command is the
			// one the live app gives (31, "General failure.").
			return npp::SE_ERR_NOASSOC;
		}

		[runningTasks() addObject:task];
		task.terminationHandler = ^(NSTask *finished) {
			dispatch_async(dispatch_get_main_queue(), ^{
				[runningTasks() removeObject:finished];
			});
		};

		return kShellLaunched;
	}

	// The LaunchServices path (a document, a bundle, a folder, a URL).
	int openWithLaunchServices(NSURL *url)
	{
		return [[NSWorkspace sharedWorkspace] openURL:url] ? kShellLaunched
		                                                   : npp::SE_ERR_NOASSOC;
	}
}

namespace npp
{
	int NppMacShellProvider::openWith(const wchar_t *cmd, const wchar_t *args,
	                                  const wchar_t *cwd) const
	{
		NSString *cmdStr = NSStringFromW(cmd);
		if (cmdStr.length == 0)
			return SE_ERR_BADFORMAT;	// the reference's empty-command answer

		NSString *argsStr = NSStringFromW(args);
		NSString *cwdStr = NSStringFromW(cwd);

		// A URL (the reference's own "open http://…" case) goes to the
		// registered handler before any filesystem reasoning.
		if ([cmdStr rangeOfString:@"://"].location != NSNotFound)
		{
			NSURL *url = [NSURL URLWithString:cmdStr];
			if (url != nil && url.scheme.length > 0)
				return openWithLaunchServices(url);
		}

		// A leading ~ is already the home directory by now (the Tier-3
		// expander runs first), so the target is either absolute or relative
		// to the child's directory — exactly the reference's resolution too.
		NSFileManager *fm = [NSFileManager defaultManager];
		NSString *target = [cmdStr hasPrefix:@"/"] ? cmdStr
			: [absoluteCwd(cwdStr) stringByAppendingPathComponent:cmdStr];
		target = [target stringByStandardizingPath];

		if ([fm fileExistsAtPath:target])
		{
			BOOL isDir = NO;
			[fm fileExistsAtPath:target isDirectory:&isDir];
			if (isDir || [[target pathExtension] caseInsensitiveCompare:@"app"] == NSOrderedSame)
				return openWithLaunchServices([NSURL fileURLWithPath:target]);

			if ([fm isExecutableFileAtPath:target])
				return launchExecutable(target, argsStr, cwdStr);

			// An existing but non-runnable file: its associated application,
			// which is what ShellExecute's "open" verb does with a document.
			return openWithLaunchServices([NSURL fileURLWithPath:target]);
		}

		// Nothing at that path. A bare name may still be a command.
		if (NSString *found = searchPathFor(target))
			return launchExecutable(found, argsStr, cwdStr);

		return SE_ERR_NOASSOC;
	}

} // namespace npp
