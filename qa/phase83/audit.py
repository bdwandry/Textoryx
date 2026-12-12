#!/usr/bin/env python3
"""The 1:1 audit. The question this project has been answering by hand for
eighty-two phases is one sentence: *is every piece of the Windows program either
ported, or replaced by a documented macOS equivalent?* Nobody had counted it.

Two ledgers answer it, and both are countable from the source rather than from
prose:

`NPPM_*` — the plugin-facing message surface. The reference publishes 118 of them
in `PowerEditor/src/MISC/PluginsManager/Notepad_plus_msgs.h` and keeps 114 more
`NPPM_INTERNAL_*` in `resource.h` for the host itself, which are out of scope here:
a plugin cannot send them, so answering them would not be plugin work. The port
defines its copy in `NppCore/include/NppNotepadPlusMsgs.h` and answers the ones it
answers in one `switch`. A
message that is **published but not served** is the dangerous third state: a plugin
asking it gets the reference's relay tail and a silent `FALSE`, so the plugin
misbehaves and nothing says why. That state is the reason this script exists.

Not every unanswered message is a gap, and the audit separates the kinds. Some the
reference's own comment marks `DEPRECATED`; some take or hand back a Windows handle
the reference's comment names, so there is no value to pass in; and some are
decisions **this port** made and states in `PORT_IMPOSSIBLE` below, because a
keyword scan of the reference's comment cannot write a sentence like "this program
is not running on Windows, so answering a Windows version number would send a plugin
down a code path this platform cannot walk". The scan stays as the fallback and the
table is consulted first, and a table entry whose message the dispatcher starts
serving fails the audit — a decision that outlived the code that made it is the same
lie by omission a stale ledger row is.

The count is deliberately unflattering. `docs/PLUGIN_API.md` has always said the
port answers 49 ids, generated from the dispatcher; this audit's first draft said 70
because it counted a message as answered if the port's source mentioned it anywhere,
and 21 of those mentions were comments describing what the port does *instead* of
the message. "The code talks about the API" and "the code implements the API" are
different claims, and a generated table is uniquely good at hiding the difference.

`PLATFORM_MAPPING.md` — the Win32-mechanism ledger, one row per mechanism, whose
Phase column carries the status markers. No row may
still say "planned": a row that is done must say so, and a row that will never be
done must carry the delta marker and name where the delta is documented.

Run `python3 qa/phase83/audit.py all` to write `golden/plugin-api.tsv` and
`golden/mapping.tsv` and print the verdicts, or `docs` to regenerate the
generated blocks in `docs/PLUGIN_API.md` and `docs/HANDOVER.md` from them.
"""

import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = os.path.dirname(os.path.dirname(HERE))
REF = os.path.join(os.path.dirname(PORT), "notepad-plus-plus")
GOLDEN = os.path.join(HERE, "golden")

MSG_HEADER = os.path.join(PORT, "NppCore/include/NppNotepadPlusMsgs.h")
MSG_REF = os.path.join(REF, "PowerEditor/src/MISC/PluginsManager/Notepad_plus_msgs.h")
# The other half of the reference's `NPPM_*` defines — and the reason this audit
# names its scope instead of claiming "all of them". Every one of these 114 is
# `NPPM_INTERNAL_*`: the host's own messages to itself, dispatched in
# `NppBigSwitch.cpp`, never sent by a plugin and absent from the published header.
# Auditing them as plugin API would inflate the gap with work that is not plugin work.
MSG_REF_INTERNAL = os.path.join(REF, "PowerEditor/src/resource.h")
MAPPING = os.path.join(PORT, "docs/PLATFORM_MAPPING.md")

# Where the port's code lives, for the one question this audit asks of the sources:
# does a message appear anywhere at all, which is what separates "the port never
# heard of it" from "the port wrote about it and did something else instead".
SRC_DIRS = [os.path.join(PORT, "Sources")]

