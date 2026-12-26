#!/usr/bin/env python3
"""Phase 80 — the documentation, gated.

Phases 0-79 each wrote their documentation as they went, as AGENTS.md requires. That
produced 5,000 lines of phase log, 730 lines of platform map, a 350-line audit of the
Windows source, a plugin API reference, a migration guide and a generated feature
checklist — and no way to know whether any of it is still true. A document nobody can
check rots in one refactor: a `file:line` citation drifts, a link points at a file that
was renamed, a table says "six parts" after a seventh appeared, and the reader cannot
tell which sentences are still load-bearing.

So this phase's product is **the documents themselves plus the gate that keeps them
true**:

  * `docs/USER_GUIDE.md`         — how to use the port, and where everything is;
  * `docs/SHORTCUTS.md`          — every default key, Windows chord and Mac chord;
  * `docs/PLUGIN_DEVELOPMENT.md` — writing a plugin for this port, task by task;
  * `docs/PHASE_LOG.md`          — gains an index generated from the log itself.

The rule that makes a document checkable is that **the numbers and tables are never
typed**: each one lives between `<!-- BEGIN GENERATED: name -->` and
`<!-- END GENERATED: name -->` markers and is rewritten from the source that owns the
fact — the port's own accelerator table, the vendored headers, `qa/phase78`'s checklist,
the plugin loader. `guide` regenerates every block into a scratch copy and fails on any
difference, which is the same trick `qa/phase78 report` plays with
`docs/FEATURE_CHECKLIST.md`, applied to blocks inside prose instead of a whole file.

The prose between the blocks is written by a person, and the gate checks what it can of
it: that every relative link resolves, that every `file:line` citation names a file that
exists and a line inside it, that the identifier a citation names is in the file it
cites, that the plugin guide's counts match the loader, and that the phase log is
internally consistent — every row has an entry or a documented merge, every entry has a
row, and the header's progress count is what the table says.

Modes
    log      the phase log's own consistency, and the generated index
    links    every link and path a document points at resolves
    cites    every `file:line` citation resolves, and says what it claims
    guide    regenerate the generated blocks; require the committed files identical
    plugin   the plugin guide's facts against the loader, the headers and the sample
    coverage every phase, menu, settings file and document is accounted for

Usage
    python3 qa/phase80/docs.py <mode> [--report] [--write]

`--report` prints the failures without failing the exit code, which is how the modes
were tuned against 8,000 lines of existing documentation: a check that starts red is not
a check, so what the corpus legitimately means has to be read first.

Environment: NPP_REF (the reference checkout), NPP_PORT (this checkout),
NPP_QA_P78_GOLDEN (Phase 78's derived tables), NPP_QA_P80_BLESS=1 (rewrite the
generated blocks in place).
"""

import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = os.environ.get("NPP_PORT") or os.path.dirname(os.path.dirname(HERE))
REF = os.environ.get("NPP_REF", "/Users/bwandrych/Desktop/notepad-plus-plus")
P78 = os.environ.get("NPP_QA_P78_GOLDEN", os.path.join(PORT, "qa", "phase78", "golden"))
DOCS = os.path.join(PORT, "docs")
BLESS = os.environ.get("NPP_QA_P80_BLESS") == "1"

sys.path.insert(0, os.path.join(PORT, "qa", "phase78"))
import checklist as p78			# noqa: E402
sys.path.insert(0, os.path.join(PORT, "tools"))
import product_name			# noqa: E402  — the one product-name table (NppProductName.h)

# The documents that carry generated blocks, and the blocks each must carry. A block
# named here and missing from the file is a failure in both directions: the file lost a
# table, or the tool lost a generator.
BLOCKS = {
	"docs/PHASE_LOG.md": ["index"],
	"docs/USER_GUIDE.md": ["menus", "statusbar", "gaps", "files", "docs"],
	"docs/SHORTCUTS.md": ["keymap", "unbound", "scintilla"],
	"docs/PLUGIN_DEVELOPMENT.md": ["exports", "served", "notifications", "layout"],
}

# The documents whose links and citations the gate reads. AGENTS.md and README.md are
# included: they point at docs/ constantly, and a rename that leaves them stale is the
# exact rot this phase exists to catch.
PROSE = ["README.md", "AGENTS.md", "docs/USER_GUIDE.md", "docs/SHORTCUTS.md",
         "docs/PLUGIN_DEVELOPMENT.md", "docs/PHASE_LOG.md", "docs/PLATFORM_MAPPING.md",
         "docs/PORTING_MAP.md", "docs/PLUGIN_API.md", "docs/PLUGIN_MIGRATION.md",
         "docs/FEATURE_CHECKLIST.md", "docs/BUILD.md", "docs/PORTING_CONVENTIONS.md",
         # Phase 81 added a document, and a document outside this list is a document
         # nothing checks: `links` would stop resolving its paths and `cites` would stop
         # resolving its line numbers, which is exactly the rot this gate exists to catch.
         "docs/PACKAGING.md",
         # Phase 82's regression report cites files and line numbers in both trees and
         # carries six generated tables; it is checked on the same terms as the rest.
         "docs/REGRESSION.md",
         # Phase 83's two documents are the ones a stranger reads first, which is
         # exactly why they are inside the gate rather than beside it: a handover
         # nobody checks is a set of instructions somebody will follow.
         "docs/HANDOVER.md", "docs/RELEASE_NOTES.md",
         # The plugin-bridge plan (owner commission, 2026-12-25) carries the phase
         # set and the interface contract the bridge phases are judged against; a
         # plan outside this list is a plan nothing checks.
         "docs/PLUGIN_BRIDGE_PLAN.md"]

PHASE_COUNT = 111				# Phase 0 .. Phase 110. 84 was the count when the pipeline
                            # closed at Phase 83; Phases 84-87 were added on 2026-12-11
                            # to own the four open issues HANDOVER had recorded, and
                            # Phase 88 was added the same day by Phase 86, which found
                            # that the plugin surface's residue - a plugin-hosted
                            # dockable panel - was one message pair with no mechanism,
                            # not one more item on a wiring list. Phases 89 and 90 were
                            # both added after the release, by a person using it rather
                            # than by an audit: 89 on 2026-12-12, when every dialog the
                            # menu bar opened came up behind the frame, and 90 on
                            # 2026-12-13, when clicking any title left File highlighted.
                            # Neither was askable of the source - the gates asked the
                            # port what it believed about its windows and about which
                            # title was active, and both beliefs were true while the
                            # screen was wrong. Phase 91 is the same shape on a third
                            # surface, 2026-12-13 again: the launch console carried
                            # about 250 records, and no harness saw them because the
                            # two largest families are os_log-only and every harness
                            # reads stderr. Askable of the bundle, in the end - a
                            # missing Assets.car, two cursors that were never shipped,
                            # and a modifier bit an NSMenuItem cannot hold - but only
                            # once somebody asked what the console said. Phase 92 is
                            # that report's second half, same day: the user came back
                            # with 13 lines, and the finding was that os_log records
                            # reach a process's stderr only while a debugger is
                            # attached, so every harness to date had read a console
                            # that does not exist when you launch the way Xcode does -
                            # 4 lines directly, 13 under a debugger, same binary. One
                            # family of 9 was ours (Xcode's debug-dylib injection: two
                            # dylibs in Contents/MacOS that were not the port's code)
                            # and is gone; the other 9 are linkd refusing an unsigned
                            # bundle and are now pinned to the bundle's TeamIdentifier
                            # rather than argued about. Phase 93 is the same shape on a
                            # fourth surface, hours later: File then Open killed the app,
                            # and no gate could have seen it because every harness that
                            # had ever driven a menu used the keyboard - and the keyboard
                            # route does not reproduce this defect. A hover is what queues
                            # the repaint the popup's teardown then empties, so the gate
                            # posts a real click and was validated by putting the crash
                            # back rather than by trusting its own first green run.
                            # Phase 102 is the same shape from the owner's side of the
                            # screen, 2026-12-23: highlight a name, ask About, and the
                            # quote should type itself into a new tab the way Windows
                            # types it - and the whole ghost-typing mechanism (the table,
                            # the lookup, the player, the troll, the IDM_ABOUT road, the
                            # -qn/-qt/-qf/-qSpeed boot roads) was absent and the ledger
                            # said so. It is ported now, and the row that said "no
                            # counterpart" lost the egg - and, on the same reading, the
                            # -systemtray flag Phase 70's tray already answers.
                             # Phase 109 (2026-12-26) is the first phase of the owner's
                             # plugin-commission feature: the mirror-host prototype
                             # carrying three real PE plugins against the native
                             # document, with the go/no-go measurement and the walls it
                             # found recorded in qa/phase109 and PHASE_LOG.

# How many citations may name nothing in the file they cite. Every one of them is printed
# for a human to read, because a sentence that compares two products can cite either side:
# the phase log says "the reference's `Foo`, ported as `bar` (`file.cpp:120`)", and `bar`
# is not in `file.cpp` — the sentence is right and the checker is out of its depth. The
# number below is the count measured when this gate was written (167 of 753 claims before
# the three new documents, 174 of 1,140 after them) plus a margin; it exists to catch the
# mass case — a rename or a file move that left the documents pointing at the old place.
# Raise it only by reading the notes, never to mute a real drift.
PROVE_FLOOR = 180
# The notes printed per run. The rest are counted, and `--all` prints them all.
NOTES_SHOWN = 20


_CACHE = {}


def read(path):
	"""A file's text, cached: the corpus cites the same big files thousands of times."""
	if path not in _CACHE:
		with open(path, encoding="utf-8", errors="replace") as f:
			_CACHE[path] = f.read()
	return _CACHE[path]


def lines_of(path):
	return read(path).split("\n")


# ---------------------------------------------------------------------------
# the generated-block engine
# ---------------------------------------------------------------------------

BEGIN = "<!-- BEGIN GENERATED: %s -->"
END = "<!-- END GENERATED: %s -->"
# The line the engine writes directly under the opening marker, so a reader who finds a
# table they did not expect can see in one line who writes it and what to run.
NOTICE = ("<!-- generated by qa/phase80/docs.py %s — do not edit this block; "
          "run `python3 qa/phase80/docs.py guide --write` -->")


def block(name, body):
	"""The whole block, markers and notice included, ending with a newline."""
	return (BEGIN % name + "\n" + (NOTICE % name) + "\n" + body.rstrip("\n") + "\n"
	        + END % name + "\n")


def replace_block(text, name, body):
	"""`text` with the named block replaced by `body`, or appended if absent."""
	b, e = BEGIN % name, END % name
	i = text.find(b)
	if i < 0:
		return text.rstrip("\n") + "\n\n" + block(name, body)
	j = text.find(e, i)
	if j < 0:
		raise ValueError("block %s opens at %d but never closes" % (name, i))
	return text[:i] + block(name, body) + text[j + len(e) + 1:]


# ---------------------------------------------------------------------------
# the keyboard tables — the port's own rendering, not a re-typing of it
# ---------------------------------------------------------------------------
#
# Three sources, none of them typed:
#
#   * `NppCommandDispatcher.mm`'s `kAccels[]` — the port's own statement of how a
#     winKeyDefs row renders in Cocoa terms (`Ctrl→⌘, Alt→⌥, Shift→⇧`, with the
#     documented exceptions), each row carrying its `Parameters.cpp:NNN` citation;
#   * `NppShortcutDefs.h`'s `winKeyDefs[]` / `scintKeyDefs[]` — the shipped defaults
#     themselves, parsed by `qa/phase78`'s parser (one implementation per fact);
#   * `qa/phase78/golden/checklist.tsv` — the label and menu path of every command,
#     Phase 78's join of the reference's menu resource with the port's live menu tree, so
#     a key row says where the command actually is.
#
# A key's *name* comes from the port's `namedKeyArray` (copied verbatim from
# `shortcut.cpp:30-222`), which is the table `getKeyStrFromVal` uses — so the guide spells
# a key exactly as the Shortcut Editor's own grid does.

DISPATCHER = os.path.join(PORT, "Sources", "App", "NppCommandDispatcher.mm")
KEYDEFS = os.path.join(PORT, "NppCore", "include", "NppShortcutDefs.h")
SHORTCUT_CPP = os.path.join(PORT, "NppCore", "src", "NppShortcut.cpp")
CHECKLIST = os.path.join(P78, "checklist.tsv")

MODS = [("NSEventModifierFlagCommand", "⌘"),
        ("NSEventModifierFlagOption", "⌥"),
        ("NSEventModifierFlagControl", "⌃"),
        ("NSEventModifierFlagShift", "⇧"),
        ("NSEventModifierFlagFunction", "")]

# The order macOS prints them in, which is not the order the flags are declared.
MOD_ORDER = ["⌃", "⌥", "⇧", "⌘"]

# The Cocoa function-key glyphs. `kAccels` writes a special key as the character AppKit's
# `charactersIgnoringModifiers` answers for it — the `NSFunctionKey.h` constants — so the
# guide spells them the way the Shortcut Editor's grid does rather than as code points.
COCOA_KEYS = {
	"\\uF700": "↑", "\\uF701": "↓", "\\uF702": "←", "\\uF703": "→",
	"\\uF704": "F1", "\\uF705": "F2", "\\uF706": "F3", "\\uF707": "F4",
	"\\uF708": "F5", "\\uF709": "F6", "\\uF70A": "F7", "\\uF70B": "F8",
	"\\uF70C": "F9", "\\uF70D": "F10", "\\uF70E": "F11", "\\uF70F": "F12",
	"\\uF729": "End", "\\uF72C": "PgUp", "\\uF72D": "PgDn", "\\uF72F": "Home",
	"\\uF728": "Del", "\\uF72B": "Del→", "\\uF730": "Help",
}


def parse_named_keys():
	"""`namedKeyArray` — VK token -> the name `getKeyStrFromVal` answers."""
	out = {}
	for m in re.finditer(r'\{\s*"((?:[^"\\]|\\.)*)"\s*,\s*(VK_[A-Z0-9_]+)\s*\}',
	                     read(SHORTCUT_CPP)):
		out.setdefault(m.group(2), m.group(1))
	return out


def key_name(vk, named):
	"""The display name for a VK token, from the port's own table."""
	if vk in named:
		return named[vk]
	m = re.match(r"VK_([A-Z])$", vk)
	if m:
		return m.group(1)
	m = re.match(r"VK_([A-Z])\d$", vk)
	if m:
		return m.group(1) + vk[-1]
	m = re.match(r"VK_(F\d+)$", vk)
	if m:
		return m.group(1)
	return vk[3:] if vk.startswith("VK_") else vk


