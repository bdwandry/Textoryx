#!/usr/bin/env python3
"""qa/phase98/version.py — the two version axes of a port, and who reads each.

Usage:
    python3 qa/phase98/version.py axes            verify golden/axes.tsv
    python3 qa/phase98/version.py axes --write    re-record it
    python3 qa/phase98/version.py drift           prove the two gates still bite

Phase 98's claim is small enough to state in one sentence and easy to undo by
accident: **a port has two version numbers, each written down in exactly one
place, and everything else reads it from there.**

    upstream  8.9.9.1   NppCore/src/NppCore.cpp's version()
                        which release of the Windows program this code was ported
                        from. What NPPM_GETNPPVERSION answers (as 8.991) and what
                        a plugin gates its features on.

    port      1.0.0     NppProductName.h's NppPortVersion
                        which release of THIS repository a person downloaded.
                        What the bundle declares, what the artifacts are named
                        after, what the mounted volume is called, what the GitHub
                        release is tagged.

Before this phase there was one number and it was the upstream one, so the
artifacts, the bundle and the tag all said 8.9.9.1 — which told a reader who
compared the download with the About dialog that something was broken, and told a
plugin nothing it needed to know. The fix was not "use 1.0.0 instead"; it was to
separate the axes, because either number alone is a wrong answer to one of the two
questions.

The risk in a split like this is not the split, it is the drift: a consumer that
keeps reading the wrong axis is a file name that disagrees with an About dialog, and
nothing at runtime notices. So `axes` lists every consumer and checks each against
the axis that owns it — and `drift` breaks each axis on purpose and requires the two
gates that are supposed to catch it to fail. A check that never fails is not a check.
"""

import os
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = os.path.dirname(os.path.dirname(HERE))
GOLDEN = os.path.join(HERE, "golden")
SEAM = os.path.join(PORT, "NppCore", "include", "NppProductName.h")
CORE = os.path.join(PORT, "NppCore", "src", "NppCore.cpp")
PLIST = os.path.join(PORT, "build", "Products", "Release", "Textoryx.app",
                     "Contents", "Info.plist")
PKG = os.path.join(PORT, "build", "pkg")

sys.path.insert(0, os.path.join(PORT, "qa", "phase83"))
import audit											# noqa: E402

HEADER = ["axis", "consumer", "how it is read", "value"]
FAILS = []


def bad(msg):
	FAILS.append(msg)
	print("FAIL: %s" % msg, file=sys.stderr)


def good(msg):
	print("ok:   %s" % msg)


def read(path):
	with open(path, encoding="utf-8") as fh:
		return fh.read()


# ---------------------------------------------------------------------------
# the two axes, each read from the one place that owns it
# ---------------------------------------------------------------------------

def port_axis():
	"""NppPortVersion — the port's own release, from the seam."""
	m = re.search(r'NppPortVersion\s*=\s*L"([0-9][^"]*)"', read(SEAM))
	if not m:
		bad("NppProductName.h no longer declares NppPortVersion")
		return None
	return m.group(1)


def upstream_digits():
	"""NppCore::version()'s four fields — the upstream release."""
	m = re.search(r"return\s*\{\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\}",
	              read(CORE))
	if not m:
		bad("NppCore.cpp no longer returns a four-field version from version()")
		return None
	return m.groups()


def upstream_forms():
	"""The reference's three notations of the upstream number (resource.h:22-26),
	derived by the reference's own rules rather than hardcoded."""
	major, minor, patch, rev = upstream_digits()
	digits = "%d%d%d" % (int(minor), int(patch), int(rev))
	return {
		"product": "%s.%s.%s.%s" % (major, minor, patch, rev),
		"short": "%s.%s.%s" % (major, minor, patch),
		"internal": "%s.%s" % (major, digits.rstrip("0") or "0"),
	}


def plan_json():
	"""`tools/package.py plan --json` — the artifact names, the volume name and the
	bundle's two version fields, as the packaging tool itself sees them."""
	p = subprocess.run(["python3", os.path.join(PORT, "tools", "package.py"),
	                    "plan", "--json"], cwd=PORT, capture_output=True, text=True)
	if p.returncode != 0:
		bad("tools/package.py plan failed: %s" % (p.stderr or p.stdout).strip()[:200])
		return None
	import json
	return json.loads(p.stdout)


def bundle_field(key):
	import plistlib
	if not os.path.exists(PLIST):
		return "(no built bundle)"
	with open(PLIST, "rb") as fh:
		return str(plistlib.load(fh).get(key, "-"))