# Phase 80 owns the parser of the dispatcher, so this audit asks it rather than
# writing a second one. `served_messages()` is the authority on what "answered"
# means: a `case` whose whole body is `return 0;` is *recognised, not served*,
# because a plugin asking that question gets the reference's answer to
# "the thing you asked for does not exist", which is not an implementation. Two
# parsers of one switch is how two documents end up claiming different coverage for
# the same code — and this audit's first draft did exactly that, counting the 20
# messages that appear only in a comment as answered and reporting 70 of 118.
sys.path.insert(0, os.path.join(PORT, "qa", "phase80"))
import docs as p80			# noqa: E402

DONE = "\u2705"		# done
PLANNED = "\U0001f51c"		# planned — illegal: planned work has a phase number
DELTA = "\U0001f6ab"		# no counterpart, and that is documented
PARTIAL = "\u23f3"		# done in part, and the missing part is a named open issue


def read(path):
	with open(path, encoding="utf-8", errors="replace") as fh:
		return fh.read()


def sources():
	"""Every Objective-C/C++ file under Sources/, as one string plus a name map."""
	text = {}
	for root in SRC_DIRS:
		for dirpath, _dirs, files in os.walk(root):
			for fn in sorted(files):
				if not fn.endswith((".mm", ".m", ".h", ".cpp")):
					continue
				p = os.path.join(dirpath, fn)
				text[os.path.relpath(p, PORT)] = read(p)
	return text


def ref_messages():
	"""Every NPPM_* the reference defines, with its line and its doc comment.

	The reference documents each message above its define, and the comment is what
	tells a Tier-2 "answer it the same way" from a Tier-4 "there is nothing to
	answer": `NPPM_GETWINDOWSVERSION` has no macOS meaning, `NPPM_ISDOCLISTSHOWN`
	has every one of them.
	"""
	lines = read(MSG_REF).split("\n")
	out = {}
	for i, line in enumerate(lines):
		m = re.search(r"#\s*define\s+(NPPM_[A-Z0-9_]+)", line)
		if not m:
			continue
		name = m.group(1)
		# The reference documents each message in the comment block that FOLLOWS its
		# define — `#define NPPM_DOCLISTDISABLEEXTCOLUMN (NPPMSG + 89)` and then "BOOL
		# NPPM_DOCLISTDISABLEEXTCOLUMN(0, BOOL disableOrNot) / Disable or enable
		# extension column of Document List / ... / Return TRUE". Reading above the
		# define instead, as this script did on its first run, hands every message its
		# predecessor's description, which is the kind of wrong-but-plausible data a
		# generated table is uniquely good at hiding.
		comment = []
		j = i + 1
		while j < len(lines):
			t = lines[j].strip()
			if not t:
				break
			if not t.startswith("//"):
				if comment:
					break
				j += 1
				continue
			comment.append(t.lstrip("/").strip())
			j += 1
		value = line.split(None, 2)[2].rstrip() if len(line.split(None, 2)) > 2 else ""
		out[name] = {"line": i + 1, "value": value, "doc": " ".join(comment)[:220]}
	return out


def internal_count():
	"""How many `NPPM_*` the reference keeps to itself, and the proof they are internal."""
	n_internal = 0
	n_other = []
	for line in read(MSG_REF_INTERNAL).split("\n"):
		m = re.search(r"#\s*define\s+(NPPM_[A-Z0-9_]+)", line)
		if not m:
			continue
		if m.group(1).startswith("NPPM_INTERNAL_"):
			n_internal += 1
		else:
			n_other.append(m.group(1))
	return n_internal, n_other


_REF_NAMES = None


def ref_names():
	"""The published `NPPM_*` names, so a mention has to be one of them to count."""
	global _REF_NAMES
	if _REF_NAMES is None:
		_REF_NAMES = set(ref_messages())
	return _REF_NAMES


def port_messages():
	"""What the port defines, and separately every name its code mentions at all."""
	defined = {}
	for i, line in enumerate(read(MSG_HEADER).split("\n"), 1):
		m = re.search(r"#\s*define\s+(NPPM_[A-Z0-9_]+)", line)
		if m:
			defined[m.group(1)] = i
	answered = set()
	for name, text in sources().items():
		for m in re.finditer(r"\bNPPM_[A-Z0-9_]+\b", text):
			answered.add(m.group(0))
	# the truncated tokens a comment can produce ("the NPPM_DMM* family") are not
	# messages, and counting them would invent names the reference never published
	answered = {n for n in answered if n in ref_names()}
	return defined, answered