def mac_chord(chars, flags):
	"""The Cocoa chord as the menu prints it: modifiers in macOS order, then the key."""
	out = []
	for tok, sym in MODS:
		if sym and re.search(r"\b" + tok + r"\b", flags):
			out.append(sym)
	# ⌃⌥⇧⌘ — the order the system uses, whatever order the flags were ORed in.
	ordered = [m for m in MOD_ORDER if m in out]
	key = COCOA_KEYS.get(chars, chars)
	if len(key) == 1:
		key = key.upper()
	return "".join(ordered) + key


def win_chord(vk, ctrl, alt, shift, named):
	"""The Windows chord as the reference's table spells it."""
	if vk in ("VK_NULL", "0", "NULL", ""):
		return ""
	parts = []
	if ctrl == "true":
		parts.append("Ctrl")
	if alt == "true":
		parts.append("Alt")
	if shift == "true":
		parts.append("Shift")
	parts.append(key_name(vk, named))
	return "+".join(parts)


def win_key_chord(vk, ctrl, alt, shift):
	"""The standing rule — Ctrl→⌘, Alt→⌥, Shift→⇧ — for a row `kAccels` does not render.

	The exceptions to this rule live in `kAccels[]` and are shown by the main table, so
	this function is only used for the Scintilla rows, which have no Cocoa rendering of
	their own: they are handed to Scintilla, which reads the modifier state.
	"""
	if vk in ("VK_NULL", "0", "NULL", ""):
		return ""
	out = []
	if ctrl == "true":
		out.append("⌘")
	if alt == "true":
		out.append("⌥")
	if shift == "true":
		out.append("⇧")
	ordered = [m for m in MOD_ORDER if m in out]
	key = key_name(vk, {})
	if key in COCOA_KEYS.values():
		pass
	elif len(key) == 1:
		key = key.upper()
	return "".join(ordered) + key


def parse_accel_table():
	"""`kAccels[]` — [(cmd, vk, chars, flags, citation)] in source order."""
	lines = read(DISPATCHER).split("\n")
	start = next(i for i, l in enumerate(lines) if "const NppAccel kAccels[] = {" in l)
	rows = []
	# The table ends at its own closing brace, which is indented. Searching for a
	# column-0 "};" instead runs straight through the next three tables in the file and
	# picks up their rows — the wrong answer with a shape close enough to look right.
	for line in lines[start + 1:]:
		if line.strip() == "};":
			break
		s = line.strip()
		if not re.match(r"\{\s*(IDM_|IDC_|IDN_|NPPM_)", s):
			continue
		inner = s[s.index("{") + 1:s.rindex("}")]
		parts = p78.split_fields(inner)
		if len(parts) != 4:
			continue
		cite = ""
		c = re.search(r"//\s*:(\d+)", line)
		if c:
			cite = "Parameters.cpp:" + c.group(1)
		rows.append((parts[0].strip(), parts[1].strip(),
		             parts[2].strip().lstrip("@").strip('"'), parts[3].strip(), cite))
	return rows


def checklist_rows():
	"""Phase 78's derived table, as a list of column lists."""
	if not os.path.exists(CHECKLIST):
		return []
	out = []
	for line in read(CHECKLIST).split("\n")[1:]:
		if not line or line.startswith("#"):
			continue
		cols = line.split("\t")
		if len(cols) >= 9:
			out.append(cols)
	return out


def command_labels():
	"""{command id: (top-level menu, label)} — the first row the menu tree shows.

	The label is the reference's, because the checklist is the reference's feature
	surface, so it goes through the product-name rule on its way into a document: the
	key tables describe what **this** application binds, and its About row says
	`About Textoryx`. The rule keeps the five Help rows that name the upstream
	project's own pages, because there the name is the destination's.
	"""
	out = {}
	for cols in checklist_rows():
		if cols[2] != "item" or not cols[5]:
			continue
		cmd = cols[5]
		top = cols[3].split("/")[0] if "/" in cols[3] else ""
		if cmd not in out:
			out[cmd] = (top, product_name.rename(cols[4])[0])
	return out


def menu_groups():
	"""[(top-level index, name, rows)] from Phase 78's derived checklist.

	`menu` is the top-level index and `positions` the path within it, so a menu's own row
	is the one whose position has no dot and every row with the same `menu` belongs to it.
	The name is that row's label, ampersands and all, because that is what the resource
	carries. Two popups share the label `&Language` (the compact A–Z list and the normal
	one), which is why the index, not the label, is the key.
	"""
	groups = {}
	names = {}
	order = []
	for cols in checklist_rows():
		top = cols[0]
		if "." not in cols[1] and cols[2] in ("popup", "item"):
			names[top] = cols[3]
			if top not in groups:
				groups[top] = []
				order.append(top)
		if top in groups:
			groups[top].append(cols)
	return [(t, names.get(t, t), groups[t]) for t in order]


def key_rows():
	"""[(menu, label, cmd, win_chord, mac_chord, cite)] for every rendered default row."""
	named = parse_named_keys()
	win, _dis = p78.parse_key_table(KEYDEFS, "WinMenuKeyDefinition winKeyDefs[]")
	# (command, vk) -> the Windows chord. The pair, not the command: Cut, Copy and Paste
	# each have two default rows, and kAccels names the vk precisely so the two can be
	# told apart (NppCommandDispatcher.mm:163-166).
	winchords = {}
	for r in win:
		if len(r) < 5:
			continue
		winchords.setdefault((r[1].strip(), r[0].strip()),
		                     win_chord(r[0].strip(), r[2].strip(), r[3].strip(),
		                               r[4].strip(), named))
	labels = command_labels()
	out = []
	for (cmd, vk, chars, flags, cite) in parse_accel_table():
		menu, label = labels.get(cmd, ("", ""))
		out.append((menu, label, cmd, winchords.get((cmd, vk), ""),
		            mac_chord(chars, flags), cite))
	return out


def win_keyed_rows():
	"""The `winKeyDefs` rows that carry a default key, in table order.

	"Keyed" is Phase 78's word and its rule — the VK token is not `VK_NULL` — so the
	guide, `qa/phase78 keys` and the port's own suite count the same rows.
	"""
	named = parse_named_keys()
	win, dis = p78.parse_key_table(KEYDEFS, "WinMenuKeyDefinition winKeyDefs[]")
	out = []
	for r in win:
		if len(r) < 5 or r[0].strip() in ("VK_NULL", "0"):
			continue
		out.append((r[1].strip(), r[0].strip(),
		            win_chord(r[0].strip(), r[2].strip(), r[3].strip(), r[4].strip(),
		                      named)))
	return out, dis


def gen_keymap():
	rows = key_rows()
	keyed, _dis = win_keyed_rows()
	b = ["| Mac | Windows | Command | Menu |", "|---|---|---|---|"]
	for (menu, label, cmd, w, m, _cite) in rows:
		b.append("| `%s` | `%s` | %s | %s |" % (m, w or "—", label or cmd, menu or "—"))
	b.append("")
	b.append("**%d rows.** The shipped defaults are %d keyed `winKeyDefs` rows; %d of them "
             "have a Mac rendering in the port's table `kAccels[]` "
             "(`NppCommandDispatcher.mm:142`) and the other %d are listed under *Keys "
             "macOS would not let the port take*. Each row below is one row of that "
             "table, which is the port's own statement of how a shipped `winKeyDefs` "
             "default appears in Cocoa terms; the Windows column is that row as "
             "`NppShortcutDefs.h` writes it, and the Command and Menu columns come from "
             "Phase 78's join of the reference's menu resource with the port's live menu "
             "tree. A row is a *default*: the Shortcut Editor can rebind any of them, and "
             "`shortcuts.xml` stores only the rows you changed. The Mac column is the "
             "chord **as printed** — the glyphs macOS itself uses, in the order it uses "
             "them." % (len(rows), len(keyed), len(rows), len(keyed) - len(rows)))
	return "\n".join(b) + "\n"


# The reasons the guide gives for a Windows default that has no Mac key, keyed by the
# command the row belongs to. The rows themselves are derived — the keyed `winKeyDefs`
# rows less `kAccels[]` — so a row that gains a binding disappears from the table on its
# own, and a row that loses one appears with its reason.
UNBOUND = {
	"IDM_FILE_EXIT": ("Windows' `Alt+F4` has no Cocoa counterpart: the app menu's **⌘Q** "
	                  "is macOS' Quit, and that is the port's exit (`kAccels` says so at "
	                  "`NppCommandDispatcher.mm:153-154`); **Exit** is still on the File "
	                  "menu"),
	"IDM_FILE_RESTORELASTCLOSEDFILE":
		("`Ctrl+Shift+T` would render as ⌘⇧T, a chord browsers have taken; the command is "
		 "the File menu's **Restore Recent Closed File**, inserted at runtime "
		 "(`NppCommandDispatcher.mm:7907`)"),
	"IDM_EDIT_BLOCK_COMMENT":
		("`Ctrl+Q` would render as ⌘Q, which is macOS' Quit; the toggle is on the Edit "
		 "menu, and the Shortcut Editor can bind it"),
	"IDM_SEARCH_REPLACE":
		("`Ctrl+H` would render as ⌘H, which is macOS' Hide; **Replace…** is on the Search "
		 "menu, and Find's own **Replace** control reaches it too"),
	"IDM_SEARCH_MARK":
		("`Ctrl+M` would render as ⌘M, which is macOS' Minimise; **Mark…** is on the "
		 "Search menu"),
	"IDC_EDIT_TOGGLEMACRORECORDING":
		("`Ctrl+Shift+R` would render as ⌘⇧R; recording is on the Macro menu. This `IDC_*` "
		 "row is one of the three ids the reference keeps in `resource.h` rather than "
		 "`menuCmdID.h`"),
	"IDM_MACRO_PLAYBACKRECORDEDMACRO":
		("`Ctrl+Shift+P` would render as ⌘⇧P; playback is on the Macro menu"),
	"IDM_EDIT_COPY":
		("Windows' second Copy row is `Ctrl+Ins`, and a Mac keyboard has no Insert key "
		 "(`kAccels` says the same at `NppCommandDispatcher.mm:165`); **⌘C** is the bound "
		 "row"),
	"IDM_EDIT_PASTE":
		("Windows' second Paste row is `Shift+Ins` — no Insert key "
		 "(`NppCommandDispatcher.mm:166`); **⌘V** is the bound row"),
}

# The two commands the menu resource does not list as static rows, so Phase 78's join has
# no label for them: one is inserted at runtime, the other exists only in the key table.
UNBOUND_LABEL = {
	"IDM_FILE_RESTORELASTCLOSEDFILE": ("File", "Restore Recent Closed File"),
	"IDC_EDIT_TOGGLEMACRORECORDING": ("Macro", "Toggle macro recording"),
}


def gen_unbound():
	"""The keyed `winKeyDefs` rows that have no Mac rendering."""
	bound = set((cmd, vk) for (cmd, vk, _c, _f, _cite) in parse_accel_table())
	keyed, _dis = win_keyed_rows()
	labels = command_labels()
	rows = []
	for (cmd, vk, chord) in keyed:
		if (cmd, vk) in bound:
			continue
		menu, label = labels.get(cmd, ("", ""))
		if not label and cmd in UNBOUND_LABEL:
			menu, label = UNBOUND_LABEL[cmd]
		rows.append((cmd, chord, menu, label))
	b = ["| Windows chord | Command | Why there is no Mac key |", "|---|---|---|"]
	for (cmd, chord, menu, label) in rows:
		why = UNBOUND.get(cmd, "*(no reason written — `docs.py guide` fails)*")
		b.append("| `%s` | %s (%s) | %s |" % (chord, label or cmd, menu or "—", why))
	missing = [c for (c, _x, _m, _l) in rows if c not in UNBOUND]
	b.append("")
	b.append("**%d rows**, derived rather than typed: every keyed `winKeyDefs` row (%d of "
	         "them, by Phase 78's rule that a row is keyed when its VK token is not "
	         "`VK_NULL`) with no row in `kAccels[]` (%d rows). %d + %d = %d. The comment "
	         "above that table (`NppCommandDispatcher.mm:128-137`) names the same set for "
	         "the same reasons, and this is what makes it stay true: bind one of these and "
	         "the row disappears on the next regeneration, drop one and it reappears. The "
	         "command works meanwhile either way — it is on its menu, and the Shortcut "
	         "Editor can bind it."
	         % (len(rows), len(keyed), len(bound), len(rows), len(bound), len(keyed)))
	if missing:
		b.append("")
		b.append("**Missing a reason for: %s.**" % ", ".join("`%s`" % m for m in missing))
	return "\n".join(b) + "\n"


def gen_scintilla():
	"""`scintKeyDefs` — the keys handed to Scintilla, in the table's own order."""
	named = parse_named_keys()
	rows, dis = p78.parse_key_table(KEYDEFS, "ScintillaKeyDefinition scintKeyDefs[]")
	labels = command_labels()
	b = ["| Windows chord | Mac | Scintilla message | Also a Textoryx command |",
	     "|---|---|---|---|"]
	n = 0
	for r in rows:
		# {"name", SCI_x, ctrl, alt, shift, VK_y, IDM_z}
		if len(r) < 7:
			continue
		sci = r[1].strip()
		vk = r[5].strip()
		cmd = r[6].strip()
		chord = win_chord(vk, r[2].strip(), r[3].strip(), r[4].strip(), named)
		mac = win_key_chord(vk, r[2].strip(), r[3].strip(), r[4].strip())
		bound = "—"
		if cmd and cmd not in ("NULL", "nullptr", "0"):
			menu, label = labels.get(cmd, ("", cmd))
			bound = "%s (%s)" % (label, menu) if label or menu else cmd
		b.append("| `%s` | `%s` | `%s` | %s |"
		         % (chord or "—", mac or "—", sci, bound))
		n += 1
	b.append("")
	b.append("**%d rows**, in the table's own order — the order the *Scintilla keys* tab "
	         "of the Shortcut Editor shows them, because that grid displays the table "
	         "rather than a sorted copy. %d rows are commented out in both products (the "
	         "standard `Ctrl+X`/`Ctrl+C`/`Ctrl+V` and their `Shift+Ins` twins, which the "
	         "reference leaves to the system and the port leaves to the system too). The "
	         "Mac column is the standing rule (`Ctrl→⌘, Alt→⌥, Shift→⇧`) rather than a "
	         "menu key equivalent: these rows are not menu items, they are the modifier "
	         "state Scintilla is told to look for, so the same chord works whether it "
	         "arrives as ⌘ or as ⌃ — which is what makes `Ctrl+Left` still word-wise on a "
	         "Mac. A row whose *Also a Textoryx command* column is filled is one the "
	         "reference routes through a menu command as well, so both halves agree about "
	         "what it does." % (n, dis))
	return "\n".join(b) + "\n"