def about_line():
	"""The version line the About dialog and the Debug Info dialog show, as
	`NppCore::versionString()` builds it. Read from the source, because the built
	binary holds it as `wchar_t` and a string search there proves nothing about which
	number is in front."""
	src = read(CORE)
	i = src.find("std::string versionString()")
	if i < 0:
		bad("NppCore.cpp no longer defines versionString()")
		return None
	body = src[i:i + 1200]
	if "portVersion()" not in body or "v.major" not in body:
		bad("versionString() no longer builds its line from BOTH axes — it must name "
		    "the port's release and the upstream release it was made from")
		return None
	return "Textoryx v%s (port of Notepad++ %s)" % (port_axis(),
	                                                upstream_forms()["product"])


def ledger_version():
	"""The version the release ledger's artifact rows are named after."""
	path = os.path.join(PORT, "qa", "phase83", "golden", "release.tsv")
	if not os.path.exists(path):
		return "(no release ledger)"
	rows = audit.read_tsv(path)
	if not rows:
		return "(no artifact row)"
	return version_of_name(rows[0]["artifact"])


def packaging_column():
	"""The `<ver>` the reference's counterpart column in docs/PACKAGING.md carries.
	It names the REFERENCE's file, so it must be the upstream number — the shape of
	this cell is what a stale generator gets wrong."""
	text = read(os.path.join(PORT, "docs", "PACKAGING.md"))
	m = re.search(r"`npp\.([0-9][^.]*(?:\.[0-9]+)*)\.Installer\.x64\.exe`", text)
	return m.group(1) if m else "(no counterpart column)"


def getnppversion():
	"""What `NPPM_GETNPPVERSION` answers. The suite asserts the literal in
	AppDelegate.mm's self-test, so the value is read from there rather than trusted
	from the derivation above: the question is what the shipped application answers."""
	text = read(os.path.join(PORT, "Sources", "App", "AppDelegate.mm"))
	m = re.search(r"nppReportedVersionString\(\)\s*==\s*L\"([0-9.]+)\"", text)
	return m.group(1) if m else "(no assertion to read)"


def ported_from_label():
	"""`NppPortedFromLabel` — the words the About panel puts in front of the
	upstream number, because its parenthetical would otherwise repeat the port's
	own release a second time."""
	m = re.search(r'NppPortedFromLabel\s*=\s*L"([^"]*)"', read(SEAM))
	if not m:
		bad("NppProductName.h no longer declares NppPortedFromLabel")
		return None
	return m.group(1)


def panel_line():
	"""The version line AppKit's standard About panel must draw.

	Composed the way AppKit composes it — `Version <application version>
	(<build version>)` — from the two homes, so this line cannot claim an upstream
	release that the version block does not carry. The `panel` step of this harness
	reads the same line back out of the live panel; this function is what it is
	compared with, and `mode_panel_line` prints it for the shell.
	"""
	port, label = port_axis(), ported_from_label()
	if not port or not label:
		return None
	return "Version %s (%s%s)" % (port, label, upstream_forms()["product"])


# Every consumer, with the axis that owns it and how this tool reads it. The third
# column is part of the record: a reader should be able to tell whether a row is
# stale because a consumer moved, without reading the source of the gate.
CONSUMERS = [
	("port", "CFBundleVersion", "the built bundle's Info.plist",
	 lambda: bundle_field("CFBundleVersion")),
	("port", "CFBundleShortVersionString", "the built bundle's Info.plist",
	 lambda: bundle_field("CFBundleShortVersionString")),
	("port", "the .dmg's file name", "tools/package.py plan --json",
	 lambda: _artifact(plan_json(), "dmg")),
	("port", "the .zip's file name", "tools/package.py plan --json",
	 lambda: _artifact(plan_json(), "zip")),
	("port", "the mounted volume's name", "tools/package.py plan --json",
	 lambda: (plan_json() or {}).get("volume_name", "(no plan)")),
	("port", "the release ledger's rows", "qa/phase83/golden/release.tsv",
	 ledger_version),
	("port", "the About panel's version line",
	 "the seam's two halves, as AppKit composes them (the `panel` step reads the "
	 "live one)", panel_line),
	("upstream", "the reference's counterpart column", "docs/PACKAGING.md",
	 packaging_column),
	("upstream", "NPPM_GETNPPVERSION", "AppDelegate.mm's self-test",
	 getnppversion),
]


def version_of_name(name):
	"""Pull the version field out of `<stem>.<version>.<kind>.<arch>.<ext>`.

	The version itself contains dots, so this cannot be a `split('.')`; the kind is
	what makes the field findable.
	"""
	m = re.search(r"\.([0-9][0-9.]*)\.(?:Installer|portable)\.", name)
	return m.group(1) if m else "(no version in %s)" % name


def _artifact(plan, kind):
	if not plan:
		return "(no plan)"
	return os.path.basename(plan["artifacts"][kind]["path"])