def dispatched():
	"""Every `NPPM_*` with a `case` in the port, whether or not the case answers.

	A `case` that returns nothing is still a fact about the surface: it is the
	difference between a message that falls through to the plugin relay and one that
	stops there with a `FALSE`.
	"""
	out = set()
	for text in sources().values():
		for m in re.finditer(r"case\s+(NPPM_[A-Z0-9_]+)\s*:", text):
			out.add(m.group(1))
		for m in re.finditer(r"message\s*==\s*(NPPM_[A-Z0-9_]+)", text):
			out.add(m.group(1))
	return out


def classify(name, ref, defined, served, recognised, mentioned):
	"""The states a reference message can be in, in the order that matters.

	`served` is Phase 80's definition: a case that answers. `recognised` is a case
	that exists and answers nothing. `defined-only` means the port published the id
	and never handled it — the dangerous one, because the plugin's call reaches the
	relay tail and comes back `FALSE` with no trace. `unmentioned` means the port has
	never heard of it at all.
	"""
	if name in served:
		return "served"
	if name in recognised:
		return "recognised"
	if "DEPRECATED" in name:
		return "deprecated"
	if name in defined:
		return "defined-only"
	if name in mentioned:
		return "mentioned"
	return "unmentioned"


# The messages whose own description says there is nothing on macOS to answer
# them with. Each is a decision, not an oversight, and the handover says so with
# the reference's wording beside it.
WINDOWS_ONLY_KEYS = ("hwnd", "hmenu", "hicon", "hinstance", "windows version",
                     "gdi", "authenticode", "subclass", "win32", "illexer",
                     "ilserver")


def reference_deprecated(name, doc):
	"""Whether the reference deprecates *this* message rather than another one.

	`NPPM_ADDTOOLBARICON_FORDARKMODE` is the trap that taught the rule. Its own
	comment reads "Use NPPM_ADDTOOLBARICON_FORDARKMODE instead obsolete
	NPPM_ADDTOOLBARICON (DEPRECATED) which doesn't support the dark mode", so the
	word DEPRECATED is in its description and not one syllable of it is about the
	message that carries it. The first version of this rule asked only whether the
	word was present, and reported seven deprecated messages where the reference
	has six — and the seventh is the message plugins are told to migrate *to*.
	Matching the name is the reference's own convention (all six end in
	`_DEPRECATED`); matching the marker immediately after this message's own
	signature catches anything the convention misses.
	"""
	if name.endswith("_DEPRECATED"):
		return True
	d = doc or ""
	return bool(re.search(re.escape(name) + r"\s*\([^)]*\)\s*--\s*DEPRECATED", d)
	            or re.search(re.escape(name) + r"\s*\(DEPRECATED\)", d))