# ---------------------------------------------------------------------------
# the menu, status-bar and settings-file tables
# ---------------------------------------------------------------------------

# One line per top-level menu, keyed by the menu's index in the resource and written by
# hand — but the *rows* are the data's, and a menu the data has and this table has no
# line for fails `gen_menus`, which is what keeps a menu added upstream from arriving
# here without an explanation.
MENU_WHY = {
	"0": "documents, not the application: New / Open / Save / Save a Copy, the recent "
	     "file list, the session load and save, the folder operations, and the close "
	     "family",
	"1": "the clipboard, the undo history, the selection (rectangular, stream, between "
	     "and multi-select), the case and whitespace transforms, line operations, the "
	     "comment toggles and the paste-special family",
	"2": "Find, Replace, Find Next/Previous, Find in Files, jump to matching brace, Go "
	     "To, the word-column editors and the whole mark family",
	"3": "the chrome — toolbar, status bar, tab bar, side panels, Document Map — plus "
	     "word wrap, syntax folding, zoom, post-It, full screen and the summary dialog. "
	     "The project panels (Folder as Workspace, File Explorer, the two project lists, "
	     "Document Cluster) are **View ▸ Project Panels**",
	"4": "the buffer's character set — ANSI, the UTF-8 and UTF-16 forms, and "
	     "**Character sets** with its 16 families — plus the five *Convert to* rows that "
	     "rewrite the bytes. The font is not here: it is the Style Configurator's Global "
	     "Styles, as it is in the reference",
	"5": "the **flat** language list — every language as a direct row, no letters in "
	     "between. The reference's menu resource carries this and the compact list below, "
	     "and `Notepad_plus.cpp:279-283` removes one of the two at boot: while the "
	     "`isLangMenuCompact` default is on, **this** is the one that goes, and the port "
	     "does the same",
	"6": "the **compact** language list — languages under A–Z popups, which is the one "
	     "the default shows, plus the per-language defaults, the comment and "
	     "user-defined-language entries and the file-extension association dialog",
	"7": "Preferences (24 pages, the reference's 24, in its order), the Style "
	     "Configurator, the Shortcut Mapper and the popup-context-menu editor, with the "
	     "two importers under **Settings ▸ Import**",
	"8": "the four hash dialogs — MD5, SHA-1, SHA-256 and SHA-512 — each a popup listing "
	     "the algorithms it computes for the current file or selection",
	"9": "record, play, edit and save a macro; the saved macros live in `shortcuts.xml`",
	"10": "Run… (the command box, the recorded-command history) and Validate "
	      "`shortcuts.xml`, which is the reference's own schema check for the file",
	"11": "the plugin menu: one popup per plugin, plus Plugins Admin and the "
	      "open-plugin-folder entry. The reference's resource has one row here; the rest "
	      "is what the loader adds at runtime",
	"12": "the window list, the second view (F8), move and clone operations, and the tab "
	      "locking",
	"13": "help, the online manual, the forum, Debug Info, About, and the updater rows "
	      "the reference deletes when there is no updater — the port has none, so it "
	      "deletes them too",
	"14": "`＋` — the reference's right-hand menu-bar shortcut for New (`IDM_FILE_NEW`), "
	      "shown and hidden by the same code (`Notepad_plus.cpp:874`)",
	"15": "`▼` — the drop list: the window list as a menu-bar popup (`IDM_DROPLIST_LIST`)",
	"16": "`✕` — the reference's right-hand menu-bar shortcut for Close "
	      "(`IDM_FILE_CLOSE`)",
}

# Which top-level rows are not plain parity, and how to mark them in the table. The
# reason is not repeated here: `docs/FEATURE_CHECKLIST.md` owns it, and the row links to
# it, so one sentence is written once.
MENU_MARK = {
	"variant-inactive": "not shown",
	"delta": "drawn differently",
	"refused": "not offered",
}


def gen_menus():
	"""The menu bar: one row per top-level menu, from Phase 78's derived table."""
	groups = menu_groups()
	if not groups:
		return "*(run `python3 qa/phase78/checklist.py checklist` first)*\n"
	missing = []
	b = ["| Menu | Items | Separators | Submenus | What lives here |",
	     "|---|---|---|---|---|"]
	for (top, name, rows) in groups:
		items = sum(1 for c in rows if c[2] == "item" and "." in c[1])
		seps = sum(1 for c in rows if c[2] == "sep")
		subs = sum(1 for c in rows if c[2] == "popup" and "." in c[1])
		verdict = next((c[8] for c in rows if "." not in c[1]), "parity")
		why = MENU_WHY.get(top)
		if not why:
			missing.append(name)
			why = "*(no line written — `docs.py guide` fails)*"
		if verdict in MENU_MARK:
			why = "**%s** — %s" % (MENU_MARK[verdict], why)
		b.append("| %s | %d | %d | %d | %s |"
		         % (name.replace("&", ""), items, seps, subs, why))
	if missing:
		b.append("")
		b.append("**Missing a line for: %s.**" % ", ".join("`%s`" % m for m in missing))
	b.append("")
	b.append("The counts are the port's live menu tree as Phase 78 recorded it — the same "
             "tree `docs/FEATURE_CHECKLIST.md` walks against the reference's "
             "`IDR_M30_MENU`, row for row, in order. A submenu's rows are counted in its "
             "own parent's numbers, so `Edit`'s 104 items include what the popups hold. "
             "The labels keep Windows' access letters: Windows stores the mnemonic inside "
             "the label (`GetMenuString` answers `\"Cu&t\"`), and the port displays the "
             "same label and carries the underline position out of band in "
             "`NppMenuMnemonics.h`, so the `&` you see in the resource is an underline "
             "here too, not a stray character. The counts depend on a fresh settings "
             "tree: no plugins, no saved macros, no user commands, and the document list "
             "the launch had.")
	b.append("")
	b.append("Two rows are marked, and both are the reference's own behaviour rather than "
             "a shortcut the port took: the flat **Language** list is the row "
             "`Notepad_plus.cpp:279-283` removes at boot, and `▼` builds its popup as it "
             "is opened instead of owning one. The full reason for each — and for the "
             "two updater rows — is "
             "[here](FEATURE_CHECKLIST.md#the-rows-that-are-not-plain-parity).")
	return "\n".join(b) + "\n"


STATUS_SRC = os.path.join(PORT, "Sources", "App", "NppStatusBarView.h")
# What a double-click on each part does — `NppNotification.cpp:994-1029`, ported to the
# port's `statusBarView:doubleClickedPart:`. Named here so the guide cannot drift from
# the switch it describes; a part with no line here prints a failure in the block.
STATUS_DBL = {
	"NppStatusPartDocType": "the **Language** menu at the current language",
	"NppStatusPartDocSize": "the **View ▸ Summary** command (`IDM_VIEW_SUMMARY`) — the "
	                        "command is one of the gaps listed under *What is not "
	                        "implemented yet*",
	"NppStatusPartCurPos": "**Search ▸ Go To…** (`IDM_SEARCH_GOTOLINE`)",
	"NppStatusPartEofFormat": "the **EOL Conversion** popup",
	"NppStatusPartUnicodeType": "the **Encoding** menu",
	"NppStatusPartTypingMode": "toggles **Insert / Overwrite** (`IDM_EDIT_OVRONOFF`)",
}
# The parts a right-click also opens — `NppNotification.cpp:1050-1075`.
STATUS_RCLICK = {"NppStatusPartDocType", "NppStatusPartCurPos",
                 "NppStatusPartEofFormat", "NppStatusPartUnicodeType"}


def gen_statusbar():
	"""The status-bar fields, from the enum that sizes the control."""
	text = read(STATUS_SRC)
	body = text[text.index("NppStatusPartDocType"):text.index("NppStatusPartCount")]
	rows = []
	for line in body.split("\n"):
		m = re.match(r"\s*(NppStatusPart[A-Za-z]+)\s*=\s*(\d+),?\s*//\s*(.*)$", line)
		if m:
			rows.append((int(m.group(2)), m.group(1), m.group(3).strip()))
	rows.sort()
	missing = [n for (_i, n, _w) in rows if n not in STATUS_DBL]
	b = ["| # | Field | What it shows | Double-click opens | Right-click |",
	     "|---|---|---|---|---|"]
	for (i, name, what) in rows:
		b.append("| %d | `%s` | %s | %s | %s |"
		         % (i, name.replace("NppStatusPart", ""), what,
		            STATUS_DBL.get(name, "*(no line written)*"),
		            "same" if name in STATUS_RCLICK else "—"))
	b.append("")
	b.append("**%d parts**, because `StatusBar::init(..., %d)` (`Notepad_plus.cpp:508`) "
	         "says %d, and the enum is the port's copy of that decision. The rightmost "
	         "20pt is the size grip, which is not a field and never fires a notification. "
	         "Drag the boundary between two parts to resize them; the widths are saved in "
	         "`config.xml`, like everything else about the chrome."
	         % (len(rows), len(rows), len(rows)))
	if missing:
		b.append("")
		b.append("**Missing a line for: %s.**" % ", ".join("`%s`" % m for m in missing))
	return "\n".join(b) + "\n"


PARAMS = os.path.join(PORT, "NppCore", "src", "Parameters.cpp")

# The settings tree. The *names* are not typed: they are every `.xml` literal
# `Parameters.cpp` uses, and this table is the prose that goes with each one. A name the
# code opens and this table has no line for fails `gen_files`, which is the direction
# that matters — a settings file nobody documented is how a user ends up editing the
# wrong one.
FILE_WHY = {
	"asNotepad.xml": ("Notepad-compatibility mode, kept with the reference's own trigger: "
	                  "the boot looks for the file next to the app's resources "
	                  "(`Parameters.cpp:1174-1178`, ported at "
	                  "`NppCore/src/Parameters.cpp:393-395`) and it is not there by "
	                  "default. Put it there and the port switches to the reference's "
	                  "Notepad behaviour: a new instance instead of a handoff to the "
	                  "running one, no tab bar, no session, and `/p` and `/P` become "
	                  "`-quickPrint`"),
	"config.xml": ("everything Preferences can set — the editor, word wrap, session, "
	               "backup, history, finding, printing, component, toolbar and "
	               "word-character sections. Same schema as Windows' `config.xml`"),
	"disableNppAutoUpdate.xml": ("put it next to the app's resources, the folder "
	                             "`asNotepad.xml` above uses, and the two updater menu "
	                             "rows are deleted at menu-init exactly as the reference "
	                             "deletes them (`Notepad_plus.cpp:572-581`). The port "
	                             "reads it from the same place the reference reads it "
	                             "from, which is the install folder rather than the "
	                             "settings folder"),
	"session.xml": ("what to reopen next time: the files, the active view, caret, folds, "
	                "language and read-only state — the same 35 attributes, written in the "
	                "same `writeSession` order as Windows"),
	"langs.xml": ("your lexer overrides, written next to `langs.model.xml`; delete it and "
	              "the model's defaults come back"),
	"langs.model.xml": ("the shipped lexer definitions — file extensions, comment folders, "
	                    "keyword lists. You edit `langs.xml` instead"),
	"stylers.xml": ("your global styler theme, which is what the Style Configurator "
	                "writes; delete it to return to the model"),
	"stylers.model.xml": ("the shipped styler defaults for every language"),
	"DarkModeDefault.xml": ("the dark-mode styling map the reference's `NppDarkMode` "
	                        "reads. The port reads it for the same purpose and themes its "
	                        "own chrome through `NSAppearance` instead"),
	"nativeLang.xml": ("a translation override, if you keep one"),
	"english_customizable.xml": ("the strings the reference lets a translator reword "
	                             "without touching the code — one of the language packs"),
	"userDefineLang.xml": ("your user defined languages: the UDL dialog writes it, and it "
	                       "is loaded before `session.xml`, as in the reference"),
	"shortcuts.xml": ("your own shortcuts, the macros (`<Macro>`), the user-defined "
	                  "commands (`<UserCmd>`) and the Scintilla key overrides. **Only the "
	                  "rows you changed** — the defaults are compiled in, which is why "
	                  "`docs/SHORTCUTS.md` can be generated"),
	"shortcuts.model.xml": ("the shipped model the editor diffs against to decide what is "
	                        "worth writing"),
	"tmpshortcuts.xml": ("the scratch copy the Shortcut Editor keeps while its dialog is "
	                     "open, so a cancel can throw it away"),
	"contextMenu.xml": ("the editor's right-click menu, with the two resolvers that map a "
	                    "menu entry to a command by name"),
	"contextMenu.model.xml": ("the shipped context-menu model"),
	"tabContextMenu.xml": ("the tab bar's right-click menu, if you have a custom one "
	                       "(`NppLocalization.cpp:475`, `hasCustomTabContextMenu()`)"),
	"theme.xml": ("the toolbar and menu icon set selection"),
	"indent.xml": ("per-language indent settings"),
	"docSync.xml": ("the document-synchronisation map, written by the sync feature"),
	"backupFiles.xml": ("the list of files the periodic backup has written"),
	"toolbarIcons.xml": ("your toolbar icon set choice, including the custom entries"),
	"contextColor.xml": ("the per-extension syntax-colour overrides for the file browser"),
	"langModel.xml": ("the language model, read when the model files are reimported"),
	"pluginsConfig.xml": ("per-plugin settings the plugin host keeps on a plugin's behalf"),
}

# The language packs are one row, not 96: their names are the reference's installer
# folder's, and a table that listed them would be a directory listing.
NATIVE_LANG_DIR = os.path.join(REF, "PowerEditor", "installer", "nativeLang")


def native_lang_names():
	if not os.path.isdir(NATIVE_LANG_DIR):
		return set()
	return set(fn for fn in os.listdir(NATIVE_LANG_DIR) if fn.endswith(".xml"))


def settings_files():
	"""The settings files `Parameters.cpp` opens, minus the language packs.

	First-use order, which is roughly the order the boot reads them in.
	"""
	packs = native_lang_names()
	seen = []
	have = set()
	for m in re.finditer(r'"([A-Za-z][A-Za-z0-9_.\-]*\.xml)"', read(PARAMS)):
		n = m.group(1)
		if n in have or n in packs:
			continue
		have.add(n)
		seen.append(n)
	return seen


