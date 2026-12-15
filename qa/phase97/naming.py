#!/usr/bin/env python3
"""naming.py — the two halves of the Textoryx naming rule (Phase 97).

    identity <dump> [--golden TSV] [--settings-dir PATH]
        the identity one launch reported, against what the product is supposed to
        call itself. `NPP_QA_P97_IDENTITY_DUMP=<file>` makes the application write
        the dump (Sources/App/AppDelegate.mm's `_qa97DumpIdentity`): the seam, the
        bundle's own Info.plist, the Services verb, the title bar, the menu rows the
        rebrand touched and the five that name the upstream project's pages.

    strings [--golden TSV]
        every product-naming string literal in the port's own sources, against the
        list of the ones that keep the reference's name on purpose.

Both commands enforce one rule, stated in `NppCore/include/NppProductName.h`:

    a string that means *this application* says Textoryx;
    a string that names the Windows program keeps Notepad++'s name.

The rule is a two-sided check on purpose. Checking only "no stray Notepad++" would
pass a build where the Help menu had been renamed to Textoryx too — and then the
row called "Textoryx Home" would open notepad-plus-plus.org. Checking only "the
renamed rows are renamed" would pass a build where the settings folder had quietly
gone back to the old name.

The golden tables are the expectation; the code is the fact. Nothing here types a
product name: `Textoryx` and `Notepad++` are read from the seam header, so the
gate cannot drift from the product it gates.
"""
import argparse
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = os.path.dirname(os.path.dirname(HERE))
GOLDEN = os.path.join(HERE, "golden")

FAILURES = []


def bad(msg):
	FAILURES.append(msg)
	print("FAIL: %s" % msg, file=sys.stderr)


def good(msg):
	print("  OK   \t%s" % msg)


def note(msg):
	print("  note \t%s" % msg)


def seam_names():
	"""(product, reference) — read from the seam, not typed here.

	`NppProductName.h` is the one place the product's name is written in the tree;
	a gate that spelled it out again could stay green while the product renamed
	itself. The reference's name is the seam's own constant's twin and is pinned
	here on purpose: it is the *other* product's name, and it does not change when
	this one does.
	"""
	path = os.path.join(PORT, "NppCore", "include", "NppProductName.h")
	product = settings = None
	for line in open(path, encoding="utf-8"):
		m = re.match(r'\s*inline constexpr const wchar_t\* NppProductName\s*=\s*L"([^"]+)"', line)
		if m:
			product = m.group(1)
		m = re.match(r'\s*inline constexpr const wchar_t\* NppSettingsFolderName\s*=\s*L"([^"]+)"', line)
		if m:
			settings = m.group(1)
	if not product or not settings:
		raise SystemExit("NppProductName / NppSettingsFolderName are not readable in %s" % path)
	return product, settings, "Notepad++"


# ---------------------------------------------------------------------------
# mode: identity
# ---------------------------------------------------------------------------

KINDS = ("product", "upstream", "both", "absent", "neutral")


def read_tsv(path):
	rows = []
	for line in open(path, encoding="utf-8"):
		if not line.strip() or line.startswith("#"):
			continue
		rows.append(line.rstrip("\n").split("\t"))
	return rows


