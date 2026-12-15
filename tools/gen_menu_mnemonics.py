#!/usr/bin/env python3
"""Generate Sources/App/NppMenuMnemonics.h from the reference Windows resources.

The port strips the Win32 '&' mnemonics from every menu title (the labels the
dispatcher builds are 1:1 with the .rc labels minus the mnemonic marker), so
the owner-drawn menu chrome needs the access-key positions out-of-band. This
script parses the authoritative source — the IDR_M30_MENU block of
PowerEditor/src/Notepad_plus.rc, with the IDM_ constants resolved through
PowerEditor/src/menuCmdID.h — and emits a header-only lookup table.

The labels are written through `tools/product_name.py` first, so the table is
keyed by the titles the port actually displays: the reference's
`POPUP "Read-&Only in Notepad++"` is the row the port shows as "Read-Only in
Textoryx", and a regenerated table that still said `Notepad++` would answer -1
for that popup's access key. The rename happens before the index is computed, so
the position is counted inside the label the user sees, which is the only label
the renderer underlines.

Windows mnemonic rule implemented here (menu resource semantics):
  * the first '&' not followed by another '&' selects the following character
    as the mnemonic; '&&' renders a literal '&';
  * the emitted index is the UTF-16 code-unit index of the mnemonic character
    inside the *displayed* (marker-stripped) label, i.e. what the renderer
    underlines.

Usage: python3 tools/gen_menu_mnemonics.py [path-to-reference-repo]
"""

import os
import re
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import product_name

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
REF = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(REPO), "notepad-plus-plus")

RC = os.path.join(REF, "PowerEditor", "src", "Notepad_plus.rc")
CMDID = os.path.join(REF, "PowerEditor", "src", "menuCmdID.h")
OUT = os.path.join(REPO, "Sources", "App", "NppMenuMnemonics.h")


def resolve_cmdids():
    """Compile a tiny C++ dumper that #includes menuCmdID.h and prints every
    IDM_/IDR_ constant it defines (the header is pure arithmetic #defines)."""
    names = re.findall(r"^\s*#\s*define\s+(ID[MCR]_\w+)", open(CMDID, encoding="utf-8").read(), re.M)
    names = sorted(set(names))
    with tempfile.TemporaryDirectory() as td:
        src = os.path.join(td, "dump.cpp")
        with open(src, "w") as f:
            f.write('#include "menuCmdID.h"\n#include <cstdio>\nint main() {\n')
            for n in names:
                f.write('  printf("%%s %%d\\n", "%s", (int)(%s));\n' % (n, n))
            f.write("  return 0;\n}\n")
        exe = os.path.join(td, "dump")
        subprocess.run(["clang++", "-std=c++17", "-I", os.path.dirname(CMDID), src, "-o", exe],
                       check=True, capture_output=True)
        out = subprocess.run([exe], check=True, capture_output=True, text=True).stdout
    return {k: int(v) for k, v in (line.split() for line in out.splitlines())}


def parse_label(raw):
    """Return (displayed, mnemonic_index_or_None) for one .rc quoted label.
    `raw` is the label text between the quotes (escapes already resolved).
    Windows rule: the first '&' not followed by '&' marks the next character
    as the mnemonic (the marker itself is not displayed); '&&' is a literal
    '&'. The index counts UTF-16 code units inside the displayed label."""
    displayed = []
    units = 0  # UTF-16 code units emitted so far
    idx = None
    i = 0
    while i < len(raw):
        c = raw[i]
        if c == "&":
            if i + 1 < len(raw) and raw[i + 1] == "&":
                displayed.append("&")
                units += 1
                i += 2
                continue
            if i + 1 < len(raw):
                if idx is None:
                    idx = units
                displayed.append(raw[i + 1])
                units += 1 if ord(raw[i + 1]) <= 0xFFFF else 2
                i += 2
                continue
            i += 1
            continue
        displayed.append(c)
        units += 1 if ord(c) <= 0xFFFF else 2
        i += 1
    return "".join(displayed), idx


def rc_label(raw):
    """One .rc quoted label -> the label this product displays.

    The reference's text, with the product-name rule applied. Done before
    `parse_label`, because the access-key index has to be counted in the label
    the port renders, not in the one Windows renders.
    """
    return product_name.rename(raw)[0]


def strip_quotes(s):
    """Unescape an already quote-stripped .rc label."""
    return s.strip().replace('\\"', '"').replace("\\n", "\n").replace("\\t", "\t")