def runtime_files():
	"""The names the *application* writes, which a document may name freely.

	`session.xml` is not a source file and never will be: it is what the application
	creates in the settings folder the first time it quits with something open. A gate
	that read such a name as a claim about the checkout would be asking the documents to
	stop describing the product. The list is not typed — it is the one the *Files and
	formats* table is built from, plus the translation packs — so the two cannot drift
	apart and a misspelt file name is still caught, because a name nobody derives is not
	on the list.
	"""
	return set(settings_files()) | native_lang_names()


RUNTIME_FILES = runtime_files()


# A command case whose body is a comment is a *deferral*: the row is in the menu because
# the reference's resource has it, the command reaches the dispatcher, and nothing answers.
# That is a legitimate state for a port in progress — but only if it is visible. These are
# the ids the switch leaves empty, and what the reference does with them.
GAP_WHY = {
	"IDM_VIEW_POSTIT": (
		"Windows shrinks the window to a sticky note that stays on top "
		"(`postItToggle`, `Notepad_plus.cpp:6300`). The row is here because the reference's "
		"resource has it; the command answers nothing"),
	"IDM_VIEW_DISTRACTIONFREE": (
		"Windows removes the chrome and splits the view (`distractionFreeToggle`, "
		"`Notepad_plus.cpp:6414`). **? ▸ Preferences ▸ Margins/Border/Edge** carries the "
		"`distractionFreeDivPart` slider that configures it, and it round-trips through "
		"`config.xml` today and drives nothing until this does"),
	"IDM_VIEW_SUMMARY": (
		"Windows answers with a localised message box: file size, line and character "
		"counts, language, encoding, EOL and view (`NppCommands.cpp:2836-2912`). Every one "
		"of those numbers is on the status bar already — Summary is only the thing that "
		"gathers them into one sentence, and the status bar's **length / lines** field "
		"double-clicks straight into the command"),
}


def unimplemented_commands():
	"""`{command id: line}` for every command the dispatcher recognises with no code.

	A `case` belongs to a *group* — consecutive labels sharing one body — which is how a
	switch that handles 400 ids in 30 bodies is written. A group with no statements is a
	command that arrives and does nothing. Only `IDM_`/`IDC_` labels count: the file holds
	other switches too, including one over `L_*` language enums whose cases are meant to be
	empty because they fall through to a shared label.
	"""
	case = re.compile(r"^\s*case ((?:IDM|IDC)_[A-Z0-9_]+):\s*$")
	any_case = re.compile(r"^\s*(?:case |default:)")
	lines = read(DISPATCHER).split("\n")
	out = {}
	i = 0
	n = len(lines)
	while i < n:
		m = case.match(lines[i])
		if not m:
			i += 1
			continue
		labels = [m.group(1)]
		j = i + 1
		while j < n:
			m2 = case.match(lines[j])
			if not m2:
				break
			labels.append(m2.group(1))
			j += 1
		body = []
		k = j
		while k < n:
			if any_case.match(lines[k]):
				break
			body.append(lines[k].strip())
			if lines[k].strip().startswith(("break;", "return", "fallthrough")):
				break
			k += 1
		code = [b for b in body if b
		        and not b.startswith(("//", "/*", "*"))
		        and b not in ("{", "}", "break;", "fallthrough;")]
		if not code:
			for lb in labels:
				out[lb] = i + 1
		i = k + 1 if k > i else i + 1
	return out


def gen_gaps():
	gaps = unimplemented_commands()
	labels = command_labels()
	missing = [c for c in sorted(gaps) if c not in GAP_WHY]
	b = ["| Command | Menu row | What the reference does here |", "|---|---|---|"]
	for c in sorted(gaps):
		menu, label = labels.get(c, ("", ""))
		row = ("%s ▸ **%s**" % (menu, label)) if label else "`%s` (no menu row)" % c
		b.append("| `%s` | %s | %s |"
		         % (c, row, GAP_WHY.get(c, "*(no line written — `docs.py guide` fails)*")))
	b.append("")
	b.append("**%d commands.** The list is derived, not typed: `docs.py guide` reads the "
             "dispatcher's switch and takes every group of `case` labels whose body is a "
             "comment. Implement one and the row disappears from this document on the next "
             "`docs.py guide --write`; leave one behind and it appears, which is the point "
             "— a gap nobody can see is a gap nobody fixes. Everything else the menus offer "
             "does what the reference does, and `docs/FEATURE_CHECKLIST.md` is the row-by-row "
             "proof of that." % len(gaps))
	if missing:
		b.append("")
		b.append("**Missing a line for: %s.**" % ", ".join("`%s`" % m for m in missing))
	return "\n".join(b) + "\n"


def gen_files():
	names = settings_files()
	packs = len(native_lang_names())
	missing = [n for n in names if n not in FILE_WHY]
	b = ["| File | What it holds |", "|---|---|"]
	for n in names:
		b.append("| `%s` | %s |" % (n, FILE_WHY.get(n, "*(no line written)*")))
	b.append("| `nativeLang/*.xml` | the translation packs — **%d** of them, named for "
	         "the language (`french.xml`, `korean.xml`, …). **? ▸ Preferences ▸ General** "
	         "picks one; `nativeLang.xml` above is your own override. The names are the "
	         "reference's installer folder's, which is why they are one row |" % packs)
	if missing:
		b.append("")
		b.append("**Missing a line for: %s.**" % ", ".join("`%s`" % m for m in missing))
	b.append("")
	b.append("**%d rows plus the pack folder.** The names are not typed: they are every "
	         "`.xml` literal `NppCore/src/Parameters.cpp` uses, in the order it first uses "
	         "it, less the %d translation packs. A file the port opens that this table "
	         "does not explain fails the block, which is the only reason a list like this "
	         "stays complete. Everything you edit lives in "
	         "`~/Library/Application Support/Textoryx/` — the counterpart of Windows' "
	         "`%s` — and `-settingsDir=<path>` moves the whole tree, which is what every "
	         "harness in `qa/` does to stay off your settings. The two markers at the top "
	         "of the table are the exception and follow the reference: they are read from "
	         "the application's own Resources folder, because Windows reads them from the "
	         "install folder." % (len(names) + 1, packs, r"%APPDATA%\Notepad++"))
	return "\n".join(b) + "\n"


DOC_WHY = {
	"AGENTS.md": ("the project's own rules: the read-only reference tree, the one-Dock-"
	              "spot rule, the no-sub-agents rule, the documentation rule every phase "
	              "follows. Read it before changing anything"),
	"docs/USER_GUIDE.md": ("**start here.** How to use the port, where everything is, and "
	                       "what differs from Windows"),
	"docs/SHORTCUTS.md": ("every default key: the Mac chord, the Windows chord it comes "
	                      "from, and the keys macOS would not let the port take"),
	"docs/PHASE_LOG.md": ("the 89-phase pipeline with live status, and an entry per "
	                      "completed phase: what was implemented, what was measured, what "
	                      "is known to differ"),
	"docs/PORTING_MAP.md": ("the audit of the Windows source: every module, its size, the "
	                        "phase that ported it and its state"),
	"docs/PLATFORM_MAPPING.md": ("Windows mechanism → macOS equivalent, including every "
	                             "Tier-2/3/4 adaptation and the metrics copied from the "
	                             "reference. The authority on *why* something is drawn "
	                             "the way it is"),
	"docs/FEATURE_CHECKLIST.md": ("**generated.** The whole Windows menu surface, item by "
	                              "item, with the port's verdict — the answer to *is "
	                              "anything missing?*"),
	"docs/PLUGIN_DEVELOPMENT.md": ("**new in Phase 80.** Writing a plugin for this port: "
	                               "the layout, the tasks, the build, the debugging"),
	"docs/PLUGIN_API.md": ("the API itself: the six-export ABI, every `NPPM_*` and "
	                       "`NPPN_*`, and the port's `.bundle` design"),
	"docs/PLUGIN_MIGRATION.md": ("porting an existing Windows plugin, edit by edit"),
	"docs/PLUGIN_BRIDGE_PLAN.md": ("**the plan, not a record.** The owner's 2026-12-25 "
	                              "commission: Windows-plugin compatibility through a "
	                              "mirror-host bridge over Wine — the architecture, the "
	                              "seven-item interface contract, and phases 109 onward "
	                              "with each phase's gates named before its deliverables"),
	"docs/PORTING_CONVENTIONS.md": ("how the port copies code: copy-first, documented "
	                                "diffs, the port tiers, `NppCore` purity"),
	"docs/BUILD.md": ("build, run and QA: XcodeGen, the targets, the harness family, and "
	                  "the package that leaves this machine"),
	"docs/PACKAGING.md": ("**new in Phase 81.** The artifact: the signed bundle, the DMG "
	                      "and the portable zip — the install map against the reference's "
	                      "own installer, the seal, the entitlements, and what a sealed "
	                      "bundle costs the reference's behaviour"),
	"docs/REGRESSION.md": ("**new in Phase 82.** The final regression: every earlier "
	                       "harness run again with its totals, the twenty-one screenshot "
	                       "pairs against the Windows original re-measured, every caption "
	                       "joined to the resource that owns it, and the one visual delta "
	                       "that is left — fixed"),
	# Phase 83 closes the pipeline with two documents whose whole purpose is to be "
	# checkable, so they are checked on the same terms as the rest: links, citations, "
	# and six generated blocks that no person may edit by hand.
	"docs/HANDOVER.md": ("**new in Phase 83.** The handover: what the port is, how to "
	                     "build and test it, the ladder of every runnable harness, the "
	                     "1:1 audit with its gaps counted rather than described, the four "
	                     "open issues, and the things that will hurt a new maintainer"),
	"docs/RELEASE_NOTES.md": ("**new in Phase 83.** The release: version, artifacts, "
	                          "checksums, signing truth, install and verification, and "
	                          "the known limitations — every number generated from the "
	                          "artifacts rather than typed"),
}


def gen_docs():
	"""The documentation index, from the files that exist plus what each is for."""
	missing = [n for n in DOC_WHY if not os.path.exists(os.path.join(PORT, n))]
	b = ["| Document | What it is for |", "|---|---|"]
	for name in DOC_WHY:
		target = name if name == "AGENTS.md" else name[len("docs/"):]
		b.append("| [%s](%s) | %s |"
		         % (name, "../" + target if name == "AGENTS.md" else target, DOC_WHY[name]))
	b.append("")
	b.append("Every file named here exists — `qa/phase80/docs.py links` fails if one does "
             "not — and every file in `docs/` is named here, which `coverage` checks. A "
             "document that is not in the index still gets its links and citations "
             "checked, so the failure mode this table prevents is the quiet one: a "
             "document nobody was sent to.")
	if missing:
		b.append("")
		b.append("**Missing on disk: %s.**" % ", ".join("`%s`" % m for m in missing))
	return "\n".join(b) + "\n"


# ---------------------------------------------------------------------------
# the phase-log index
# ---------------------------------------------------------------------------

ROW_RE = re.compile(r"^\| (\d+) \| (.+) \| (✅|⏳|⬜)")
ENTRY_RE = re.compile(r"^## Phase (\d+)(?: — (.*))?$")
# A phase delivered inside another phase's work says so in its own row, which is the
# difference between "no entry" and "no work".
LANDS_RE = re.compile(r"lands with Phase (\d+)")


def gh_slug(text):
	"""The anchor GitHub gives a heading — so the index's links are real links.

	GitHub's rule: lowercase, drop every character that is not a letter, number,
	underscore or hyphen, then turn each run of whitespace into one hyphen. An em-dash
	between spaces therefore leaves `--`, which is why the anchors below look the way they
	do. `links` checks every anchor in every document against this function, so a heading
	rewrite that breaks a link fails the gate instead of the reader.
	"""
	t = re.sub(r"[^\w\s-]", "", re.sub(r"^#+\s*", "", text.strip()).lower(),
	           flags=re.UNICODE)
	return re.sub(r"\s+", "-", t)


def strip_generated(text):
	"""The document with every generated block's contents removed.

	The phase index is itself a table whose first cell is a phase number, so a parser that
	read the file as written would find the index's rows and call them pipeline rows —
	which makes the generator feed on its own output and grow a row per run. The pipeline
	tables are hand-written, so they are what survives this cut.
	"""
	out = []
	keep = True
	for ln in text.split("\n"):
		if ln.startswith("<!-- BEGIN GENERATED:"):
			keep = False
			continue
		if ln.startswith("<!-- END GENERATED:"):
			keep = True
			continue
		if keep:
			out.append(ln)
	return "\n".join(out)


def log_rows():
	"""[(phase, scope, status, line)] from the pipeline tables, in table order."""
	out = []
	text = strip_generated(read(os.path.join(DOCS, "PHASE_LOG.md")))
	for i, ln in enumerate(text.split("\n"), 1):
		m = ROW_RE.match(ln)
		if m:
			out.append((int(m.group(1)), m.group(2).strip(), m.group(3), i))
	return out


def log_entries():
	"""{phase: (heading, line)} — one entry per completed phase."""
	out = {}
	text = strip_generated(read(os.path.join(DOCS, "PHASE_LOG.md")))
	for i, ln in enumerate(text.split("\n"), 1):
		m = ENTRY_RE.match(ln)
		if m:
			out.setdefault(int(m.group(1)), (ln, i))
	return out


def phase_harness(n):
	"""The harness folder a phase left behind, if it left a *runnable* one.

	Most early phases left `qa/phaseNN/` as a folder of screenshots and logs, which is
	evidence but not a gate. The index links to harnesses, so only a folder with `run.sh`
	counts; the rest are counted separately, and the difference is stated rather than
	glossed over.
	"""
	d = os.path.join(PORT, "qa", "phase%d" % n)
	return "phase%d" % n if os.path.exists(os.path.join(d, "run.sh")) else ""


def phase_artefacts(n):
	"""The evidence folder a phase left, whether or not it is runnable."""
	d = os.path.join(PORT, "qa", "phase%d" % n)
	return "phase%d" % n if os.path.isdir(d) else ""


