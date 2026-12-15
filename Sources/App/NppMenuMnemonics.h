// NppMenuMnemonics.h — GENERATED, do not edit (regenerate:
//   python3 tools/gen_menu_mnemonics.py [path-to-notepad-plus-plus-reference])
//
// Access-key (mnemonic) positions for the owner-drawn menu chrome, extracted
// from the authoritative Windows resources: Notepad_plus.rc IDR_M30_MENU +
// menuCmdID.h (reference @ 289282a6e). Titles are that resource's text with the
// product-name rule applied (tools/product_name.py), which is what keys the
// popup table below to the titles this product actually displays.
//
// The port stores menu titles with the Win32 '&' markers stripped (the same
// labels Win32 itself displays), so the underline index arrives out-of-band:
//   * items with a command id (`_addItemTo`): keyed by IDM_ value;
//   * POPUP holders (no id in the .rc): keyed by the displayed title;
//   * the 13 menu-bar titles: nppMenuBarMnemonicIndices(), rc POPUP order.
// Indices are UTF-16 code-unit positions inside the displayed label; -1 =
// no mnemonic (Windows draws no underline).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include <map>
#include <string>
#include <unordered_map>

// cmdID -> mnemonic index (IDR_M30_MENU MENUITEMs).
static inline const std::unordered_map<int, int>& nppMnemonicByCmd()
{
	static const std::unordered_map<int, int> m = {
		{ 1001, 8 },
		{ 10001, 0 },
		{ 10002, 0 },
		{ 10003, 2 },
		{ 10004, 0 },
		{ 11001, 0 },
		{ 41001, 0 },
		{ 41002, 0 },
		{ 41003, 0 },
		{ 41004, 4 },
		{ 41006, 0 },
		{ 41007, 2 },
		{ 41008, 5 },
		{ 41010, 0 },
		{ 41011, 1 },
		{ 41012, 9 },
		{ 41013, 9 },
		{ 41014, 2 },
		{ 41015, 10 },
		{ 41016, 16 },
		{ 41017, 0 },
		{ 41022, 15 },
		{ 41023, 8 },
		{ 42001, 2 },
		{ 42002, 0 },
		{ 42003, 0 },
		{ 42004, 0 },
		{ 42005, 0 },
		{ 42006, 0 },
		{ 42007, 0 },
		{ 42016, 0 },
		{ 42017, 0 },
		{ 42018, 8 },
		{ 42019, 1 },
		{ 42020, 10 },
		{ 42021, 0 },
		{ 42025, 0 },
		{ 42026, 1 },
		{ 42027, 2 },
		{ 42032, 0 },
		{ 42034, 5 },
		{ 42051, 10 },
		{ 42052, 10 },
		{ 42067, 0 },
		{ 42069, 0 },
		{ 42071, 0 },
		{ 42072, 0 },
		{ 42106, 0 },
		{ 43001, 0 },
		{ 43002, 5 },
		{ 43003, 0 },
		{ 43004, 0 },
		{ 43009, 6 },
		{ 43010, 5 },
		{ 43011, 0 },
		{ 43013, 10 },
		{ 43014, 6 },
		{ 43015, 6 },
		{ 43045, 15 },
		{ 43046, 17 },
		{ 43047, 21 },
		{ 43048, 0 },
		{ 43049, 0 },
		{ 43052, 23 },
		{ 43053, 18 },
		{ 43054, 3 },
		{ 44009, 0 },
		{ 44011, 1 },
		{ 44022, 0 },
		{ 44023, 5 },
		{ 44024, 5 },
		{ 44027, 0 },
		{ 44032, 2 },
		{ 44033, 0 },
		{ 44034, 10 },
		{ 44035, 2 },
		{ 44036, 3 },
		{ 44042, 0 },
		{ 44049, 0 },
		{ 44070, 1 },
		{ 44072, 9 },
		{ 44080, 0 },
		{ 44081, 14 },
		{ 44082, 14 },
		{ 44083, 14 },
		{ 44084, 9 },
		{ 44085, 13 },
		{ 44097, 6 },
		{ 44100, 0 },
		{ 44101, 0 },
		{ 44102, 0 },
		{ 44103, 0 },
		{ 49000, 0 },
	};
	return m;
}

// Displayed POPUP label -> mnemonic index (POPUPs carry no command id).
static inline const std::map<std::string, int>& nppMnemonicByPopupTitle()
{
	static const std::map<std::string, int> m = {
		{ "?", 0 },
		{ "Auto-Completion", 0 },
		{ "Blank Operations", 0 },
		{ "Bookmark", 0 },
		{ "Close Multiple Documents", 6 },
		{ "Comment/Uncomment", 2 },
		{ "Convert Case to", 3 },
		{ "Copy Styled Text", 0 },
		{ "Copy to Clipboard", 3 },
		{ "EOL Conversion", 0 },
		{ "Edit", 0 },
		{ "Encoding", 1 },
		{ "File", 0 },
		{ "Indent", 0 },
		{ "Jump Down", 5 },
		{ "Jump Up", 0 },
		{ "Language", 0 },
		{ "Line Operations", 0 },
		{ "Macro", 0 },
		{ "Move/Clone Current Document", 0 },
		{ "On Selection", 0 },
		{ "Open Containing Folder", 16 },
		{ "Paste Special", 0 },
		{ "Plugins", 0 },
		{ "Project Panels", 3 },
		{ "Read-Only in Textoryx", 5 },
		{ "Run", 0 },
		{ "Search", 0 },
		{ "Settings", 2 },
		{ "Show Symbol", 6 },
		{ "Style All Occurrences of Token", 6 },
		{ "Style One Token", 6 },
		{ "Tab", 2 },
		{ "Tools", 1 },
		{ "View", 0 },
		{ "View Current File in", 0 },
		{ "Window", 0 },
		{ "Zoom", 0 },
	};
	return m;
}

// -1 when there is no mnemonic.
static inline int nppMenuMnemonicIndexForCmd(NSInteger cmdID)
{
	const auto& m = nppMnemonicByCmd();
	const auto it = m.find(static_cast<int>(cmdID));
	return it == m.end() ? -1 : it->second;
}

static inline NSInteger nppMenuMnemonicIndexForPopupTitle(NSString *title)
{
	const auto& m = nppMnemonicByPopupTitle();
	const auto it = m.find(title ? std::string(title.UTF8String ? title.UTF8String : "") : std::string());
	return it == m.end() ? -1 : it->second;
}

// The 13 top-level menu-bar titles, IDR_M30_MENU POPUP order
// (File Edit Search View Encoding Language Settings Tools Macro Run
//  Plugins Window ?).
static inline NSArray<NSNumber *> *nppMenuBarMnemonicIndices(void)
{
	static NSArray *a = nil;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		const int v[] = { 0, 0, 0, 0, 1, 0, 2, 1, 0, 0, 0, 0, 0 };
		NSMutableArray *t = [NSMutableArray arrayWithCapacity:13];
		for (size_t i = 0; i < sizeof(v) / sizeof(v[0]); ++i)
			[t addObject:@(v[i])];
		a = [t copy];
	});
	return a;
}