def mode_identity(argv):
	product, _settings, reference = seam_names()
	dump_path = argv.identity_dump
	if not os.path.exists(dump_path):
		bad("no identity dump at %s — launch the app with "
		    "NPP_QA_P97_IDENTITY_DUMP=<file>" % dump_path)
		return 1
	golden_path = argv.golden or os.path.join(GOLDEN, "identity.tsv")

	got = {}
	for row in read_tsv(dump_path):
		if len(row) != 2:
			bad("%s: expected key<TAB>value, got %d column(s): %r"
			    % (dump_path, len(row), row))
			continue
		got[row[0]] = row[1]

	want = {}
	for row in read_tsv(golden_path):
		if len(row) != 3:
			bad("%s: expected key<TAB>kind<TAB>expected, got %d column(s): %r"
			    % (golden_path, len(row), row))
			continue
		want[row[0]] = (row[1], row[2])

	# The two lists have to be the same list. A key the dump has and the table
	# does not is a place the product says its name that nobody wrote down; a key
	# the table has and the dump does not is a check that stopped checking.
	for key in sorted(set(got) - set(want)):
		bad("the dump reports %r (%r) and golden/identity.tsv has no row for it — "
		    "a new place the product names itself is a new claim" % (key, got[key]))
	for key in sorted(set(want) - set(got)):
		bad("golden/identity.tsv expects %r and the dump does not report it — the "
		    "seam stopped saying it, or the launch died before the dump" % key)

	named_product = named_upstream = 0
	for key in sorted(want):
		if key not in got:
			continue
		kind, expected = want[key]
		if kind not in KINDS:
			bad("%s: kind %r is not one of %s" % (key, kind, ", ".join(KINDS)))
			continue
		value = got[key]
		if argv.settings_dir:
			expected = expected.replace("%SETTINGS_DIR%", argv.settings_dir)
		# `-` is how the table spells "there is nothing here" (see the kind=absent
		# check below) — a trailing tab is what an empty third column actually is, and
		# `git diff --check` is right that it should not be in a file. The comparison
		# has to read the dash the same way the validator does, or the honest spelling
		# of an absent row fails the run that writes it.
		if expected == "-":
			expected = ""
		if value != expected:
			bad("%s: the launch says %r, the table says %r" % (key, value, expected))
			continue
		lower = value.lower()
		if kind == "product":
			named_product += 1
			if product.lower() not in lower:
				bad("%s: kind=product but %r is not in it" % (key, product))
			if reference in value:
				bad("%s: kind=product and %r is in it — the row means this "
				    "application, so it must not name the Windows one" % (key, reference))
		elif kind == "upstream":
			named_upstream += 1
			if reference not in value:
				bad("%s: kind=upstream but %r is not in it" % (key, reference))
			if product.lower() in lower:
				bad("%s: kind=upstream and %r is in it — the row opens the upstream "
				    "project's page, so renaming it would misdescribe what it opens"
				    % (key, product))
		elif kind == "both":
			if reference not in value or product.lower() not in lower:
				bad("%s: kind=both must name both products (it is the sentence that "
				    "says what this one is a port of)" % key)
		elif kind == "absent":
			# `-` rather than an empty field: a trailing tab is load-bearing in a table
			# nobody looks at, and `git diff --check` is right that it should go
			if value not in ("", "-"):
				bad("%s: kind=absent must be `-` (or empty), got %r" % (key, value))

	if not FAILURES:
		good("%d rows, %d naming this product, %d naming the upstream project, "
		     "and every one of them agrees with the seam and the table"
		     % (len(want), named_product, named_upstream))
	return 1 if FAILURES else 0


# ---------------------------------------------------------------------------
# mode: strings
# ---------------------------------------------------------------------------

# The tokens that name the reference's product, in every capitalisation the tree
# uses. `NOTEPAD++` is the Authenticode publisher name, `notepad++` the module
# name persisted in config.xml; both are the same name in a different case, and
# both are why the token list is longer than one word.
TOKENS = ("Notepad++", "notepad++", "NOTEPAD++", "NotepadPlusPlus", "notepadpp")

# The source roots the rule covers: the port's own code. `Vendor/`, `scintilla/`
# and `lexilla/` are someone else's, and `docs/` and `qa/` are prose and harnesses
# where the reference's name is the point of the sentence.
#
# `Info.plist` is in scope because Launch Services, the Finder and the Services menu
# read it: it is the one non-code file whose strings are the product's identity.
# `.entitlements` and `project.yml` are not — every `Notepad++` in them is prose
# about the reference, and the values of theirs that matter are artifact names, which
# `qa/phase81` and `qa/phase83` gate as artifact names.
SOURCE_ROOTS = ("Sources", "NppCore", "SamplePlugin", "TestPlugin")
SOURCE_EXT = (".mm", ".m", ".h", ".hpp", ".cpp", ".cxx", ".c", ".plist")