def gen_index():
	"""The handover index: what exists for every phase of the pipeline."""
	rows = log_rows()
	entries = log_entries()
	b = ["| Phase | Scope | Status | Entry | Harness |", "|---|---|---|---|---|"]
	for (n, scope, status, _line) in sorted(rows, key=lambda r: r[0]):
		h = phase_harness(n)
		title = re.split(r"\s+—\s+|\s+\(`|\s+\(", scope)[0][:58]
		link = ""
		if n in entries:
			link = "[entry](#%s)" % gh_slug(entries[n][0])
		elif LANDS_RE.search(scope):
			link = "in %s" % LANDS_RE.search(scope).group(1)
		b.append("| %d | %s | %s | %s | %s |"
		         % (n, title, status, link or "—",
		            "[`qa/%s`](../qa/%s/)" % (h, h) if h else "—"))
	done = sum(1 for r in rows if r[2] == "✅")
	merged = sum(1 for (n, s, st, _l) in rows if st == "✅" and n not in entries)
	n_harness = sum(1 for r in rows if phase_harness(r[0]))
	n_artefacts = sum(1 for r in rows if phase_artefacts(r[0]))
	b.append("")
	b.append("**%d of %d rows ✅.** %d entries, %d of them merged into another phase's "
	         "work as their row says. %d harness folders, %d evidence folders. The tables "
	         "above are the authority this index is generated from, and "
	         "`qa/phase80/docs.py log` fails if a row loses its entry, an entry loses its "
	         "row, or the header's progress count stops matching the table. A harness link "
	         "is a folder whose `run.sh` re-runs that phase's gate; the early phases left "
	         "screenshots and logs instead, and those are not linked because they do not "
	         "run."
	         % (done, len(rows), len(entries), merged, n_harness, n_artefacts))
	return "\n".join(b) + "\n"


# ---------------------------------------------------------------------------
# the plugin facts
# ---------------------------------------------------------------------------

PLUGINS_MGR = os.path.join(PORT, "NppCore", "src", "NppPluginsManager.cpp")
SAMPLE_MM = os.path.join(PORT, "SamplePlugin", "NppSamplePlugin.mm")
WINCOMPAT_IFACE = os.path.join(PORT, "NppCore", "include", "wincompat",
                               "PluginInterface.h")
PLUGIN_IFACE = os.path.join(PORT, "NppCore", "include", "NppPluginInterface.h")
REF_MSGS = os.path.join(REF, "PowerEditor", "src", "MISC", "PluginsManager",
                        "Notepad_plus_msgs.h")
REF_MGR = os.path.join(REF, "PowerEditor", "src", "MISC", "PluginsManager",
                       "PluginsManager.cpp")
PROJECT_YML = os.path.join(PORT, "project.yml")

# The exports, in the order the loader resolves them (`PluginsManager.cpp:141-172`, and
# the port's own `NppPluginsManager.cpp:309-355`). `getInfo` is listed last and marked
# honestly: the plugin template exports it, and no host has ever called it.
EXPORTS = [
	("isUnicode", "must answer TRUE. The port is Unicode-only, and a plugin that answers "
	               "FALSE is refused with the reference's rejection in this product's own "
	               "name, `This ANSI plugin is not compatible with your Unicode "
	               "Textoryx` — the sentence names the application doing the refusing "
	               "(`NppProductName.h`)"),
	("setInfo", "the host hands over `NppData` — the two editor handles and `_sendMessage`. "
	            "Anything that needs the host happens here or later"),
	("getName", "the name the Plugins menu's popup shows. It may differ from the module "
	            "name — `mimeTools` is the reference's own example"),
	("beNotified", "the notification sink — the `NPPN_*` codes below"),
	("messageProc", "the sink for `NPPM_*` broadcasts and `NPPM_MSGTOPLUGIN` traffic"),
	("getFuncsArray", "returns `nbFunc` commands: the menu rows, each with a `_pFunc` and "
	                  "an optional `_pShKey` accelerator. Called after `setInfo`, so the "
	                  "commands can ask the host questions"),
]

# The template's seventh export, which the loader never looks up.
TEMPLATE_EXPORT = (
	"getInfo",
	"the plugin template exports it and the host never looks it up: "
	"`PluginsManager.cpp:141-172` resolves the six above and nothing else, and no call "
	"site exists in either product. **? ▸ Debug Info** prints the name and version the "
	"host read from the bundle, not from this function. Keep it if you are porting "
	"Windows sources that have it; do not add it for a new plugin")


def loader_lookups():
	"""The export names both loaders resolve, in the order they resolve them."""
	order = []
	for text in (read(REF_MGR), read(PLUGINS_MGR)):
		for m in re.finditer(r'(?:GetProcAddress|findSymbol)\s*\(\s*(?:[^,)]+,\s*)?"([A-Za-z]+)"',
		                     text):
			if m.group(1) not in order:
				order.append(m.group(1))
	return order


def export_signature(name):
	"""The declaration the port's own header carries for an export, or ''. The
	port's `wincompat/PluginInterface.h` keeps the reference's lines verbatim, so the
	signature the guide prints is the one a plugin author compiles against."""
	text = read(WINCOMPAT_IFACE)
	for line in text.split("\n"):
		if re.search(r"\b" + re.escape(name) + r"\s*\(", line) and "extern" in line:
			return " ".join(line.split()).replace("extern \"C\" __declspec(dllexport) ", "")
	return ""


def gen_exports():
	b = ["| Export | The loader resolves it | What it is for |", "|---|---|---|"]
	for (name, why) in EXPORTS:
		sig = export_signature(name)
		b.append("| `%s`%s | yes | %s |"
		         % (name, "" if sig else " *(not in the header)*",
		            why + (" — `" + sig + "`" if sig else "")))
	b.append("| `%s` | **no** | %s |" % (TEMPLATE_EXPORT[0], TEMPLATE_EXPORT[1]))
	b.append("")
	b.append("The loader resolves these names with `dlsym` "
	         "(`NppPluginsManager.cpp:292`, the counterpart of `GetProcAddress`), and "
	         "every one of the six must answer: a missing symbol is a recorded load "
	         "failure with the reference's own message, and the plugin is skipped rather "
	         "than half-loaded. Mach-O exports everything by default, so unlike a Windows "
	         "DLL there is no `.def` file and `__declspec(dllexport)` is a macro that "
	         "expands to nothing — but a bundle built with `-fvisibility=hidden` must mark "
	         "the six `__attribute__((visibility(\"default\")))`, which is what "
	         "`SamplePlugin/NppSamplePlugin.mm:16-19` explains where the template's "
	         "`__declspec` used to be. The order matters as much as the set: the "
	         "reference resolves `isUnicode` first and refuses an ANSI plugin before it "
	         "calls anything, then calls `setInfo` **before** it reads the command table, "
	         "so `getFuncsArray` may already ask the host questions.")
	return "\n".join(b) + "\n"


def served_messages():
	"""The `NPPM_*` ids the port answers with behaviour, from the switch that answers them.

	A `case` whose whole body is `return 0;` is *recognised, not served*: the port has the
	id so a plugin's call does not fall through to the default, and it answers exactly what
	the reference answers when the thing asked for does not exist. `docs/PLUGIN_API.md`
	§7.8 counts those as relayed, and so does this — otherwise the guide claims credit for
	`NPPM_GETMENUHANDLE`, which hands out no menu.
	"""
	lines = read(DISPATCHER).split("\n")
	served = []
	i = 0
	while i < len(lines):
		m = re.match(r"\s*case (NPPM_[A-Z0-9_]+):\s*$", lines[i])
		if not m:
			i += 1
			continue
		# The body: everything up to the next `case` or `default` at the same indent.
		indent = len(lines[i]) - len(lines[i].lstrip())
		body = []
		j = i + 1
		while j < len(lines):
			n = lines[j]
			if re.match(r"\s*case NPPM_[A-Z0-9_]+:\s*$", n) or \
			   re.match(r"\s*default:\s*$", n):
				break
			if n.strip() == "}" and (len(n) - len(n.lstrip())) <= indent:
				break
			body.append(n)
			j += 1
		code = []
		for l in body:
			l = l.split("//")[0].strip()
			if not l or l in ("{", "}") or l.startswith("*") or l.startswith("/*"):
				continue
			code.append(l)
		hollow = code == ["return 0;"]
		if not hollow:
			served.append(m.group(1))
		i = j if j > i else i + 1
	return sorted(set(served))


def answered_zero_messages():
	"""The ids the port recognises and answers `0` for — §7.8's 'recognised, not served'."""
	all_cases = set(re.findall(r"case (NPPM_[A-Z0-9_]+):", read(DISPATCHER)))
	return sorted(all_cases - set(served_messages()))


def gen_served():
	ids = served_messages()
	b = ["The port answers **%d** of the reference's `NPPM_*` ids and relays the rest to "
	     "every plugin's `messageProc`, which is what a plugin sees today for a message "
	     "no one handles. The groups that are relayed, and why, are in "
	     "`docs/PLUGIN_API.md` §7.8; the ids below are read out of the switch that "
	     "answers them (`NppCommandDispatcher.mm`), so this list cannot claim credit for "
	     "a case that was deleted." % len(ids)]
	b.append("")
	b.append("| Message | Message |")
	b.append("|---|---|")
	half = (len(ids) + 1) // 2
	for i in range(half):
		l = "`%s`" % ids[i]
		r = "`%s`" % ids[i + half] if i + half < len(ids) else ""
		b.append("| %s | %s |" % (l, r))
	return "\n".join(b) + "\n"


def notified_codes():
	"""The `NPPN_*` codes the port posts, and where.

	Three call shapes post: `NppPluginsNotify(code, …)`, `NppPluginsNotifyFrom(code, buf,
	…)` and `[dispatcher notifyPlugins:code …]`, and a conditional post names both codes
	in one call (`NppPluginsNotify(ok ? NPPN_FILERENAMED : NPPN_FILERENAMECANCEL, …)`) —
	both of those fire, on different paths, so both count. A site only counts if the method
	it sits in is not a self-test block: the suite posts notifications to its own fixture,
	and a test is not a place a code fires.
	"""
	call = re.compile(r"NppPluginsNotify\w*\(|notifyPlugins:")
	out = {}
	for path in (os.path.join(PORT, "Sources", "App"), os.path.join(PORT, "NppCore", "src")):
		for fn in sorted(os.listdir(path)):
			if not fn.endswith((".mm", ".cpp")):
				continue
			method = ""
			for i, ln in enumerate(read(os.path.join(path, fn)).split("\n"), 1):
				if ln.startswith("- (") or ln.startswith("+ (") or \
				   re.match(r"^(static )?[A-Za-z_][\w:<>*\s]*\s\w+\(", ln):
					method = ln.strip()[:60]
				if not call.search(ln):
					continue
				if "SelfTest" in method or "SelfTests" in method:
					continue
				code = ln.split("//")[0]
				for m in re.finditer(r"\b(NPPN_[A-Z0-9_]+)\b", code):
					out.setdefault(m.group(1), "%s:%d" % (os.path.relpath(
						os.path.join(path, fn), PORT), i))
	return out


def declared_notifies():
	"""The `NPPN_*` codes the reference declares, straight from its header.

	They are `#define NPPN_READY (NPPN_FIRST + 1)` lines in `Notepad_plus_msgs.h`, which
	is where a plugin author reads them from too — so the guide's "fires in this port"
	count is measured against the same list the author has.
	"""
	return sorted(set(re.findall(r"#define\s+(NPPN_[A-Z0-9_]+)\s+\(", read(REF_MSGS))))


def gen_notifications():
	codes = notified_codes()
	declared = declared_notifies()
	unfired = [c for c in declared if c not in codes]
	b = ["| Notification | Fires at |", "|---|---|"]
	for c in sorted(codes):
		b.append("| `%s` | `%s` |" % (c, codes[c]))
	b.append("")
	b.append("**%d of the reference's %d codes fire in this port**, read out of the code "
	         "that posts them: every `NppPluginsNotify(...)` / `notifyPlugins:...` "
	         "outside a self-test block. The ones that do not fire here are %s — see "
	         "`docs/PLUGIN_API.md` §7.8 for why each is unreachable on this port. A "
	         "plugin that gates on `NPPN_READY` before asking the host anything is correct "
	         "on both products."
	         % (len(codes), len(declared),
	            ", ".join("`%s`" % c for c in unfired) if unfired else "none"))
	return "\n".join(b) + "\n"


APPDELEGATE = os.path.join(PORT, "Sources", "App", "AppDelegate.mm")


def plugin_dirs():
	"""The plugin folders the boot creates, read out of the code that creates them.

	`bootstrapPlugins` is the only place they are decided: it appends the folder names to
	`_userPath` and to each other, and creates each if missing. The guide draws the tree
	from those literals, so a rename in the code moves the drawing.
	"""
	text = read(APPDELEGATE)
	m = re.search(r"- \(void\)bootstrapPlugins\n\s*\{", text)
	i = m.start() if m else text.index("- (void)bootstrapPlugins")
	body = text[i:i + 6000]
	root = re.search(r'pathAppend\(pluginRoot,\s*L"([^"]+)"\)', body)
	conf = re.search(r'pathAppend\(pluginConfDir,\s*L"([^"]+)"\)', body)
	return (root.group(1) if root else "?", conf.group(1) if conf else "?")


def gen_layout():
	root, conf = plugin_dirs()
	b = ["```",
	     "~/Library/Application Support/Textoryx/",
	     "└── %s/                             NPPM_GETPLUGINHOMEPATH" % root,
	     "    ├── <Name>.bundle/",
	     "    │   ├── Contents/MacOS/<Name>    the dylib — the name must match the bundle's",
	     "    │   └── Contents/Info.plist",
	     "    └── %s/                          NPPM_GETPLUGINSCONFIGDIR" % conf,
	     "        ├── nppPluginList.json       Plugins Admin's index",
	     "        └── <your own settings files>",
	     "```",
	     "",
	     "Both folders are decided in one place, `bootstrapPlugins`, which is the port's "
	     "copy of `PowerEditor/src/Parameters.cpp:1329-1330` and `:1350-1358`: the root is "
	     "`<userPath>/%s` "
	     "— the Tier-3 counterpart of Windows' `%s\\Notepad++\\plugins`, because a macOS "
	     "app bundle is code-sealed and read-only in `/Applications` — and the config "
	     "folder hangs off it. Each is created at boot if missing, before `setInfo` runs, "
	     "so a plugin can read its settings on the first call; the Phase-63 suite block "
	     "asserts the root's shape (`AppDelegate.mm:30217-30218`)."
	     % (root, r"%APPDATA%"),
	     "",
	     "The loader scans the root for `.bundle` packages and resolves the six exports out "
	     "of `Contents/MacOS/<same name as the bundle>`. "
	     "`NPPM_GETPLUGINSCONFIGDIR` answers the config folder in the two-call form the "
	     "reference uses — ask for the length, then for the bytes — and the reference's "
	     "two config folders (the install-side one that holds the index and the "
	     "user-side one for settings) are the same folder here, which is the shape the "
	     "reference's own local mode already uses.",
	     "",
	     "Install it and restart: the port does not rescan mid-session, because the "
	     "reference does not either. **Plugins ▸ Open Plugin's Directory** opens the root "
	     "in Finder, which is the fastest way to get the path right."]
	return "\n".join(b) + "\n"