# The messages the reference publishes and THIS port can never answer, each with
# the reason in this port's own words.
#
# The table exists because a keyword scan of the reference's comment cannot write
# these sentences. `WINDOWS_ONLY_KEYS` finds the messages whose comment names a
# handle, which is most of them and none of the interesting ones:
# `NPPM_GETWINDOWSVERSION`'s comment says nothing a scan would catch, and
# `NPPM_GETEXTERNALLEXERAUTOINDENTMODE`'s is a paragraph about a lexer. Worse, a
# scan answers a question nobody asked: it says the WORDS in the reference's
# comment look Windows-shaped, when the decision a handover owes a reader is what
# THIS program would have to do and why it will not. So the scan stays as the
# fallback and the table is consulted first — and a message listed here that the
# dispatcher starts serving is an error, because a decision that outlived the code
# that made it is the same lie by omission this audit already fails a stale
# `stale`-flagged ledger row for.
PORT_IMPOSSIBLE = {
	"NPPM_ADDTOOLBARICON_FORDARKMODE":
		"the argument is a `toolbarIconsWithDarkMode` block of two `HICON`s, and the "
		"port's toolbar draws `NSImage`s it owns: there is no icon handle to hand it, "
		"and the icon set the user chose is the toolbar's decision, not a plugin's",
	"NPPM_CREATELEXER":
		"answers an `ILexer*` for the plugin to pass on to `SCI_SETILEXER`; this port's "
		"lexers are built into the application and reached through Lexilla's own "
		"create call, so there is no pointer of that shape to hand out",
	"NPPM_DARKMODESUBCLASSANDTHEME":
		"subclasses a window procedure and applies UxTheme to it; the port's dark mode "
		"is `NSAppearance` plus its own colour tables, and the colours a plugin can "
		"ask for are already answered by `NPPM_GETDARKMODECOLORS`",
	"NPPM_GETEXTERNALLEXERAUTOINDENTMODE":
		"reads the auto-indent mode of an EXTERNAL lexer, loaded through the "
		"reference's `LoadLibrary`-based external-lexer interface, which this port has "
		"no counterpart of. A stub is the trap here: the mode and the failure value "
		"are the same integer, so a stub would answer in a voice that reads as support",
	"NPPM_SETEXTERNALLEXERAUTOINDENTMODE":
		"the same interface, written to — there is no external lexer to write the mode "
		"onto, and a `TRUE` here would tell a plugin its setting took effect",
	"NPPM_GETWINDOWSVERSION":
		"answers a Windows version number. This program is not running on Windows, and "
		"inventing a number would send a plugin down a Windows code path that this "
		"platform cannot walk (docs/PLATFORM_MAPPING.md, \"Windows version\")",
}


def verdict(name, doc):
	"""Why a message the port does not answer is not answered.

	`deprecated` and `no-counterpart` are decisions the docs record.
	`port-impossible` is the same, stated by this port rather than read out of the
	reference's comment, and carries its reason in `PORT_IMPOSSIBLE`.
	`to-implement` is the gap, and the handover hands it over as such rather than
	letting a count of 70 stand in for a claim of 118.
	"""
	d = (doc or "").lower()
	if reference_deprecated(name, doc):
		return "deprecated"
	if name in PORT_IMPOSSIBLE:
		return "port-impossible"
	if any(k in d for k in WINDOWS_ONLY_KEYS):
		return "no-counterpart"
	return "to-implement"


def reason(name, v):
	"""The `why` of one row, in words this file owns.

	Kept out of the verdict because the verdict is a bucket name and a bucket name
	has to stay short enough to print in a summary line; the reason is what a
	reader of `docs/HANDOVER.md` actually wants, and it is the reason the decision
	table is worth keeping: the table's value is the sentences, not the counts.
	"""
	if name in PORT_IMPOSSIBLE:
		return PORT_IMPOSSIBLE[name]
	return {
		"served": "the dispatcher answers it",
		"recognised": "the `case` is there and answers the reference's failure value, "
		              "so nothing is relayed and nothing is answered",
		"deprecated": "the reference's own comment marks it DEPRECATED",
		"no-counterpart": "the reference's comment names a Windows handle or type this "
		                  "platform has no value for",
		"port-impossible": "",			# always the table's own sentence
		"to-implement": "no decision recorded: the port has the mechanism and has not "
		                "used it — this is the gap",
	}[v]



def bucket(r):
	"""One label per message, so the published surface partitions exactly.

	The audit stores two labels — what the dispatcher does with a message, and why
	not — and they can overlap: a message may have a `case` that answers nothing
	*and* a parameter this platform has no value for. `NPPM_GETMENUHANDLE` was such
	a row until Phase 87 served it, and its answer is still an `NSMenu *` where the
	reference's is an `HMENU`, so the two labels still describe it differently.
	Priority settles it: what the code does first, why second. A table whose rows
	overlap is how a surface of 118 messages ends up reporting 119, and this is the
	only place the priority is written: the handover's table and this file's summary
	both go through here, so the two can never disagree about which column a
	message is in.
	"""
	if r["state"] == "served":
		return "served"
	if r["state"] == "recognised":
		return "recognised"
	if r["verdict"] == "deprecated":
		return "deprecated"
	if r["verdict"] == "port-impossible":
		return "port-impossible"
	if r["verdict"] == "no-counterpart":
		return "no-counterpart"
	return "to-implement"