# A literal, on the heuristic the port's own inventory uses: the token sits behind
# an odd number of double quotes on its line, which puts it inside a quoted
# region. Line comments and trailing comments are handled by the same count,
# because a `//` comment after a literal leaves an even count before the token.
def literals(path):
	"""[(line, token, normalized text)] for every product-naming literal in a file."""
	out = []
	text = open(path, encoding="utf-8", errors="replace").read()
	for n, line in enumerate(text.split("\n"), 1):
		stripped = line.strip()
		if stripped.startswith(("//", "*", "/*")):
			continue
		for tok in TOKENS:
			start = 0
			while True:
				i = line.find(tok, start)
				if i < 0:
					break
				start = i + 1
				if line.count('"', 0, i) % 2 == 1:
					out.append((n, tok, re.sub(r"\s+", " ", stripped)))
	return out


def inventory():
	hits = {}
	paths = subprocess.run(["git", "-C", PORT, "ls-files", "-z"],
	                       capture_output=True, text=True, check=True).stdout.split("\0")
	for f in (p for p in paths if p):
		if not f.startswith(SOURCE_ROOTS) or not f.endswith(SOURCE_EXT):
			continue
		for _n, tok, text in literals(os.path.join(PORT, f)):
			hits.setdefault((f, text), [0, tok])
			hits[(f, text)][0] += 1
	return hits


def mode_strings(argv):
	product, _settings, reference = seam_names()
	golden_path = argv.golden or os.path.join(GOLDEN, "keep.tsv")
	hits = inventory()
	wanted = {}
	for row in read_tsv(golden_path):
		if len(row) != 4:
			bad("%s: expected path<TAB>text<TAB>count<TAB>reason, got %d column(s): %r"
			    % (golden_path, len(row), row))
			continue
		wanted[(row[0], row[1])] = (int(row[2]), row[3])

	total = sum(n for n, _ in hits.values())
	for key in sorted(set(hits) - set(wanted)):
		bad("%s names %s in a string literal (%d time(s)) and golden/keep.tsv does "
		    "not have it — either the string means this application and says "
		    "%s, or it names the Windows program and belongs in the keep-list with "
		    "its reason: %s" % (key[0], reference, hits[key][0], product, key[1]))
	for key in sorted(set(wanted) - set(hits)):
		bad("golden/keep.tsv keeps %r in %s and nothing matches it any more — a "
		    "keep entry that protects nothing is a keep entry nobody needs"
		    % (key[1], key[0]))
	for key in sorted(set(hits) & set(wanted)):
		want_n, _why = wanted[key]
		got_n = hits[key][0]
		if got_n != want_n:
			bad("%s: %d occurrence(s) of %r, the table pins %d — %s"
			    % (key[0], got_n, key[1], want_n, _why))

	if not FAILURES:
		good("%d literal(s) in %d file(s) name %s, and every one of them is on the "
		     "keep-list with a reason" % (total, len({f for f, _ in hits}), reference))
	return 1 if FAILURES else 0


# ---------------------------------------------------------------------------
# mode: selectors
# ---------------------------------------------------------------------------