GENERATORS = {
	"index": gen_index,
	"menus": gen_menus,
	"statusbar": gen_statusbar,
	"gaps": gen_gaps,
	"files": gen_files,
	"docs": gen_docs,
	"keymap": gen_keymap,
	"unbound": gen_unbound,
	"scintilla": gen_scintilla,
	"exports": gen_exports,
	"served": gen_served,
	"notifications": gen_notifications,
	"layout": gen_layout,
}

# ---------------------------------------------------------------------------
# the failure list
# ---------------------------------------------------------------------------

FAILURES = []


def bad(msg):
	FAILURES.append(msg)
	sys.stdout.write("FAIL: %s\n" % msg)


def good(msg):
	sys.stdout.write("ok:   %s\n" % msg)


# ---------------------------------------------------------------------------
# mode: guide
# ---------------------------------------------------------------------------

def mode_guide(argv):
	"""Rewrite (or compare) every generated block."""
	writing = BLESS or "--write" in argv
	changed = 0
	for fn in BLOCKS:
		path = os.path.join(PORT, fn)
		if not os.path.exists(path):
			bad("%s does not exist" % fn)
			continue
		text = read(path)
		original = text
		for name in BLOCKS[fn]:
			if name not in GENERATORS:
				bad("%s: no generator for block %s" % (fn, name))
				continue
			body = GENERATORS[name]()
			if BEGIN % name not in text and not writing:
				bad("%s has no `%s` block — run `docs.py guide --write`" % (fn, name))
				continue
			text = replace_block(text, name, body)
		# A generated table that could not be written is a hole in the document, and it
		# is the one failure the diff itself cannot show: the block is what the data
		# says, and what the data says is "I am missing a line".
		for m in re.finditer(r"\*\*Missing (?:a line|a reason|on disk)[^*]*\*\*", text):
			bad("%s: %s" % (fn, m.group(0)))
		if text != original:
			changed += 1
			if writing:
				with open(path, "w", encoding="utf-8") as f:
					f.write(text)
				sys.stdout.write("wrote   %s\n" % fn)
			else:
				bad("%s differs from what the data says — regenerate with "
				    "`python3 qa/phase80/docs.py guide --write`" % fn)
	sys.stdout.write("%d of %d documents regenerated%s\n"
	                 % (changed, len(BLOCKS), " (written)" if writing else ""))
	return 1 if FAILURES else 0


# ---------------------------------------------------------------------------
# mode: log
# ---------------------------------------------------------------------------

def mode_log(argv):
	"""The phase log's own consistency."""
	text = read(os.path.join(DOCS, "PHASE_LOG.md"))
	rows = log_rows()
	entries = log_entries()

	seen = {}
	for (n, scope, status, line) in rows:
		if n in seen:
			bad("phase %d has two rows (lines %d and %d)" % (n, seen[n], line))
		seen[n] = line
	missing = sorted(set(range(PHASE_COUNT)) - set(seen))
	if missing:
		bad("the pipeline tables have no row for phases %s"
		    % ", ".join(str(m) for m in missing))
	else:
		good("%d rows, one per phase 0..%d" % (len(rows), PHASE_COUNT - 1))

	# A ✅ phase is documented, either as its own entry or as work that landed inside
	# another phase's entry — and the row itself has to say which, because that claim is
	# the only thing a reader has to go on.
	merged = 0
	for (n, scope, status, line) in rows:
		if status != "✅":
			continue
		if n in entries:
			if "✅" not in entries[n][0]:
				bad("row %d says ✅ but its entry heading (%d) does not"
				    % (n, entries[n][1]))
			continue
		l = LANDS_RE.search(scope)
		if not l:
			bad("phase %d is ✅ but has no entry and its row does not say where it "
			    "landed (line %d)" % (n, line))
		elif int(l.group(1)) not in entries:
			bad("phase %d's row says it lands with Phase %s, which has no entry"
			    % (n, l.group(1)))
		else:
			merged += 1
	good("%d ✅ rows documented (%d of them inside another phase's entry)"
	     % (sum(1 for r in rows if r[2] == "✅"), merged))

	for n in sorted(entries):
		if n not in seen:
			bad("entry `## Phase %d` (line %d) has no row in the pipeline tables"
			    % (n, entries[n][1]))
		elif rows and not any(r[0] == n and r[2] == "✅" for r in rows):
			bad("entry `## Phase %d` exists but its row is not ✅" % n)

	# The header must say what the table says. These are the three numbers a reader
	# quotes to decide whether the port is nearly done.
	done = sum(1 for r in rows if r[2] == "✅")
	highest = max(r[0] for r in rows if r[2] == "✅")
	second = max([r[0] for r in rows if r[2] == "✅" and r[0] != highest])
	h = re.search(r"\*\*Current phase:\s*Phase (\d+)", text)
	if not h:
		bad("the header has no `**Current phase: Phase N` line")
	elif int(h.group(1)) != highest:
		bad("the header's current phase is %s, but the highest ✅ row is %d"
		    % (h.group(1), highest))
	prev = [int(m) for m in re.findall(r"\*\*Previous phase:\s*Phase (\d+)", text)]
	if not prev:
		bad("the header has no `**Previous phase: Phase N` line")
	elif prev[0] != second:
		bad("the header's first previous phase is %d, but the second-highest ✅ row is %d"
		    % (prev[0], second))
	elif prev != sorted(prev, reverse=True):
		bad("the header's previous-phase lines are not in descending order: %s" % prev)
	else:
		good("header current phase %d, previous %s — both agree with the tables"
		     % (highest, prev[:2]))
	pct = 100.0 * done / PHASE_COUNT
	g = re.search(r"\*\*Overall progress:\s*(\d+) of (\d+) phases complete", text)
	if not g:
		bad("the header has no `**Overall progress: N of M phases complete` line")
	elif (int(g.group(1)), int(g.group(2))) != (done, PHASE_COUNT):
		bad("the header says %s of %s complete, but the tables have %d ✅ of %d"
		    % (g.group(1), g.group(2), done, PHASE_COUNT))
	else:
		good("header progress %d of %d (%.1f%%) matches the tables"
		     % (done, PHASE_COUNT, pct))
	stated = re.search(r"≈ ([\d.]+)%", text)
	if stated and abs(float(stated.group(1)) - pct) > 0.05:
		bad("the header's percentage says %s, the tables give %.1f"
		    % (stated.group(1), pct))

	# The next phase is the first non-✅ row, and the header names it.
	nxt = min([r[0] for r in rows if r[2] != "✅"], default=None)
	named = re.search(r"[Tt]he next phase is (\d+)", text)
	if nxt is not None and named and int(named.group(1)) != nxt:
		bad("the header says the next phase is %s, but the first unfinished row is %d"
		    % (named.group(1), nxt))
	elif nxt is not None and named:
		good("the header's next phase (%s) is the first unfinished row" % named.group(1))

	# Every harness folder must belong to a phase, and a folder that claims to be a gate
	# must be runnable and explain itself.
	n_harness = n_evidence = 0
	for fn in sorted(os.listdir(os.path.join(PORT, "qa"))):
		m = re.match(r"^phase(\d+)$", fn)
		if not m:
			continue
		if int(m.group(1)) not in seen:
			bad("qa/%s names a phase the pipeline tables do not have" % fn)
		runnable = os.path.exists(os.path.join(PORT, "qa", fn, "run.sh"))
		n_harness += runnable
		n_evidence += 1
		if runnable and not os.path.exists(os.path.join(PORT, "qa", fn, "README.md")):
			bad("qa/%s has a run.sh but no README — the index links readers to it" % fn)
	good("%d harness folders and %d evidence folders, all named by a phase"
	     % (n_harness, n_evidence))

	# The generated index must be current, or the index and the tables disagree.
	body = gen_index()
	if BEGIN % "index" in text:
		if replace_block(text, "index", body) != text:
			bad("the `index` block is stale — run `docs.py guide --write`")
		else:
			good("the generated index matches the tables, entries and harness folders")
	else:
		bad("PHASE_LOG.md has no `index` block")
	return 1 if FAILURES else 0


# ---------------------------------------------------------------------------
# mode: links
# ---------------------------------------------------------------------------

# A `[text](target)` link, and the paths a document can also mention in backticks.
LINK_RE = re.compile(r"\[([^\]]*)\]\(([^)\s]+)\)")
# A backticked path: must look like one, and must not contain a placeholder, a space or
# a glob. `Contents/MacOS/<Name>` and `plugins/Config` are runtime paths, not repo
# paths, so the prefixes below are excluded rather than resolved.
PATH_RE = re.compile(r"`([A-Za-z0-9_.~-][A-Za-z0-9_./+@,-]*/[A-Za-z0-9_./+@,-]*)`")
RUNTIME_PREFIX = ("~/", "/System", "/Library", "Contents/", "MacOS/", "plugins/",
                  "config/", "Config/", "themes/", "autoCompletion/", "functionList/",
                  "contextColor/", "nativeLang/", "plugins/Config", "%", "$", "<", ">")
# An absolute path in prose names a place on a machine, not a file in a checkout: the
# guide's launch examples say `/tmp/p80/cfg`, and the harnesses really do use it.
# `links` governs repo paths, so absolute tokens belong to the running system instead.
ABSOLUTE_OK = ("/",)
# The paths a document mentions as an example rather than as a claim. PHASE_LOG.md:3110
# quotes what a buggy `nppGetFullPathName` returned; a gate that demanded the file exist
# would be asking the log to stop describing the bug it recorded.
EXAMPLE_PATHS = {"Users/me/relative.txt"}
# The names the suite's own fixtures are made of. The phase log quotes them because they
# are what the check typed — `alpha.txt` is not a file in the repository, it is a file a
# run creates in a temp folder and deletes, and the log's sentence is about the behaviour,
# not about a source file. Each one is a name a test invented, not a claim about a tree.
EXAMPLE_NAMES = {
	"alpha.txt", "alpha.cpp", "beta.txt", "bravo.txt", "gamma.md", "missing.txt",
	"gone.txt", "relative.txt", "Zulu.cpp", "idget.cpp", "main.cpp", "x.txt", "y.txt",
}
# Extensions that prove a token meant to be a file.
FILE_EXT = (".md", ".py", ".sh", ".mm", ".cpp", ".h", ".hpp", ".xml", ".json", ".yml",
            ".plist", ".entitlements", ".txt", ".tsv", ".rc", ".ico", ".png", ".icns",
            ".xib", ".strings", ".js", ".ts", ".pbxproj")


def resolve(rel, doc_dir):
	"""Try the repo root, then the document's own folder."""
	for base in (PORT, doc_dir):
		p = os.path.normpath(os.path.join(base, rel))
		if os.path.exists(p):
			return p
	return None


# The two checkouts, walked once. Every document in this project cites both: a port file
# by its path from the root, a Windows file by its path from the reference root, and
# either of them by basename when the sentence has already named the folder. A check that
# only understood the first form would report 165 failures on prose that is correct.
SKIP_DIRS = {".git", "build", "DerivedData", "node_modules", ".build", "mac-release",
             "mac-debug", ".cache", "xcuserdata", "xcshareddata"}

# The prefixes a citation may be relative to, in the order they are tried. The documents
# write Windows files from `PowerEditor/src` and port files from their module folder, and
# both readings are correct prose about a real file.
SOURCE_ROOTS = [PORT, REF, os.path.join(REF, "PowerEditor", "src"),
                os.path.join(REF, "PowerEditor"), os.path.join(REF, "scintilla"),
                os.path.join(REF, "lexilla"), os.path.join(PORT, "NppCore"),
                os.path.join(PORT, "Sources"), os.path.join(PORT, "qa")]
# A harness document cites its own folder's files the way a person says "the golden
# file": `golden/exceptions.tsv`, meaning `qa/phase79/golden/exceptions.tsv`. Every
# harness folder is therefore a root too, which is what makes those paths exact.
SOURCE_ROOTS += [os.path.join(PORT, "qa", d) for d in sorted(os.listdir(os.path.join(PORT, "qa")))
                 if os.path.isdir(os.path.join(PORT, "qa", d))]

# The headers neither checkout contains because they belong to a system: the Windows SDK
# on one side, AppKit and Foundation on the other. A document cites them to say where a
# declaration lives, and there is no checkout in which that file could be missing.
SYSTEM_HEADERS = {
	"windows.h", "winuser.h", "winbase.h", "windef.h", "wingdi.h", "wincon.h",
	"winreg.h", "winsock2.h", "winioctl.h", "winnt.h", "wincodec.h", "winnls.h",
	"commctrl.h", "commdlg.h", "commctrl_ex.h", "shlwapi.h", "shlobj.h", "shellapi.h",
	"tlhelp32.h", "psapi.h", "dbt.h", "dde.h", "ddeml.h", "imm.h", "mpr.h", "mshtml.h",
	"ole2.h", "objbase.h", "richedit.h", "tchar.h", "strsafe.h", "sdkddkver.h",
	"servprov.h", "urlmon.h", "winhttp.h", "winspool.h", "xstring", "vector", "memory",
	"algorithm", "string", "string_view", "unordered_map", "map", "set", "vector",
	"NSEvent.h", "NSTextView.h", "NSView.h", "NSWindow.h", "NSApplication.h",
	"NSResponder.h", "NSAccessibility.h", "NSAccessibilityProtocols.h", "NSControl.h",
	"NSMenu.h", "NSMenuItem.h", "NSImage.h", "NSColor.h", "NSFont.h", "NSRunLoop.h",
	"NSCoder.h", "NSPredicate.h", "NSFileManager.h", "NSThread.h", "NSTimer.h",
	"NSURL.h", "NSString.h", "NSData.h", "NSNotification.h", "NSPageLayout.h",
	"NSPrintPanel.h", "NSPrintOperation.h", "NSSavePanel.h", "NSOpenPanel.h",
	"NSTabView.h", "NSTableView.h", "NSOutlineView.h", "NSStackView.h", "NSBox.h",
	"CoreFoundation.h", "Foundation.h", "AppKit.h", "Cocoa.h", "Carbon.h",
	"wingdlgs.h", "winres.h", "winres_cn.h", "winres_en.h", "winver.h", "windowsx.h",
	"winuserrsc.h", "crtdbg.h", "new.h", "assert.h",
}