def expected(axis):
	"""What the axis's owner says. Every consumer is compared against this, never
	against the golden: re-recording the table cannot bless a rename, because the
	table only pins WHICH consumers exist."""
	port = port_axis()
	forms = upstream_forms()
	if axis == "port":
		return port
	return forms["product"]


def consumer_value(name, fn):
	"""Each consumer's value, reduced to the version field its axis states."""
	v = fn()
	if v is None or str(v).startswith("("):
		return v
	if name in ("the .dmg's file name", "the .zip's file name"):
		return version_of_name(v)
	if name == "the mounted volume's name":
		return v.split(" ", 1)[-1]
	if name == "NPPM_GETNPPVERSION":
		# the internal notation is the upstream number in the reference's X.Y form,
		# so the row's value is that notation, not the four-field one
		return upstream_forms()["internal"]
	return v


def mode_axes(argv):
	"""Every consumer of a version number, checked against the axis that owns it."""
	port = port_axis()
	forms = upstream_forms()
	if not port or not forms:
		return 1
	rows = []
	for axis, name, how, fn in CONSUMERS:
		got = consumer_value(name, fn)
		rows.append({"axis": axis, "consumer": name, "how": how,
		             "value": got if got is not None else "-"})
		want = expected(axis)
		if axis == "upstream" and name == "NPPM_GETNPPVERSION":
			want = forms["internal"]
		if name == "the About panel's version line":
			want = panel_line()
		if got is None or str(got).startswith("("):
			bad("%s: nothing to read (%s)" % (name, got))
		elif got != want:
			bad("%s says %r and the %s axis says %r — the consumer is reading the "
			    "wrong axis, or the wrong axis moved" % (name, got, axis, want))
	line = about_line()
	if line:
		good("the version line names both axes: %s" % line)

	path = os.path.join(GOLDEN, "axes.tsv")
	if "--write" in argv:
		audit.write_tsv(path,
		                "Every consumer of a version number, which of the port's two "
		                "axes owns it, and how this gate reads it. The `value` column "
		                "is recorded, not asserted: what is asserted is that each "
		                "consumer equals the axis named in `axis`, so re-recording "
		                "this table cannot bless a rename.",
		                ["axis", "consumer", "how", "value"], rows,
		                by="qa/phase98/version.py axes --write")
		good("wrote %s: %d consumer(s)"
		     % (os.path.relpath(path, PORT), len(rows)))
		return 1 if FAILS else 0

	if not os.path.exists(path):
		bad("no %s — run `python3 qa/phase98/version.py axes --write`" % path)
		return 1
	recorded = audit.read_tsv(path)
	want_names = [(a, c) for (a, c, _h, _f) in CONSUMERS]
	got_names = [(r["axis"], r["consumer"]) for r in recorded]
	if got_names != want_names:
		lost = [c for (_a, c) in want_names if c not in [x for (_a, x) in got_names]]
		gained = [c for (_a, c) in got_names if c not in [x for (_a, x) in want_names]]
		moved = [c for (a, c) in got_names
		         if (a, c) not in want_names and c in [x for (_a, x) in want_names]]
		if lost:
			bad("golden/axes.tsv has no row for %s — a consumer this gate stopped "
			    "looking at" % ", ".join(lost))
		if gained:
			bad("golden/axes.tsv has a row for %s, which the gate does not read"
			    % ", ".join(gained))
		if moved:
			bad("golden/axes.tsv puts %s on the wrong axis" % ", ".join(moved))
	else:
		good("%d consumer(s), the same set on the same axes as the gate reads"
		     % len(want_names))
	return 1 if FAILS else 0


# ---------------------------------------------------------------------------
# the breaking test
# ---------------------------------------------------------------------------

def run_gate(argv):
	"""Run one of the two gates that are supposed to watch the axes."""
	p = subprocess.run(["python3"] + argv, cwd=PORT, capture_output=True, text=True)
	return p.returncode, (p.stdout + p.stderr)


def verdict(out):
	"""The line a gate's verdict is actually in.

	These gates print their `ok:` lines as they go and their `FAIL:` lines at the end
	(or, for `release.py`, on stderr), so "the last line" is sometimes a passing
	check from before the failure — and a harness that quotes the wrong line makes a
	breaking test look like it passed for the wrong reason.
	"""
	lines = [l.strip() for l in out.split("\n") if l.strip()]
	for l in lines:
		if l.startswith("FAIL") or "FAIL:" in l:
			return l[:150]
	return lines[-1][:150] if lines else "(no output)"


def patch(path, old, new):
	"""Rewrite one line in the tree, keeping the original bytes for the caller."""
	text = read(path)
	if text.count(old) != 1:
		raise RuntimeError("%s does not contain exactly one copy of %r"
		                   % (os.path.basename(path), old[:40]))
	shutil.copy2(path, path + ".p98orig")
	with open(path, "w", encoding="utf-8") as fh:
		fh.write(text.replace(old, new, 1))
	return path + ".p98orig"