MSG_COLS = ["name", "ref_line", "defined", "served", "has_case", "state",
            "verdict", "reason", "doc"]
MAP_COLS = ["line", "kind", "mechanism", "status", "where"]


def audit_messages(bless=False):
	ref = ref_messages()
	defined, mentioned = port_messages()
	served = set(p80.served_messages())
	recognised = dispatched() - served
	rows = []
	for name in sorted(ref):
		state = classify(name, ref, defined, served, recognised, mentioned)
		rows.append({
			"name": name,
			"ref_line": str(ref[name]["line"]),
			"defined": "yes" if name in defined else "no",
			"served": "yes" if state == "served" else "no",
			"has_case": "yes" if state in ("served", "recognised") else "no",
			"state": state,
			"verdict": (verdict(name, ref[name]["doc"])
			            if state != "served" else "served"),
			"reason": "",			# filled below, once the verdict is known
			"doc": ref[name]["doc"].replace("\t", " ")[:160],
		})
	for r in rows:
		r["reason"] = reason(r["name"], r["verdict"]).replace("\t", " ")[:220]
	if bless:
		write_tsv(os.path.join(GOLDEN, "plugin-api.tsv"),
		          "The plugin-facing message surface: every NPPM_* the reference "
		          "publishes, whether the port defines it, whether the dispatcher "
		          "serves it, the verdict for the ones it does not, and the reason "
		          "in that verdict. The reason comes from PORT_IMPOSSIBLE when this "
		          "port made the decision itself and from the reference's own comment "
		          "otherwise, so the two kinds never look alike. Regenerate with "
		          "`python3 qa/phase83/audit.py messages --bless`. Run without "
		          "`--bless` and this table is the gate: the api-gap table in "
		          "docs/HANDOVER.md and the release notes' limits are generated from "
		          "it, so a message that starts or stops being served without the "
		          "documents changing fails the gate.",
		          MSG_COLS, rows)
	tally = {}
	for r in rows:
		tally[r["state"]] = tally.get(r["state"], 0) + 1
	return rows, tally


MECHANISM_HEADER = ("Windows mechanism", "macOS equivalent", "Phase", "Where")


def mapping_rows():
	"""Every data row of the mechanism ledger, and nothing else.

	`PLATFORM_MAPPING.md` holds three tables of the same four-column shape: the
	mechanism ledger this audit is about, the Tier-3 pixel-metric table (whose third
	column is a metric, not a phase), and the accessibility table. Reading all of them
	as mechanisms put 46 metric rows in the "no marker" column and made the audit's
	number meaningless. So a table counts only if its header row says
	`Windows mechanism | macOS equivalent | Phase | Where`, and the tables that were
	skipped are reported rather than quietly dropped.
	"""
	rows, tables, current = [], [], None
	lines = read(MAPPING).split("\n")
	for i, line in enumerate(lines, 1):
		if not line.startswith("|"):
			continue
		cells = [c.strip().replace("\\|", "|") for c in
		         re.split(r"(?<!\\)\|", line)[1:-1]]
		# A header row is one the NEXT row separates with `|---|`. Anything that
		# looks like a header and is not the mechanism header closes the current
		# table: without that, the pixel-metric table below the ledger kept adding
		# its rows to the ledger's count, and the audit's total was 608 for a ledger
		# of 563.
		sep = i < len(lines) and lines[i].startswith("|") and set(lines[i]) <= {"|", "-", " ", ":"}
		if sep:
			if tuple(cells) == MECHANISM_HEADER:
				current = {"header_line": i, "rows": 0, "title": "mechanism ledger"}
				tables.append(current)
			else:
				tables.append({"header_line": i, "rows": 0, "title": " / ".join(cells)})
				current = None
			continue
		if current is None or len(cells) != 4 or set("".join(cells)) <= {"-"}:
			continue
		current["rows"] += 1
		rows.append({"line": i, "mechanism": cells[0], "equivalent": cells[1],
		             "phase": cells[2], "where": cells[3]})
	return rows, tables