# Files a document names that live in neither checkout, with the reason that makes the
# sentence right rather than stale. Each is a real gap in the corpus, not a licence to
# write a dead path: `links` and `cites` both consult this and both print what it covers.
EXTERNAL_PATHS = {
	"NppPluginDemo.cpp": "the plugin template's own file, which lives in the template "
	                     "repo; docs/PLUGIN_API.md names it as the Windows starting point",
	"src/PluginDefinition.cpp": "the same template's second file, for the same reason",
	"PluginDefinition.h": "the same template's header — the port's `SamplePlugin/` copies "
	                      "its role, not its path",
	"Sources/App/NppLexerKeywords.h": "created in Phase 3 and folded into "
	                                  "`Sources/App/NppEditorView.mm` later; the Phase-3 "
	                                  "entry records the creation, and BUILD.md now "
	                                  "points at the file that owns the tables today",
	"qa/phase5x/parity.py": "`phase5x` is a folder *pattern* — the 5x series each own a "
	                        "`parity.py`, and PHASE_LOG.md:4342 means the family, not one "
	                        "of them",
	"NppLexerStylerSeed.cpp": "created in Phase 36 and deleted again in Phase 37, as the "
	                          "Phase-36 entry says two lines above the mention; the log "
	                          "records what the build compiled at the time",
	"tools/convert_app_icon.py": "the Phase-18 icon converter, deleted in Phase 97 when "
	                             "the product was renamed and the icon became the "
	                             "owner's own art; the Phase-18 entry and the Phase-88 "
	                             "audit record the file the build had at the time, and "
	                             "`tools/make_textoryx_icon.py` is what draws it now",
}

_FILE_INDEX = None


def file_index():
	"""{basename: [paths]} over both checkouts, built on first use."""
	global _FILE_INDEX
	if _FILE_INDEX is None:
		out = {}
		for base in (PORT, REF):
			for root, dirs, files in os.walk(base):
				dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
				for fn in files:
					out.setdefault(fn, []).append(os.path.join(root, fn))
		_FILE_INDEX = out
	return _FILE_INDEX


def exact_source(name):
	"""True if `name` is a path from one of the roots the documents write."""
	return any(os.path.exists(os.path.join(base, name)) for base in SOURCE_ROOTS)


def find_source(name):
	"""The files a citation names: the path if it is one, else the basename anywhere.

	Both checkouts are searched, and so are the two prefixes the documents leave off:
	Windows files are usually written relative to `PowerEditor/src` (`MISC/Common/
	Common.cpp`), port files relative to their module (`include/NppDarkMode.h`). A
	citation whose prefix is shorthand still names a real file, so the prefix is tried
	before the basename — the exact reading first, the loose one as a fallback.
	"""
	if "/" in name:
		for base in SOURCE_ROOTS:
			p = os.path.join(base, name)
			if os.path.exists(p):
				return [p]
	return file_index().get(os.path.basename(name), [])


CITE_INDEX = {}


def cite_targets(name):
	"""`find_source`, cached: documents cite the same dozen files hundreds of times."""
	if name not in CITE_INDEX:
		CITE_INDEX[name] = find_source(name)
	return CITE_INDEX[name]


# `NppEditorView.h/.mm` is this project's shorthand for a pair, and a resolver that read
# it as one filename would call correct prose a dead link.
def expand_pair(tok):
	"""`A/B.h/.mm` -> [`A/B.h`, `A/B.mm`]; anything else -> [tok]."""
	m = re.search(r"\.([A-Za-z]+)((?:/\.[A-Za-z]+)+)$", tok)
	if not m:
		return [tok]
	stem = tok[:m.start()]
	exts = re.findall(r"\.([A-Za-z]+)", m.group(0))
	return [stem + "." + e for e in exts]


def resolve_any(rel, doc_dir):
	"""(path, exact) for a path a document mentions — exact if the whole path resolved.

	`include/Buffer.h` is shorthand for `NppCore/include/Buffer.h`, which the sentence
	already named; the file exists and the prefix is prose. That is accepted, but counted,
	because a document that leans on shorthand everywhere is a document a reader has to
	guess at.
	"""
	p = resolve(rel, doc_dir)
	if p:
		return p, True
	for base in SOURCE_ROOTS:
		p = os.path.normpath(os.path.join(base, rel))
		if os.path.exists(p):
			return p, True
	base = os.path.basename(rel)
	if base in file_index():
		return file_index()[base][0], False
	return None, False


# The capture class .gitignore itself defines. `qa/**/*.png` and `qa/**/*.jpg` are
# ignored except for the keep-list of reference captures qa/phase82 measures —
# ~150 MB of per-phase photographs, and .gitignore's own words on a fresh clone:
# "a fresh clone has none until you do the runs. ... that is the correct verdict,
# not a broken repository." A PHASE_LOG entry or a PLATFORM_MAPPING row naming one
# is a historical record of a capture that existed and that the phase's README says
# how to remake; the machine's cleanup between 2026-12-15 and 2026-12-24 removed
# the on-disk copies, and a gate that demands them demands the 150 MB the
# repository deliberately does not carry. The test is git's own rule, asked per
# missing path — so a keep-list capture that goes missing still fails, as does
# every path outside the class, and the keep-list keeps exactly one home.
CAPTURE_EXT = (".png", ".jpg")


def git_ignores(rel):
	"""True when the port checkout's git says `rel` is an ignored path.

	Fail-closed: anything but a clean "ignored" answer is False, so a broken git
	or a missing checkout makes the gate stricter, never looser.
	"""
	try:
		r = subprocess.run(["git", "-C", PORT, "check-ignore", "-q", "--", rel],
		                   capture_output=True)
		return r.returncode == 0
	except (OSError, subprocess.SubprocessError):
		return False


def mode_links(argv):
	"""Every link and path a document points at resolves."""
	slugs = {}
	checked_links = 0
	checked_paths = 0
	shorthand = 0
	tolerated_captures = []
	for rel_doc in PROSE:
		path = os.path.join(PORT, rel_doc)
		if not os.path.exists(path):
			bad("%s does not exist (it is in PROSE)" % rel_doc)
			continue
		doc_dir = os.path.dirname(path)
		text = read(path)
		slugs[rel_doc] = set(gh_slug(m) for m in re.findall(r"^#{1,6}\s+(.*)$", text, re.M))
		for m in LINK_RE.finditer(text):
			target = m.group(2)
			checked_links += 1
			if target.startswith(("http://", "https://", "mailto:")):
				continue
			if target.startswith("#"):
				if target[1:] not in slugs[rel_doc]:
					bad("%s: anchor %s matches no heading in the file" % (rel_doc, target))
				continue
			filepart, _, anchor = target.partition("#")
			if filepart.startswith("/"):
				bad("%s: absolute link %s will not resolve on another checkout"
				    % (rel_doc, target))
				continue
			target_path = resolve(filepart, doc_dir)
			if not target_path:
				bad("%s: link %s resolves to nothing" % (rel_doc, target))
				continue
			if anchor and target_path.endswith(".md"):
				t = read(target_path)
				s = set(gh_slug(x) for x in re.findall(r"^#{1,6}\s+(.*)$", t, re.M))
				if anchor not in s:
					bad("%s: %s has no heading whose anchor is %r"
					    % (rel_doc, filepart, anchor))
		for m in PATH_RE.finditer(text):
			tok = m.group(1)
			if tok.endswith("/") or tok.startswith(RUNTIME_PREFIX + ABSOLUTE_OK):
				continue
			cands = expand_pair(tok)
			if not any(c.endswith(e) for c in cands for e in FILE_EXT):
				continue
			# A `file.cpp:123` citation is `cites`' business; here the file part only has
			# to be a real file, which is the same claim in weaker form.
			for cand in cands:
				head = cand.split(":")[0]
				if (head.startswith(RUNTIME_PREFIX + ABSOLUTE_OK) or head in EXAMPLE_PATHS
				    or head in EXTERNAL_PATHS
				    or os.path.basename(head) in SYSTEM_HEADERS
				    or os.path.basename(head) in RUNTIME_FILES):
					continue
				checked_paths += 1
				found, exact = resolve_any(head, doc_dir)
				if not found:
					if (head.startswith("qa/")
							and head.lower().endswith(CAPTURE_EXT)
							and git_ignores(head)):
						# The regenerable-capture class (see git_ignores' note):
						# tolerated, printed below, never failed.
						tolerated_captures.append((rel_doc, cand))
						continue
					bad("%s: `%s` is not a file in either checkout" % (rel_doc, cand))
				elif not exact:
					shorthand += 1
	if tolerated_captures:
		sys.stdout.write(
			"note:  %d reference(s) to regenerable captures tolerated — gitignored "
			"qa/ photographs, each printed for a person to judge, the way cites "
			"prints every unproved claim:\n" % len(tolerated_captures))
		for rel_doc, cand in tolerated_captures:
			sys.stdout.write("        %s: `%s`\n" % (rel_doc, cand))
	sys.stdout.write("links: %d markdown links, %d backticked paths across %d documents, "
	                 "%d of them named by basename only (the folder is in the sentence, "
	                 "not the path)\n" % (checked_links, checked_paths, len(PROSE),
	                                     shorthand))
	if checked_links < 15:
		bad("only %d markdown links found — the scanner, not the corpus, has probably "
		    "broken" % checked_links)
	elif tolerated_captures:
		good("every link and path resolves except the %d regenerable-capture "
		     "references the note above names" % len(tolerated_captures))
	else:
		good("every link and path resolves")
	return 1 if FAILURES else 0


# ---------------------------------------------------------------------------
# mode: cites
# ---------------------------------------------------------------------------

# `Sources/App/NppStatusBarView.h:36`, `Parameters.cpp:1329-1330`,
# `Notepad_plus.cpp:508`, `powerEditor/src/x.cpp:12`.
CITE_RE = re.compile(r"`([A-Za-z0-9_./+-]+?(?:\.(?:h|hpp|cpp|mm|c|rc|md|py|sh|tsv|txt)))"
                     r"(?::(\d+)(?:-(\d+))?)?`")


def line_cited(m):
	"""(first, last) for a citation's line range, or None if it cites no line."""
	if not m.group(2):
		return None
	lo = int(m.group(2))
	hi = int(m.group(3)) if m.group(3) else lo
	return (lo, hi) if hi >= lo else None


# Where a clause ends: a line, a table cell, a sentence, a semicolon, or a dash used as a
# break. A citation's clause is the shortest stretch of prose that can be *about* the file
# it names.
CLAUSE_END = re.compile(r"[\n|]|\.\s|\s—\s|;\s|:\s")


def clause_before(text, i):
	"""The text of the clause that contains position `i`, starting at its own beginning."""
	j = 0
	for m in CLAUSE_END.finditer(text, 0, i):
		j = m.end()
	return text[j:i]


def clause_of(text, start, end):
	"""The stretch of prose a citation is being made about.

	A table row is one statement — `| `NPPN_X` | `file.mm:120` | what happens |` cites the
	file *for* the code in the neighbouring cell — so a row is taken whole, and a cell is
	not a clause. In running prose the unit is shorter: the sentence, and a tail of 60
	characters, because the citation usually follows the thing it evidences.
	"""
	bol = text.rfind("\n", 0, start) + 1
	eol = text.find("\n", start)
	if eol < 0:
		eol = len(text)
	if text[bol:eol].lstrip().startswith("|"):
		return text[bol:eol]
	return clause_before(text, start) + text[start:end] + text[end:end + 60]


# The words that look like identifiers but prove nothing: prose, platform names, and the
# conventions the documents talk about rather than code that could move or be renamed.
STOPWORDS = {"nullptr", "true", "false", "const", "static", "void", "int32", "uint",
             "struct", "class", "return", "ifdef", "endif", "define", "ifdef", "https",
             "http", "utf8", "utf16", "utf32", "ascii", "macos", "windows", "win32",
             "cocoa", "appkit", "foundation", "xcode", "xcodgen", "xcodegen", "zsh",
             "python3", "bash", "cmake", "visual", "studio", "notepad", "phase",
             "section", "chapter", "example", "note", "notes", "table", "tables",
             "line", "lines", "file", "files", "name", "names", "code", "codes",
             "true", "false", "null", "none", "empty", "same", "both", "each", "every",
             "reference", "reference's", "port", "ports", "tier", "tiers", "phase",
             "phases", "work", "works", "done", "says", "said", "here", "there",
             "which", "that", "this", "with", "from", "into", "when", "then", "than"}


