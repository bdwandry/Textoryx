// home_probe.m — does a redirected HOME actually move Application Support?
//
// qa/phase97's `first-run` step launches the real application with HOME pointed at
// a temp folder, so that the first-run carry-over can be watched end to end
// without ever reaching the owner's real ~/Library. That is only safe if the
// redirect works, and the only honest way to know is to ask the same API the
// application asks. The harness runs this first and refuses to launch the app if
// the answer is not the temp folder.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

int main(void)
{
	@autoreleasepool
	{
		NSString *p = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,
		                                                  NSUserDomainMask, YES).firstObject;
		printf("%s\n", (p ?: @"").UTF8String);
	}
	return 0;
}