def audit_mapping():
	"""The ledger, and whether it keeps the promise its legend makes.

	Three rules, all of them born from what this file looked like when the audit was
	written:

	  * no row may carry `\U0001f51c` (planned). Planned work has a phase number: the
	    four gaps still open when the pipeline closed became Phases 84-87, so a
	    `\U0001f51c` here is either a stale marker — ten rows said so about work finished
	    in Phases 6 to 67 — or a promise nobody owns. Ten were stale; they now say what
	    they are, and anything genuinely unwritten gets a phase, not a marker.
	  * every row carries exactly one marker. `\u23f3` (partial) and `\U0001f6ab` (no
	    counterpart) are allowed, but only with the reason in the cell and a pointer to
	    where it is written down, because a gap that is not written down is a gap that
	    will be discovered by a user instead.
	  * `\u2705` may not hide a pending part. `\u270517 (persistence \U0001f51c43)` is a pending
	    row wearing a done badge, and that is how a ledger stays green for fifty phases.
	"""
	rows, _tables = mapping_rows()
	pending, partial, deltas, undecorated, done = [], [], [], [], 0
	for r in rows:
		cell = r["phase"]
		if PLANNED in cell:
			pending.append(r)
			continue
		if DONE in cell:
			done += 1
			continue
		if PARTIAL in cell:
			partial.append(r)
			continue
		if DELTA in cell:
			deltas.append(r)
			continue
		undecorated.append(r)
	unpointed = [r for r in partial + deltas
	             if "HANDOVER" not in r["phase"] and "documented" not in r["phase"].lower()]
	return rows, done, pending, partial, deltas, undecorated, unpointed


def where_exists(cell):
	"""Does the row's `Where` cell name something that actually exists?

	The cell is prose with backticked paths in it (`Sources/App/`,
	`NppCore/src/NppUpdater.cpp`, sometimes a reference file too). Anything that
	looks like a path and resolves in neither tree is a row that has rotted.
	"""
	found = 0
	for tok in re.findall(r"`([^`]+)`", cell):
		t = tok.strip()
		if "/" not in t and "." not in t:
			continue
		t = t.split(":")[0].split(" ")[0].rstrip("*")
		if not t or t.startswith("$") or t.startswith("<"):
			continue
		for base in (PORT, REF):
			cand = os.path.join(base, t)
			if os.path.exists(cand) or os.path.exists(os.path.join(base, t.rstrip("/"))):
				found += 1
				break
	return found


def write_tsv(path, what, cols, rows, by="qa/phase83/audit.py"):
	os.makedirs(os.path.dirname(path), exist_ok=True)
	tmp = path + ".new"
	with open(tmp, "w", encoding="utf-8") as fh:
		# The generator is named, because a golden table's first question is which
		# tool rewrites it — and `release.py` writes some of these through this
		# function, so the name has to be passed rather than asserted.
		fh.write("# %s — generated by %s. %s\n"
		         % (os.path.relpath(path, PORT), by, what))
		fh.write("\t".join(cols) + "\n")
		for r in rows:
			fh.write("\t".join(r[c] for c in cols) + "\n")
	os.replace(tmp, path)


def read_tsv(path):
	cols, rows = None, []
	for line in open(path, encoding="utf-8"):
		if line.startswith("#"):
			continue
		fields = line.rstrip("\n").split("\t")
		if cols is None:
			cols = fields
			continue
		rows.append(dict(zip(cols, fields)))
	return rows