def mode_cites(argv):
	"""Every `file:line` citation resolves, and says what it claims."""
	checked = 0
	unranged = 0
	near = 0
	exact = 0
	system = 0
	external = 0
	examples = 0
	unproved = []
	for rel_doc in PROSE:
		path = os.path.join(PORT, rel_doc)
		if not os.path.exists(path):
			continue
		text = read(path)
		for m in CITE_RE.finditer(text):
			# A `X.h/.mm` pair citation is two files; the line number, if any, belongs to
			# whichever the sentence means, so it is checked against both and one hit is
			# enough — the same reading `links` uses.
			for cand in expand_pair(m.group(1)):
				if cand in EXAMPLE_NAMES or cand in EXAMPLE_PATHS:
					examples += 1
					continue
				if cand in EXTERNAL_PATHS:
					external += 1
					continue
				if os.path.basename(cand) in SYSTEM_HEADERS:
					system += 1
					continue
				targets = cite_targets(cand)
				if not targets:
					bad("%s: `%s` names no file in either checkout" % (rel_doc, cand))
					continue
				# A citation that writes a folder has claimed a path, and a path is a
				# checkable claim: the basename may exist while the folder is wrong, and
				# then the reader who follows it lands somewhere else.
				if "/" in cand and not exact_source(cand):
					bad("%s: `%s` is not a path in either checkout — %s does exist, so the "
					    "folder is what is wrong"
					    % (rel_doc, cand, os.path.relpath(targets[0], PORT)))
					continue
				checked += 1
				rng = line_cited(m)
				if rng is None:
					if m.group(2):
						bad("%s: `%s` has a reversed range" % (rel_doc, m.group(0)))
					else:
						unranged += 1
					continue
				lo, hi = rng
				ok = [t for t in targets if hi <= len(read(t).split("\n"))]
				if not ok:
					bad("%s: `%s` — %s has %d lines, so line %d is out of range"
					    % (rel_doc, m.group(0), os.path.relpath(targets[0], PORT),
					       len(read(targets[0]).split("\n")), hi))
					continue
				# The identifier check. A citation belongs to a clause, and the clause is
				# what the file is being cited for: this corpus names two things per
				# sentence — the Windows mechanism and the port's counterpart — and cites
				# one file, so a window wide enough to span sentences would test the
				# citation against words that belong to the other half of the comparison.
				# Inside one clause, at least one of the named identifiers must be in the
				# file; a name also counts with a prefix attached, since C identifiers are
				# usually qualified — `DARKMODECHANGED` is proved by `NPPN_DARKMODECHANGED`,
				# and `WinMain` by `_tWinMain`.
				clause = clause_of(text, m.start(), m.end())
				idents = [i for i in re.findall(r"`([A-Za-z_][A-Za-z0-9_]{3,})`", clause)
				          if i.lower() not in STOPWORDS]
				if not idents:
					continue
				pat = lambda i: r"(?<![A-Za-z0-9])" + re.escape(i) + r"(?![A-Za-z0-9])"
				hits = [i for i in idents
				        if any(re.search(pat(i), read(t)) for t in ok)]
				if not hits:
					unproved.append("%s: `%s` — the clause names %s, none of it in %s"
					                % (rel_doc, m.group(0),
					                   ", ".join("`%s`" % i for i in idents[:4]),
					                   os.path.relpath(ok[0], PORT)))
					continue
				near += 1
				body = "\n".join(read(ok[0]).split("\n")[max(0, lo - 6):hi + 5])
				if any(re.search(pat(i), body) for i in hits):
					exact += 1
	sys.stdout.write("citations: %d resolved (%d with no line number), %d of them name "
	                 "something in the file they cite — %d of those within 5 lines of the "
	                 "cited range — and %d name nothing; %d system headers, %d external "
	                 "files and %d example names excused by name\n"
	                 % (checked, unranged, near, exact, len(unproved), system, external,
	                    examples))
	shown = unproved if "--all" in argv else unproved[:NOTES_SHOWN]
	for note in shown:
		sys.stdout.write("note: %s\n" % note)
	if len(shown) < len(unproved):
		sys.stdout.write("note: … %d more (%s --all prints them)\n"
		                 % (len(unproved) - len(shown), "docs.py cites"))
	if checked < 200:
		bad("only %d citations checked — the scanner, not the corpus, has probably broken"
		    % checked)
	else:
		good("every citation resolves to a real file and a real line")
	if len(unproved) > PROVE_FLOOR:
		bad("%d citations name nothing in the file they cite (the floor is %d): a rename "
		    "or a move has gone through the documents" % (len(unproved), PROVE_FLOOR))
	else:
		good("%d of %d identifier claims proved; %d unproved, within the floor of %d "
		     "(each is printed above for a person to judge)"
		     % (near, near + len(unproved), len(unproved), PROVE_FLOOR))
	return 1 if FAILURES else 0


# ---------------------------------------------------------------------------
# mode: plugin
# ---------------------------------------------------------------------------

def mode_plugin(argv):
	"""The plugin guide's facts against the loader, the headers and the sample."""
	names = [n for (n, _w) in EXPORTS]

	# 1. the six the guide lists are exactly the six the loader resolves — in both
	#    products, because the guide's whole promise is that a Windows plugin's exports
	#    are the same symbols here.
	ref_lookups = [m.group(1) for m in
	               re.finditer(r'GetProcAddress\s*\(\s*[^,]+,\s*"([A-Za-z]+)"\s*\)',
	                           read(REF_MGR))]
	ref_lookups = [n for n in ref_lookups if not n.startswith("LEXILLA_")
	               and n not in ("AddDllDirectory", "GetModuleHandle")]
	port_lookups = [m.group(1) for m in
	                re.finditer(r'findSymbol\("([A-Za-z]+)"\)', read(PLUGINS_MGR))]
	for (label, looked) in (("the reference", ref_lookups), ("the port", port_lookups)):
		if sorted(looked) != sorted(names):
			bad("%s loader resolves %s, but the guide's export table says %s"
			    % (label, ", ".join(sorted(set(looked))) or "(nothing)",
			       ", ".join(sorted(names))))
		else:
			good("%s loader resolves exactly the guide's six: %s"
			     % (label, ", ".join(looked)))

	# 2. the sample plugin, which is what an author copies, defines all six.
	sample = read(SAMPLE_MM)
	missing = [n for n in names if not re.search(r"\b" + re.escape(n) + r"\s*\(", sample)]
	if missing:
		bad("SamplePlugin does not define %s — the guide's worked example is incomplete"
		    % ", ".join(missing))
	else:
		good("SamplePlugin defines all six exports")
	if re.search(r"\bgetInfo\s*\(", sample):
		bad("SamplePlugin defines `getInfo`, which the guide says the host never calls — "
		    "one of the two is wrong")

	# 3. the bundle layout the guide draws is the layout the loader walks.
	mgr = read(PLUGINS_MGR)
	for frag in ("Contents/MacOS", ".bundle"):
		if frag not in mgr:
			bad("the loader never mentions %r, but the guide's layout block draws it"
			    % frag)
	root, conf = plugin_dirs()
	if (root, conf) == ("?", "?"):
		bad("bootstrapPlugins' folder literals were not found — the layout block is "
		    "typed, not generated")
	else:
		good("the boot creates `<userPath>/%s/%s` for plugins and their settings"
		     % (root, conf))

	# 4. the config folder the guide promises is the one the host answers.
	if "NPPM_GETPLUGINSCONFIGDIR" not in read(DISPATCHER):
		bad("NPPM_GETPLUGINSCONFIGDIR is not served, but the guide tells authors to call it")
	else:
		good("NPPM_GETPLUGINSCONFIGDIR is served")

	# 5. the served-message counts the other documents quote, and §7.8's own promise: an
	#    id it lists as relayed must not be one the switch answers.
	ids = served_messages()
	zero = answered_zero_messages()
	api = read(os.path.join(DOCS, "PLUGIN_API.md"))
	stated = re.findall(r"(?:the port|port) serves (\d+)[^.]{0,60}?(\d+)", api)
	if not stated:
		bad("docs/PLUGIN_API.md no longer states how many NPPM_* ids the port serves, so "
		    "the guide's count has nothing to be cross-checked against")
	for (served_txt, relayed_txt) in stated:
		if int(served_txt) != len(ids):
			bad("docs/PLUGIN_API.md says the port serves %s ids, but the switch answers %d"
			    % (served_txt, len(ids)))
		elif int(relayed_txt) + int(served_txt) != 118:
			bad("docs/PLUGIN_API.md's served (%s) and relayed (%s) do not add up to the "
			    "reference's 118" % (served_txt, relayed_txt))
		else:
			good("docs/PLUGIN_API.md's served/relayed split (%s + %s) agrees with the "
			     "switch" % (served_txt, relayed_txt))
	# §7.8's table, read as the promise it is.
	seg = api[api.index("### 7.8"):api.index("## 8.")]
	relay_claimed = set()
	for line in seg.split("\n"):
		if not line.startswith("|") or "group" in line or "---" in line:
			continue
		cells = line.split("|")
		if len(cells) < 3:
			continue
		for n in re.findall(r"`([A-Za-z_][A-Za-z0-9_/*]*)`", cells[2]):
			if n.startswith("NPPM_") or "/" in n or "*" in n:
				relay_claimed.add(n if n.startswith("NPPM_") else "NPPM_" + n)
	both = sorted(n for n in relay_claimed if n in ids)
	if both:
		bad("docs/PLUGIN_API.md §7.8 lists %s as relayed, but the switch answers "
		    "them with behaviour" % ", ".join(both))
	else:
		good("docs/PLUGIN_API.md §7.8's %d relayed ids are all unserved, and the one "
		     "recognised-but-answered-0 id (%s) is in it"
		     % (len(relay_claimed), ", ".join(zero) or "none"))

	# 6. the target the guide tells an author to copy is a bundle, and is built with the
	#    app but never linked into it.
	proj = read(PROJECT_YML)
	m = re.search(r"^  NppSamplePlugin:\n((?:    .*\n|\n)*)", proj, re.M)
	if not m:
		bad("project.yml has no NppSamplePlugin target — the guide's build section is "
		    "unchecked")
	else:
		block = m.group(1)
		if "type: bundle" not in block:
			bad("project.yml's NppSamplePlugin target is not `type: bundle`, but the "
			    "guide tells authors to make one")
		else:
			good("project.yml builds NppSamplePlugin as a bundle, as the guide says")
		if "CODE_SIGNING_ALLOWED" not in block:
			bad("the sample target does not pin CODE_SIGNING_ALLOWED, which the guide's "
		        "build section depends on")

	# 7. the notification codes: every code that fires must be documented where the API is
	#    documented, and the count is measured against the reference's own header.
	#    docs/PLUGIN_API.md §5 lists the family in its own compact form — `READY` +1,
	#    `TBMODIFICATION` +2 — so a code counts when the document names it either way.
	codes = notified_codes()
	declared = declared_notifies()
	api_text = api
	for c in sorted(codes):
		if c not in api_text and c[len("NPPN_"):] not in api_text:
			bad("`%s` fires in the port but is not documented in docs/PLUGIN_API.md" % c)
	if not declared:
		bad("no NPPN_* declarations were found in %s — the notification count is "
		    "unchecked" % os.path.relpath(REF_MSGS, REF))
	else:
		good("%d of the reference's %d declared NPPN_* codes fire in the port, and every "
		     "one of them is documented" % (len(codes), len(declared)))
	return 1 if FAILURES else 0


# ---------------------------------------------------------------------------
# mode: coverage
# ---------------------------------------------------------------------------

def mode_coverage(argv):
	"""Every phase, menu, settings file and document is accounted for."""
	# 1. every document in docs/ is in the index, and every index entry is on disk.
	present = sorted(fn for fn in os.listdir(DOCS) if fn.endswith(".md"))
	indexed = sorted(os.path.basename(n) for n in DOC_WHY if n.startswith("docs/"))
	unindexed = [p for p in present if p not in indexed
	             and p not in ("README.md",)]
	if unindexed:
		bad("in docs/ but not in the guide's index: %s" % ", ".join(unindexed))
	else:
		good("all %d documents in docs/ are in the index" % len(present))
	for n in DOC_WHY:
		if not os.path.exists(os.path.join(PORT, n)):
			bad("the index names %s, which does not exist" % n)

	# 2. the README's own document table must be the same index. If the two lists drift,
	#    the first page a newcomer reads points somewhere other than where the work is.
	readme = read(os.path.join(PORT, "README.md"))
	missing_from_readme = [n for n in DOC_WHY
	                       if os.path.basename(n) not in readme]
	if missing_from_readme:
		bad("README.md does not mention %s" % ", ".join(missing_from_readme))
	else:
		good("README.md names every document the index names")

	# 3. a generated block that could not be written is a coverage hole; the block says
	#    so in words, so the words are the check.
	for fn in BLOCKS:
		path = os.path.join(PORT, fn)
		if not os.path.exists(path):
			bad("%s does not exist" % fn)
			continue
		for m in re.finditer(r"\*\*Missing [^*]*\*\*", read(path)):
			bad("%s: %s" % (fn, m.group(0)))

	# 4. every phase is documented (log owns the rule; coverage runs it so a single mode
	#    can answer "is anything missing?" without running the others).
	rows = log_rows()
	entries = log_entries()
	for (n, scope, status, line) in rows:
		if status == "✅" and n not in entries and not LANDS_RE.search(scope):
			bad("phase %d is ✅ with no entry (line %d)" % (n, line))

	# 5. the settings files.
	names = settings_files()
	unexplained = [n for n in names if n not in FILE_WHY]
	if unexplained:
		bad("settings files no document explains: %s" % ", ".join(unexplained))
	else:
		good("all %d settings files the port opens are explained" % len(names))

	# 6. the menus.
	unnamed = [name for (top, name, _rows) in menu_groups() if top not in MENU_WHY]
	if unnamed:
		bad("menus no document explains: %s" % ", ".join(unnamed))
	else:
		good("all %d top-level menus are explained" % len(menu_groups()))

	# 7. the status bar.
	text = read(STATUS_SRC)
	body = text[text.index("NppStatusPartDocType"):text.index("NppStatusPartCount")]
	parts = re.findall(r"(NppStatusPart[A-Za-z]+)\s*=\s*\d+", body)
	uncovered = [p for p in parts if p not in STATUS_DBL]
	if uncovered:
		bad("status-bar parts the guide does not cover: %s" % ", ".join(uncovered))
	else:
		good("all %d status-bar parts are covered" % len(parts))

	# 8. the harness family: a folder with a run.sh is a gate a reader will be sent to, so
	#    it has to explain itself.
	noreadme = []
	n_harness = 0
	for fn in sorted(os.listdir(os.path.join(PORT, "qa"))):
		if not re.match(r"^phase\d+$", fn):
			continue
		if not os.path.exists(os.path.join(PORT, "qa", fn, "run.sh")):
			continue
		n_harness += 1
		if not os.path.exists(os.path.join(PORT, "qa", fn, "README.md")):
			noreadme.append(fn)
	if noreadme:
		bad("harness folders with no README: %s" % ", ".join(noreadme))
	else:
		good("all %d harness folders explain themselves" % n_harness)
	return 1 if FAILURES else 0


# ---------------------------------------------------------------------------
# entry point
# ---------------------------------------------------------------------------

def main(argv):
	mode = argv[0] if argv else "guide"
	rest = argv[1:] if argv else []
	handlers = {"log": mode_log, "links": mode_links, "cites": mode_cites,
	            "guide": mode_guide, "plugin": mode_plugin, "coverage": mode_coverage}
	if mode in ("-h", "--help", "help"):
		sys.stdout.write(__doc__)
		return 0
	if mode not in handlers:
		sys.stderr.write("unknown mode %r (have: %s)\n"
		                 % (mode, " ".join(sorted(handlers))))
		return 2
	rc = handlers[mode](rest)
	if "--report" in rest and rc:
		sys.stdout.write("%d failure(s), reported without failing (--report)\n" % rc)
		return 0
	sys.stdout.write("%s: %s\n" % (mode, "PASS" if not FAILURES else "FAIL (%d)"
	                              % len(FAILURES)))
	return rc


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