# How a probe addresses a running application through the accessibility API.
#
# System Events accepts two kinds of answer and they are not equally good. A NAME
# (`process "Textoryx"`, `whose name is "Textoryx"`) is a display string: it is
# CFBundleName, it is localizable, and it is exactly the thing this phase exists to
# change. An IDENTIFIER (`whose bundle identifier is "org.textoryx.macos"`) is the
# application's identity, and it is the row golden/identity.tsv calls
# `bundle-identifier`.
#
# The name form cost the port nine false failures on the day of the rename. Five
# probes in qa/phase70 and qa/phase71 said `process "Notepad++"`; the product became
# Textoryx; every one of them then answered "no-process" for an application that was
# running and drawing windows, and Phase 70's headline became "the window never
# appeared". Nothing failed loudly, because "no such process" is a legitimate answer
# to a probe that is waiting for the app to start: the harness's own retry loop is
# built on it. That is what makes this class of residue worth a gate rather than a
# fix — a name that stops matching does not look like a bug in the probe, it looks
# like a bug in the application, and the diagnosis sends somebody to read code that
# is fine.
SELECTOR_KINDS = (
	# (kind, pattern, can_be_a_variable)
	("process name", re.compile(r'process\s+"([^"]*)"'), False),
	("process name", re.compile(r'\bname\s+is\s+"([^"]*)"'), False),
	("bundle identifier", re.compile(r'bundle\s+identifier\s+is\s+"([^"]*)"'), False),
)

# The same selectors when the target is a variable rather than a literal, and ONLY
# in .applescript. The distinction is not fussiness: `name is X` with a bare X is
# ordinary English, and matching it across the tree produced 74 hits on words like
# `the`, `read` and `Dock` in comments and messages. A gate that cries wolf at 74
# non-selectors is a gate that gets ignored, which is the same as having no gate.
# AppleScript is a grammar, its prose lives in `--` comments (already skipped), and
# there `name is X` means a comparison and nothing else.
SELECTOR_KINDS_VARIABLE = (
	("bundle identifier", re.compile(r'bundle\s+identifier\s+is\s+([A-Za-z_]\w*)'), True),
	("process name", re.compile(r'\bname\s+is\s+([A-Za-z_]\w*)'), True),
	("process name", re.compile(r'process\s+([A-Za-z_]\w*)'), True),
)

# AppleScript's own words, which the shape `process <word>` catches before the real
# target: `first process whose bundle identifier is portId` is one selector, and a
# matcher that reads `whose` out of it invents a process nobody addresses.
APPLESCRIPT_WORDS = {"whose", "whose", "with", "that", "which", "where", "whose",
                     "its", "every", "first", "last", "all", "each", "in", "of",
                     "is", "and", "or", "not", "the", "to", "as"}

# `set portId to "org.textoryx.macos"` — what a bare identifier resolves against.
SET_TO = re.compile(r'\bset\s+([A-Za-z_]\w*)\s+to\s+"([^"]*)"')


# Processes a probe legitimately addresses by name, because they are not this product
# and no rename of this product can change that: the Dock whose tiles are counted,
# the app whose menu bar is clicked, Finder. Naming the window system's own agents is
# how you ask the window system something.
NEUTRAL_PROCESSES = {"System Events", "Dock", "Finder", "Window Server", "loginwindow",
                     "CoreServicesUIAgent", "UserNotificationCenter", "NotificationCenter"}

# Where a selector can hide: the probes themselves, the shell that calls them, the
# Python that calls them, and the Objective-C that answers the accessibility API.
SELECTOR_SUFFIXES = (".applescript", ".sh", ".py", ".mm")