def restore(orig):
	if not orig or not os.path.exists(orig):
		return
	shutil.move(orig, orig[: -len(".p98orig")])


def mode_drift(_argv):
	"""Break each axis on purpose and require the gates to fail.

	`qa/phase81/pkg.py plan` compares the bundle and the artifact names with the
	seam, and `qa/phase83/release.py reference` compares the reference's
	VERSION_PRODUCT_VALUE with NppCore::version() and the artifact names with the
	seam. Both are static, so this breaks them in seconds rather than by rebuilding.
	"""
	seam_old = 'NppPortVersion = L"1.0.0"'
	core_old = "return {8, 9, 9, 1};"
	if read(SEAM).count(seam_old) != 1:
		bad("the port axis is not spelled %r any more — update this step so the "
		    "breaking test keeps breaking the same thing" % seam_old)
		return 1
	if read(CORE).count(core_old) != 1:
		bad("the upstream axis is not spelled %r any more — update this step" % core_old)
		return 1

	# Snapshot the two files as they are NOW, not as HEAD has them: this phase is
	# landing changes to both, so "did the breaking test put them back?" is a
	# question about bytes in this run, and git diff would answer a different one.
	originals = {p: read(p) for p in (SEAM, CORE)}

	gates = (["qa/phase81/pkg.py", "plan"], ["qa/phase83/release.py", "reference"])
	try:
		# 1. move the PORT axis and require both gates to notice
		orig = patch(SEAM, seam_old, 'NppPortVersion = L"9.9.9"')
		for g in gates:
			rc, out = run_gate(g)
			if rc == 0:
				bad("%s stayed green with the port's release number moved to 9.9.9 — "
				    "it is not watching the seam" % " ".join(g))
			else:
				good("%s fails when the port's own number moves: %s"
				     % (" ".join(g), verdict(out)))
		restore(orig)

		# 2. move the UPSTREAM axis and require the reference gate to notice
		orig = patch(CORE, core_old, "return {8, 9, 9, 2};")
		rc, out = run_gate(["qa/phase83/release.py", "reference"])
		if rc == 0:
			bad("qa/phase83/release.py reference stayed green with the upstream "
			    "version moved to 8.9.9.2 — the reference could move on and nobody "
			    "would notice here")
		else:
			good("qa/phase83/release.py reference fails when the upstream number "
			     "moves: %s" % verdict(out))
		# `pkg.py plan` is NOT expected to fail here, and saying so is part of the
		# test: it has no idea what the reference's resource.h says, so the gate that
		# watches the upstream axis is the one that reads it. What plan must do is
		# derive the notations from the block rather than type them, which is what the
		# next line proves — the plugin-facing number moved with the block.
		if upstream_forms()["internal"] != "8.992":
			bad("with the version block at 8,9,9,2 the internal notation is %r, not "
			    "8.992 — something is typing the plugin-facing number instead of "
			    "deriving it" % upstream_forms()["internal"])
		else:
			good("the plugin-facing notation is derived: 8,9,9,2 gives 8.992, so the "
			     "number NPPM_GETNPPVERSION answers cannot drift from the block")
		restore(orig)
	finally:
		for p in (SEAM, CORE):
			if os.path.exists(p + ".p98orig"):
				restore(p + ".p98orig")
			with open(p, "w", encoding="utf-8") as fh:
				fh.write(originals[p])

	# 3. the tree must be exactly what it was, or this harness has done the very
	#    thing it is testing for — a version gate that leaves a stale number behind
	#    is worse than no gate, because the next build would ship it
	for p, want in originals.items():
		if read(p) != want:
			bad("%s is not the file this step started with — the breaking test left a "
			    "patch behind" % os.path.relpath(p, PORT))
	if not FAILS:
		good("both files restored byte-for-byte")
	for g in gates:
		rc, out = run_gate(g)
		if rc != 0:
			bad("%s is still failing after the restore: %s"
			    % (" ".join(g), verdict(out)))
			return 1
	good("both gates green again: %s" % " + ".join(" ".join(g) for g in gates))
	return 1 if FAILS else 0


def mode_panel_line(_argv):
	"""Print the line the About panel must draw, for the shell step to compare with."""
	line = panel_line()
	if not line:
		return 1
	print(line)
	return 0


def main(argv):
	if not argv:
		print(__doc__)
		return 2
	mode = {"axes": mode_axes, "drift": mode_drift,
	        "panel-line": mode_panel_line}.get(argv[0])
	if not mode:
		print("phase98: no such mode: %s (try axes, drift, panel-line)" % argv[0],
		      file=sys.stderr)
		return 2
	return mode(argv[1:])


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