def main():
    ids = resolve_cmdids()
    lines = open(RC, encoding="utf-8").read().splitlines()

    # Locate the IDR_M30_MENU MENU block (the main menu bar resource).
    start = next(i for i, l in enumerate(lines) if l.startswith("IDR_M30_MENU"))
    depth = 0
    body = []
    for l in lines[start + 1:]:
        s = l.strip()
        if s == "BEGIN":
            depth += 1
            continue
        if s == "END":
            depth -= 1
            if depth == 0:
                break
        body.append((s, depth))

    by_cmd = {}          # cmdID -> mnemonic index (displayed-label, UTF-16 units)
    by_popup = {}        # displayed POPUP label -> mnemonic index (title-keyed: POPUPs have no id)
    top_level = []       # top-level POPUP mnemonic indices, in order (the 13 menu-bar titles)
    warnings = []

    for s, depth in body:
        m = re.match(r'POPUP\s+"((?:[^"\\]|\\.)*)"', s)
        if m:
            disp, idx = parse_label(rc_label(strip_quotes(m.group(1))))
            if idx is not None:
                if disp in by_popup and by_popup[disp] != idx:
                    warnings.append("POPUP '%s' mnemonic conflict %d/%d" % (disp, by_popup[disp], idx))
                by_popup[disp] = idx
            if depth == 1:
                # The .rc carries TWO "&Language" POPUPs (flat + grouped);
                # Notepad_plus::init removes one at startup (RemoveMenu,
                # Notepad_plus.cpp:282) — keep the first, like the runtime.
                # The "▼" right shortcut is not a menu-bar title.
                if disp == "▼":
                    continue
                if disp in [t[0] for t in top_level]:
                    continue
                top_level.append((disp, idx if idx is not None else -1))
            continue
        if s.startswith("MENUITEM SEPARATOR"):
            continue
        m = re.match(r'MENUITEM\s+"((?:[^"\\]|\\.)*)"\s*,\s*(\w+)', s)
        if m:
            disp, idx = parse_label(rc_label(strip_quotes(m.group(1))))
            name = m.group(2)
            if name not in ids:
                warnings.append("no cmdID for %s ('%s')" % (name, disp))
                continue
            if idx is None:
                continue
            if name == "IDM_FILE_NEW" and disp == "＋":   # right shortcut, glyph label
                continue
            if name == "IDM_FILE_CLOSE" and disp == "✕":
                continue
            if by_cmd.get(ids[name], idx) != idx:
                warnings.append("cmd %s (%s) mnemonic conflict %d/%d" % (name, disp, by_cmd[ids[name]], idx))
            by_cmd[ids[name]] = idx

    sha = subprocess.run(["git", "-C", REF, "rev-parse", "--short", "HEAD"],
                         capture_output=True, text=True).stdout.strip()

    with open(OUT, "w", encoding="utf-8") as f:
        f.write("""// NppMenuMnemonics.h — GENERATED, do not edit (regenerate:
//   python3 tools/gen_menu_mnemonics.py [path-to-notepad-plus-plus-reference])
//
// Access-key (mnemonic) positions for the owner-drawn menu chrome, extracted
// from the authoritative Windows resources: Notepad_plus.rc IDR_M30_MENU +
// menuCmdID.h (reference @ %s). Titles are that resource's text with the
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
""" % sha)
        for k in sorted(by_cmd):
            f.write("		{ %d, %d },\n" % (k, by_cmd[k]))
        f.write("""	};
	return m;
}

// Displayed POPUP label -> mnemonic index (POPUPs carry no command id).
static inline const std::map<std::string, int>& nppMnemonicByPopupTitle()
{
	static const std::map<std::string, int> m = {
""")
        for k in sorted(by_popup):
            f.write("		{ \"%s\", %d },\n" % (k.replace('\\', '\\\\').replace('"', '\\"').replace('\t', '\\t'), by_popup[k]))
        f.write("""	};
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
		const int v[] = { %s };
		NSMutableArray *t = [NSMutableArray arrayWithCapacity:%d];
		for (size_t i = 0; i < sizeof(v) / sizeof(v[0]); ++i)
			[t addObject:@(v[i])];
		a = [t copy];
	});
	return a;
}
""" % (", ".join(str(t[1]) for t in top_level), len(top_level)))

    if len(top_level) != 13:
        print("ERROR: expected 13 top-level titles, got %d: %s" % (len(top_level), [t[0] for t in top_level]))
        sys.exit(1)
    print("wrote %s: %d cmd entries, %d popup entries, %d top-level (%s)" %
          (OUT, len(by_cmd), len(by_popup), len(top_level), " ".join(t[0] for t in top_level)))
    for w in warnings:
        print("warn:", w)


if __name__ == "__main__":
    main()