def selectors(port):
    """Every accessibility selector in the harnesses, as (path, line, kind, value).

    A bare identifier is resolved against the file's own `set X to "Y"`, because the
    port's probes name the application once per file and refer to it by variable
    afterwards. A name that cannot be resolved is reported as `unbound:<name>` rather
    than skipped: a selector whose target cannot be worked out is exactly the thing a
    gate should refuse to guess about, and the failure names the file and line.
    """
    out = []
    for root, dirs, files in os.walk(port):
        dirs[:] = [d for d in dirs if d not in ("build", ".git", "Vendor", "scintilla",
                                                "lexilla", "win32", "x64")]
        for f in sorted(files):
            if not f.endswith(SELECTOR_SUFFIXES):
                continue
            path = os.path.join(root, f)
            if os.path.abspath(path) == os.path.abspath(__file__):
                # The gate quotes the patterns it forbids — in its messages and in the
                # regexes above — so scanning it finds descriptions of selectors and
                # reports them as selectors. Excluding this one file is what lets the
                # gate talk about what it forbids without forbidding itself.
                continue
            try:
                text = open(path, encoding="utf-8", errors="replace").read()
            except OSError:
                continue
            bindings = dict(SET_TO.findall(text))
            kinds = list(SELECTOR_KINDS)
            if f.endswith(".applescript"):
                kinds += list(SELECTOR_KINDS_VARIABLE)
            rel = os.path.relpath(path, port)
            for no, line in enumerate(text.splitlines(), 1):
                if line.lstrip().startswith("--") or line.lstrip().startswith("#"):
                    continue          # a comment ABOUT a selector is not one
                for kind, rx, is_var in kinds:
                    for m in rx.finditer(line):
                        value = m.group(1)
                        if is_var:
                            if value in APPLESCRIPT_WORDS:
                                continue
                            if value not in bindings:
                                value = "unbound:" + value
                            else:
                                value = bindings[value]
                        out.append((rel, no, kind, value))
    return out


SELECTOR_COLS = ("path", "value", "count", "reason")