def diff_tsv(path, cols, rows):
	"""Compare `rows` with the golden at `path`; return the differences.

	Without `--bless` the audit is a gate rather than a report: the numbers in
	`docs/HANDOVER.md` and `docs/RELEASE_NOTES.md` are only trustworthy if a change to
	the thing they count is impossible to make quietly. Drift in either direction is a
	failure — a gap that got closed but is still advertised is as wrong as one that
	grew in silence, and the second kind is the one that hurts.
	"""
	if not os.path.exists(path):
		return ["no golden at %s — run with --bless" % os.path.relpath(path, PORT)]
	want = read_tsv(path)
	got = [{k: v for k, v in r.items() if k in cols} for r in rows]
	if len(want) != len(got):
		return ["%s has %d rows, the sources say %d"
		        % (os.path.relpath(path, PORT), len(want), len(got))]
	out = []
	for a, b in zip(want, got):
		for c in cols:
			if a.get(c) != b.get(c):
				out.append("%s: %s was %r, now %r"
				           % (b.get("name") or b.get("line"), c, a.get(c), b.get(c)))
	return out


def main(argv):
	what = argv[0] if argv else "all"
	bless = "--bless" in argv
	if what in ("all", "messages"):
		rows, tally = audit_messages(bless=bless)
		n_internal, n_other = internal_count()
		print("the plugin-facing message surface (%d messages the reference defines"
		      " in %s%s)"
		      % (len(rows), os.path.relpath(MSG_REF, REF),
		         ", plus %d NPPM_INTERNAL_* in resource.h that are not plugin API"
		         % n_internal if n_internal else ""))
		if n_other:
			print("   note: %d define(s) in resource.h are NOT internal: %s"
			      % (len(n_other), ", ".join(n_other)))
		for state in ("served", "recognised", "deprecated", "defined-only",
		              "mentioned", "unmentioned"):
			if state in tally:
				print("   %-14s %d" % (state, tally[state]))
		# The same disjoint buckets the handover's table prints, from the
		# same rule — a summary that decomposes the surface differently from the
		# table beside it is how two green numbers start meaning different things.
		gap = {}
		for r in rows:
			b = bucket(r)
			gap[b] = gap.get(b, 0) + 1
		if sum(gap.values()) != len(rows):
			print("   FAIL the buckets do not partition the surface: %d rows in %s"
			      % (sum(gap.values()), ", ".join("%s=%d" % kv
			                                for kv in sorted(gap.items()))),
			      file=sys.stderr)
			return 1
		# A message this port decided it can never answer, that the dispatcher now
		# answers anyway. The decision is the kind that stays true when the code
		# moves — `NPPM_GETDARKMODECOLORS` was added to the switch in Phase 86 while
		# `NPPM_DARKMODESUBCLASSANDTHEME` next to it stays impossible — so a row that
		# outlives its reason would keep a served message in the "cannot be done"
		# column forever, which is the same lie by omission this audit fails a stale
		# ledger row for.
		answered = [r["name"] for r in rows
		            if r["name"] in PORT_IMPOSSIBLE and r["state"] == "served"]
		if answered:
			print("   FAIL %d message(s) the decision table calls impossible are "
			      "served by the dispatcher: %s. Delete them from PORT_IMPOSSIBLE "
			      "and re-measure the documents."
			      % (len(answered), ", ".join(answered)), file=sys.stderr)
			return 1
		print("   the surface, one bucket per message:")
		for v in ("served", "recognised", "to-implement", "deprecated",
		          "port-impossible", "no-counterpart"):
			if v in gap:
				print("      %-16s %d" % (v, gap[v]))
		# The lists below are the same rows the counts above just counted, so they
		# filter on `bucket`, not on `verdict`. The two are not the same field: a
		# message whose parameter this platform has no value for but which the
		# dispatcher answers anyway has a `no-counterpart` verdict and a `served`
		# bucket, which is what `NPPM_GETMENUHANDLE` looks like since Phase 87 — it
		# answers the `NSMenu *` that is the menu. Listing such a row under "no
		# counterpart" beside a count that does not include it is how a reader
		# starts adding up 119 messages.
		for title, v in (("\n   the gap — the port has the mechanism and has not "
		                  "used it:", "to-implement"),
		                 ("\n   the decisions this port made itself, not read out "
		                  "of the reference's comment:", "port-impossible"),
		                 ("\n   the reference's own wording says why:",
		                  "no-counterpart")):
			said = [r for r in rows if bucket(r) == v]
			if not said:
				continue
			print(title)
			for r in said:
				why = (r["reason"] if v == "port-impossible" else r["doc"])[:110]
				print("     %-44s %s" % (r["name"], why))
		if not bless:
			bad = diff_tsv(os.path.join(GOLDEN, "plugin-api.tsv"), MSG_COLS, rows)
			for b in bad[:24]:
				print("   DRIFT %s" % b, file=sys.stderr)
			if len(bad) > 24:
				print("   ... and %d more" % (len(bad) - 24), file=sys.stderr)
			if bad:
				print("   the surface moved: %d difference(s). Re-measure the "
				      "documents (`python3 qa/phase83/release.py docs --write`), and "
				      "re-bless only if the documents are right." % len(bad),
				      file=sys.stderr)
				return 1
		if what == "messages":
			return 0
	if what in ("all", "mapping"):
		(rows, done, pending, partial, deltas, undecorated,
		 unpointed) = audit_mapping()
		_rows, tables = mapping_rows()
		print("\nthe Win32-mechanism ledger: %d rows (header line %s)"
		      % (len(rows), [t["header_line"] for t in tables if t["title"] == "mechanism ledger"]))
		for t in tables:
			if t["title"] != "mechanism ledger":
				print("   skipped the table at line %-5d (%d row(s)): %s"
				      % (t["header_line"], t["rows"], t["title"][:60]))
		if undecorated:
			print("   note: %d row(s) carry no marker at all — the ledger's legend "
			      "promises one per row" % len(undecorated))
		print("   %-14s %d" % ("done", done))
		print("   %-14s %d" % ("partial", len(partial)))
		print("   %-14s %d" % ("no counterpart", len(deltas)))
		print("   %-14s %d" % ("STILL PLANNED", len(pending)))
		print("   %-14s %d" % ("no marker", len(undecorated)))
		print("   %-14s %d" % ("unpointed", len(unpointed)))
		for label, group in (("planned", pending), ("unmarked", undecorated),
		                     ("unpointed", unpointed)):
			for r in group:
				print("     %-9s line %-5d %-26s %s"
				      % (label, r["line"], r["phase"][:26], r["mechanism"][:56]))
		if bless:
			write_tsv(os.path.join(GOLDEN, "mapping.tsv"),
			          "Every row of the Win32-mechanism ledger that is not simply "
			          "done: the partial ones and the ones with no counterpart, with "
			          "the reason the ledger itself gives. `python3 qa/phase83/audit.py "
			          "mapping --bless`. This is what `docs/HANDOVER.md`'s open-issues "
			          "table is generated from.",
			          MAP_COLS,
			          [{"line": str(r["line"]),
			            "kind": "partial" if PARTIAL in r["phase"] else "no-counterpart",
			            "mechanism": r["mechanism"].replace("\t", " "),
			            "status": r["phase"].replace("\t", " "),
			            "where": r["where"].replace("\t", " ")}
			           for r in partial + deltas])
		if bless:
			# Blessing does not excuse the ledger: it re-measures it, and still fails
			# a row that is planned, unmarked, or unpointed.
			return 1 if (pending or undecorated or unpointed) else 0
		bad = diff_tsv(os.path.join(GOLDEN, "mapping.tsv"), MAP_COLS,
		               [{"line": str(r["line"]),
		                 "kind": ("partial" if PARTIAL in r["phase"]
		                          else "no-counterpart"),
		                 "mechanism": r["mechanism"].replace("\t", " "),
		                 "status": r["phase"].replace("\t", " "),
		                 "where": r["where"].replace("\t", " ")}
		                for r in partial + deltas])
		for b in bad[:24]:
			print("   DRIFT %s" % b, file=sys.stderr)
		if bad:
			print("   the ledger's open issues moved: %d difference(s)" % len(bad),
			      file=sys.stderr)
			return 1
		return 1 if (pending or undecorated or unpointed) else 0
	return 0


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
