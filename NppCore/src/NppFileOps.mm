// NppFileOps.mm — the ObjC++ sliver of the NppCore file layer: the one
// file operation whose native equivalent lives in Foundation instead of
// POSIX (move-to-Trash). Everything else in the core stays pure C++.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#include "NppFileStatus.h"

#include "NppCommon.h" // wstring2string

#import <Foundation/Foundation.h>

// FileManager::deleteFile backend (Buffer.cpp:1191 — SHFileOperation
// FO_DELETE | FOF_ALLOWUNDO | FOF_NOCONFIRMATION). Tier-2 mapping
// (docs/PLATFORM_MAPPING.md): Windows Recycle Bin -> Finder Trash;
// -[NSFileManager trashItemAtURL:resultingItemURL:error:] is the system
// per-volume move-to-trash (keeps the "Put Back" metadata the manual
// ~/.Trash move would lose) and never prompts, matching FOF_NOCONFIRMATION
// (Notepad++ shows its own doDeleteOrNot box before calling this —
// NppIO.cpp:2355).
bool nppTrashFile(const wchar_t* filePath)
{
	const std::string path = wstring2string(filePath);
	if (path.empty())
		return false;

	@autoreleasepool {
		NSError* error = nil;
		NSURL* resultingURL = nil;
		NSURL* url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:path.c_str()]];
		return [[NSFileManager defaultManager] trashItemAtURL:url
		                                     resultingItemURL:&resultingURL
		                                                error:&error] ? true : false;
	}
}