def mode_selectors(argv):
	"""Every process a harness addresses through the accessibility API, and HOW.

	Two rules, and the second is the reason the first was not enough on its own:

	  a selector that addresses THIS product must use its bundle identifier. A
	  process name is CFBundleName, which is what this phase changes.

	  a selector that addresses some OTHER application by name is allowed — the
	  Windows reference inside the owner's CrossOver bottle is `notepad++.exe` and
	  has no macOS identity to name — but it must be in golden/selectors.tsv with
	  the reason, exactly like the literals in golden/keep.tsv. Without that the
	  first rule passes vacuously: `process "Notepad++"` in a port-side probe is
	  not naming the product, so a rule about the product's name waves it through,
	  and that is precisely the selector that broke nine checks on the day of the
	  rename. The list is what turns "not this product's name" into "a name someone
	  looked at and justified".
	"""
	product, _settings, reference = seam_names()
	identity_path = argv.identity_golden or os.path.join(GOLDEN, "identity.tsv")
	want_id = None
	for row in read_tsv(identity_path):
		if len(row) == 3 and row[0] == "bundle-identifier" and row[1] == "product":
			want_id = row[2]
	if not want_id:
		bad("%s has no `bundle-identifier<TAB>product<TAB>...` row, so this gate has "
			"no expected identity to check against" % identity_path)
		return 1

	golden_path = argv.golden or os.path.join(GOLDEN, "selectors.tsv")
	found = selectors(PORT)
	neutral = [x for x in found if x[3] in NEUTRAL_PROCESSES]
	ided = [x for x in found if x[2] == "bundle identifier" and x[3] not in NEUTRAL_PROCESSES]
	named = [x for x in found if x[2] == "process name" and x[3] not in NEUTRAL_PROCESSES]

	for path, no, kind, value in ided:
		if value != want_id:
			bad("%s:%d selects bundle identifier %r, and golden/identity.tsv says the "
				"product's is %r. One of them is stale: if the identifier moved, this "
				"probe is blind to the application it is watching; if it did not, the "
				"golden is wrong about the bundle." % (path, no, value, want_id))
	if not ided:
		bad("no harness addresses the port by bundle identifier at all — the probes "
			"that watch the running application address it by name again, which is "
			"the failure this step exists to prevent")

	# the name-based selectors, against the keep-list
	hits = {}
	for path, _no, _kind, value in named:
		hits.setdefault((path, value), []).append(_no)
	if argv.bless:
		# rows only, and every reason a placeholder: the table's prose is written by
		# a person, not generated, which is the rule this whole phase is built on
		with open(golden_path, "w", encoding="utf-8") as fh:
			for (path, value) in sorted(hits):
				fh.write("%s\t%s\t%d\tREASON\n" % (path, value, len(hits[(path, value)])))
		good("wrote %s — %d row(s), each reason still the word REASON" % (golden_path, len(hits)))
		return 0

	wanted = {}
	for row in read_tsv(golden_path):
		if len(row) != 4:
			bad("%s: expected path<TAB>value<TAB>count<TAB>reason, got %d column(s): %r"
				% (golden_path, len(row), row))
			continue
		if row[3].strip() in ("", "REASON"):
			bad("%s: %r has no reason written — a placeholder blessed in is a gate "
				"that always agrees with whatever is there" % (row[0], row[1]))
		wanted[(row[0], row[1])] = (int(row[2]), row[3])

	for key in sorted(set(hits) - set(wanted)):
		lines = hits[key]
		if key[1] == product:
			bad("%s addresses the port by its NAME %r at line(s) %s and the "
				"keep-list has no reason for it. A process name is CFBundleName, "
				"which this phase changes: the day the product renames again this "
				"probe reports that the application is not running, and the harness "
				"blames the application. Use `whose bundle identifier is %r`."
				% (key[0], key[1], ", ".join(str(n) for n in lines), want_id))
		elif key[1] == reference:
			bad("%s addresses a process by the name %r at line(s) %s, and %r is what "
				"the user's own CrossOver Notepad++ answers to on this machine. If "
				"that probe means the reference it belongs on the keep-list with its "
				"reason; if it means the port, it has been driving the user's "
				"application and reporting success."
				% (key[0], key[1], ", ".join(str(n) for n in lines), key[1]))
		else:
			bad("%s addresses a process by the name %r at line(s) %s, which is neither "
				"this product (%r) nor the reference (%r) nor a neutral system "
				"process — what is it, and why is a name the right way to find it?"
				% (key[0], key[1], ", ".join(str(n) for n in lines), product, reference))
	for key in sorted(set(wanted) - set(hits)):
		bad("golden/selectors.tsv keeps %r in %s and nothing matches it any more — a "
			"keep entry that protects nothing is a keep entry nobody needs"
			% (key[1], key[0]))
	for key in sorted(set(hits) & set(wanted)):
		want_n, why = wanted[key]
		got_n = len(hits[key])
		if got_n != want_n:
			bad("%s: %d selector(s) naming %r, the table pins %d — %s"
				% (key[0], got_n, key[1], want_n, why))

	if not FAILURES:
		good("%d selector(s) in %d file(s) address the port by its bundle identifier "
			 "(%s); %d address another application by name, each with a reason; %d "
			 "name a system process, which is what a system process is called"
			 % (len(ided), len({x[0] for x in ided}), want_id, len(named), len(neutral)))
	return 1 if FAILURES else 0


def main():
	p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	sub = p.add_subparsers(dest="cmd", required=True)
	pi = sub.add_parser("identity", help="check a launch's identity dump")
	pi.add_argument("identity_dump")
	pi.add_argument("--golden")
	pi.add_argument("--settings-dir", default=None,
	                help="what %SETTINGS_DIR% in the table stands for")
	pi.set_defaults(func=mode_identity)
	pse = sub.add_parser("selectors",
	                   help="every accessibility selector, and whether it names the "
	                        "app or identifies it")
	pse.add_argument("--identity-golden", default=None,
	                help="where the expected bundle identifier is read from "
	                     "(default golden/identity.tsv)")
	pse.add_argument("--golden", default=None)
	pse.add_argument("--bless", action="store_true",
	                help="write golden/selectors.tsv from the tree, reasons blank")
	pse.set_defaults(func=mode_selectors)
	ps = sub.add_parser("strings", help="the keep-list over the port's own sources")
	ps.add_argument("--golden")
	ps.set_defaults(func=mode_strings)
	argv = p.parse_args()
	return argv.func(argv)


if __name__ == "__main__":
	sys.exit(main())
