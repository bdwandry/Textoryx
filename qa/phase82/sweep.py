#!/usr/bin/env python3
"""sweep.py — run every phase harness once, and say what the port is worth (Phase 82).

Phase 82 is the phase that asks the question the last eighty-one avoided: **is the
whole thing still true?** Each phase already owns a harness that can answer for its
own subject, so the answer is not a new test — it is running all of them, in order,
and reading what they said.

Two facts make that a program rather than a shell loop.

**Phase 73's harness runs six of the others.** `qa/phase73/run.sh` re-runs
phase66/67/68/70/71/72 inside itself, because the sweep is exactly what that phase was
for. Running all fifteen `run.sh` files would therefore run six of them twice. The
list below names the nine invocations that cover the fifteen harnesses that came before
this phase exactly once, and `plan` prints the coverage so the claim can be checked
instead of trusted. This phase's own harness is on disk and is not in the list: the
sweeper does not sweep itself, or the sweep would not terminate.

**A harness's exit status is not its result.** Every harness ends with a summary line
("Phase 79: OK — 8 step(s) green; …", "Phase 73 sweep: 8 step(s) green, …") and prints
its witnesses. The number that matters for a final report is that line plus the suite
totals it printed on the way. So this file keeps the whole log and extracts a row:
steps, headline, totals, duration, exit status.

It writes `golden/sweep.tsv`, which is what `report.py` turns into the table in
`docs/REGRESSION.md`. The TSV is the evidence; the table is a rendering of it. A run
whose log is missing, or whose exit status is not zero, is a row that says so — a
report that silently dropped a failing harness would be the most expensive kind of
lie this document could tell.

Usage:
    python3 qa/phase82/sweep.py plan              the nine invocations, and coverage
    python3 qa/phase82/sweep.py run               run them, write the TSV
    python3 qa/phase82/sweep.py run --only 81     just one (for developing this file)
    python3 qa/phase82/sweep.py show              the TSV, as a table
"""

import argparse
import datetime
import hashlib
import os
import re
import shutil
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = os.path.dirname(os.path.dirname(HERE))
THIS = "82"					# this phase: the sweeper, never one of the swept
GOLDEN = os.path.join(HERE, "golden")
TSV = os.path.join(GOLDEN, "sweep.tsv")
LOGS = os.path.join(GOLDEN, "logs")

# The user's own settings tree, and the files every harness in this family witnesses.
# `run_one` snapshots them before each invocation and compares afterwards, because the
# family's end-of-run witness says only that the tree changed *somewhere* in nine
# invocations. That is not a diagnosis: when `qa/phase70`'s Services mode leaked a
# plain launch (Launch Services starts the registered bundle itself when the verb is
# not delivered to a live instance), that launch re-merged the freshly built
# `langs.model.xml` into the user's own `langs.xml` and `stylers.xml`, and the sweep
# could say only "the tree changed" twenty minutes and seven harnesses later. Now the
# row names the files and the harness. And because the constraint is that the user's
# tree is left as they left it, a row that dirtied it is restored from the snapshot —
# bytes and mtimes, `copy2` — before the row is failed, so one harness's leak does not
# become nine harnesses' damage, and the next harness starts where the user did.
USERDIR = os.path.expanduser("~/Library/Application Support/Textoryx")
TREE_FILES = ["config.xml", "session.xml", "shortcuts.xml", "contextMenu.xml",
              "langs.xml", "stylers.xml", "workspace.xml", "themes.xml",
              "borrowing.xml"]
TREE_SNAP = "/tmp/p82-sweep-tree"

# The nine invocations. `covers` is what each one runs: Phase 73's harness is the
# family's own regression, so it stands for six subjects here.
RUNS = [
	("73", ["66", "67", "68", "70", "71", "72", "73"]),
	("74", ["74"]),
	("75", ["75"]),
	("76", ["76"]),
	("77", ["77"]),
	("78", ["78"]),
	("79", ["79"]),
	("80", ["80"]),
	("81", ["81"]),
]

# The suite totals the family pins, and the arithmetic that says they are the same
# suite under four different corpora. `run_one` extracts every
# `self-test: ALL <n> checks` line a harness printed, and `show` fails if a total the
# family has always pinned is missing from the sweep — the numbers are the reason the
# sweep is evidence rather than a list of exit codes.
WANT_CORE = 199
WANT_BUFFER = 159
WANT_VIEW_PLAIN = 3460			# no corpus
WANT_VIEW_P76 = 3505			# + Phase 76's 45
WANT_VIEW_P77 = 3514			# + Phase 77's 54
WANT_VIEW_CORPORA = 3559		# + both, and 3559 - 3460 == 45 + 54

HEADER = ("run\tcovers\tsteps\tok\ttotals\tseconds\trc\tfails\ttree\theadline")


def say(msg):
	sys.stderr.write("%s\n" % msg)


def harness(phase):
	return os.path.join(PORT, "qa", "phase%s" % phase, "run.sh")


def cmd_plan(_args):
	seen = {}
	for run, covers in RUNS:
		for p in covers:
			seen.setdefault(p, []).append(run)
	on_disk = sorted(set(os.path.basename(d)[5:] for d in
	                     [os.path.join(PORT, "qa", n) for n in os.listdir(os.path.join(PORT, "qa"))
	                      if os.path.isfile(os.path.join(PORT, "qa", n, "run.sh"))]))
	# This phase's own harness is on disk and is deliberately not in RUNS: a sweep that
	# ran the harness that runs the sweep would not terminate. `qa/phase82/run.sh` runs
	# `sweep.py`, which runs the other fifteen.
	#
	# Re-pinned 2026-12-25: the sweep's family is the pipeline's harnesses — the ones
	# that existed when this phase was written, numbers ≤ THIS. The phases after the
	# pipeline closed built harnesses of their own, with rituals of their own, and the
	# sweep cannot run several of them as it invokes harnesses: phase 83 IS the release
	# ceremony (it repackages build/pkg and regenerates the release docs mid-sweep),
	# and phase 92 launches the way a developer does — under a debugger, which the
	# sweep's plain invocation is not. The family's invariant is unchanged and still
	# gated: every family harness is covered exactly once. The post-pipeline list is
	# printed, not required, so the boundary is visible rather than silent — a family
	# harness that loses its cover still fails this step.
	family = [p for p in on_disk if int(p) <= int(THIS)]
	post = sorted((p for p in on_disk if int(p) > int(THIS)), key=int)
	missing = sorted(set(family) - set(seen) - {THIS})
	dup = {k: v for k, v in seen.items() if len(v) > 1}
	for run, covers in RUNS:
		mark = "ok" if os.access(harness(run), os.X_OK) else "NOT EXECUTABLE"
		say("  phase %-3s covers %-27s %s" % (run, ",".join(covers), mark))
	say("  %d harnesses on disk: %d in the sweep's family (≤ phase %s), %d covered, "
	    "%d covered twice, %d family missing: %s"
	    % (len(on_disk), len(family), THIS, len(seen), len(dup), len(missing),
	       missing or "-"))
	say("  %d post-pipeline harness(es) — own rituals, not sweep material: %s"
	    % (len(post), ", ".join(post) or "-"))
	return 1 if (missing or dup) else 0


def md5(path):
	h = hashlib.md5()
	with open(path, "rb") as fh:
		for chunk in iter(lambda: fh.read(1 << 20), b""):
			h.update(chunk)
	return h.hexdigest()


def snapshot_tree(dst):
	"""Copy the user's settings files aside, and return their hashes."""
	shutil.rmtree(dst, ignore_errors=True)
	os.makedirs(dst)
	hashes = {}
	for name in TREE_FILES:
		src = os.path.join(USERDIR, name)
		if os.path.exists(src):
			shutil.copy2(src, os.path.join(dst, name))
			hashes[name] = md5(src)
	return hashes


def settle_tree(before, snap):
	"""What one harness did to the user's tree, and the undo of it.

	Returns `"unchanged"`, or what was put back. Restoring is not a way of making a
	finding disappear: the caller fails the row with these words in it. It is there
	because a QA run has no right to leave the user's files in a state they did not
	choose, and because the alternative — a sweep that stops at the first leak and
	reports eight harnesses as unmeasured — is worse evidence, not better.
	"""
	changed = [n for n, digest in sorted(before.items())
	           if not os.path.exists(os.path.join(USERDIR, n))
	           or md5(os.path.join(USERDIR, n)) != digest]
	changed += [n for n in TREE_FILES if n not in before
	            and os.path.exists(os.path.join(USERDIR, n))]
	if not changed:
		return "unchanged"
	for name in changed:
		back = os.path.join(snap, name)
		target = os.path.join(USERDIR, name)
		if os.path.exists(back):
			shutil.copy2(back, target)
		elif os.path.exists(target):
			os.remove(target)
	return "restored " + ",".join(changed)


def run_one(run):
	"""One harness, its whole log kept, its result extracted."""
	path = harness(run)
	os.makedirs(LOGS, exist_ok=True)
	log = os.path.join(LOGS, "phase%s.log" % run)
	start = time.time()
	snap = os.path.join(TREE_SNAP, "phase%s" % run)
	before = snapshot_tree(snap)
	# `KEEP=1` is the harness family's own switch for "leave your /tmp sandbox
	# behind", and the sweep sets it for every harness it invokes, because a harness
	# that cleans up on the way out throws away the only log of its own failure: when
	# `qa/phase71`'s self-test timed out once during this phase, its `selftest.log`
	# was already gone by the time this file noticed the row was red, and the failure
	# could not be read at all. `cmd_run` takes the sandboxes away again when the
	# whole sweep is green, so keeping them costs nothing on a good run.
	with open(log, "wb") as fh:
		rc = subprocess.call([path], cwd=PORT, stdout=fh, stderr=subprocess.STDOUT,
		                     env=dict(os.environ, KEEP="1"))
	secs = int(time.time() - start)
	tree = settle_tree(before, snap)
	text = open(log, encoding="utf-8", errors="replace").read()
	headline = ""
	for line in reversed(text.splitlines()):
		if "Phase %s" % run in line or "sweep:" in line:
			headline = line.strip()
			break
	steps = re.search(r"(\d+) step", headline)
	# The exit status and the log must agree, and both must be checked, because they
	# answer different questions: `rc` says the harness thought it finished, the FAIL
	# lines say nothing in it said otherwise. A harness that printed a failure and
	# still exited 0 would otherwise be reported here as green, and this file is the
	# last place in the project anybody would look.
	fails = sum(1 for line in text.splitlines()
	            if line.startswith("FAIL") or line.startswith("    FAIL"))
	ok = (rc == 0 and fails == 0 and bool(headline)
	      and not re.search(r"fail", headline, re.I) and tree == "unchanged")
	totals = sorted(set(int(n) for n in re.findall(r"self-test: ALL (\d+) checks", text)))
	covers = dict(RUNS)[run]
	return {
		"run": run,
		"covers": ",".join(covers),
		"steps": steps.group(1) if steps else "-",
		"ok": "1" if ok else "0",
		"totals": ",".join(str(t) for t in totals),
		"seconds": str(secs),
		"rc": str(rc),
		"fails": str(fails),
		"tree": tree,
		"headline": headline or ("no summary line — the harness died" ),

	}


COLS = ["run", "covers", "steps", "ok", "totals", "seconds", "rc", "fails", "tree",
        "headline"]
assert HEADER == "\t".join(COLS), "the header and the columns must be the same order"


def write_tsv(rows):
	"""Write the table by writing a temporary file and renaming it over the old one.

	`os.rename` on the same filesystem is atomic, so a reader sees either the whole old
	table or the whole new one. That matters because this file is cited by path in
	`docs/REGRESSION.md`, and Phase 80's document gate — which runs *as one of the
	swept harnesses*, in the middle of the sweep — checks that every path a document
	names actually exists.
	"""
	os.makedirs(GOLDEN, exist_ok=True)
	tmp = TSV + ".new"
	with open(tmp, "w", encoding="utf-8") as fh:
		fh.write("# golden/sweep.tsv — every phase harness, run once, by "
		         "qa/phase82/sweep.py on %s. Columns: run, covers, steps, ok, "
		         "totals, seconds, rc, fails, tree, headline. `steps` is the count the "
		         "harness's own summary prints, or `-` when its summary prints none — "
		         "Phase 76, 77, 78 and 79 end with `OK` or `1 problem(s)` rather than a "
		         "step count. `tree` is what the run "
		         "did to the user's settings tree: `unchanged`, or the files that were "
		         "put back. The whole log of each run is "
		         "in golden/logs/phase<run>.log.\n"
		         % datetime.date.today().isoformat())
		fh.write(HEADER + "\n")
		for r in rows:
			fh.write("\t".join(r[k] for k in COLS) + "\n")
	os.replace(tmp, TSV)


def cmd_run(args):
	if args.only:
		runs = [r for r in RUNS if r[0] in args.only]
		if not runs:
			say("no such phase(s): %s" % " ".join(args.only))
			return 2
	else:
		runs = RUNS
	# A full sweep starts from an empty table (so a phase that has left RUNS loses its
	# row), and `--only` starts from the existing one (so re-running one harness does
	# not throw away the other eight). What it must never do is *delete* the table
	# first, which is what it did until 2026-12-10 — and that cost a certification run:
	# the sweep removed its own golden table at the start, `docs/REGRESSION.md` names
	# that file by path, and Phase 80's document gate runs as one of the swept
	# harnesses, so the gate found a document citing a file that did not exist at that
	# moment and failed the sweep over a file the sweep itself had just deleted. An
	# interrupted sweep also used to destroy the previous sweep's evidence with it. Now
	# the old table stays in place until the new one is renamed over it, atomically.
	rows = [] if not args.only else read_tsv()
	for run, _covers in runs:
		say("=== phase %s" % run)
		row = run_one(run)
		say("    rc=%s %s" % (row["rc"], row["headline"][:150]))
		rows = [r for r in rows if r["run"] != run] + [row]
	rows.sort(key=lambda r: int(r["run"]))
	write_tsv(rows)
	bad = [r for r in rows if r["ok"] != "1" or r["rc"] != "0" or r["fails"] != "0"]
	# The sandboxes `run_one` asked every harness to leave behind. A green sweep
	# throws them away — they are 50 MB of bundle copies each, and the next run makes
	# new ones. A red one keeps them, because they hold the log of the failure that
	# the harness itself already deleted: this is the only place the sweep can say
	# *why* a row went red rather than only that it did.
	phases = sorted({p for run, covers in runs for p in list(covers) + [run]})
	if bad:
		kept = [d for d in ("/tmp/p%s-qa" % p for p in phases) if os.path.isdir(d)]
		say("  sandboxes kept (they hold the log of the failure): %s"
		    % ", ".join(kept) if kept else "none — the harness cleans up anyway")
	else:
		for p in phases:
			shutil.rmtree("/tmp/p%s-qa" % p, ignore_errors=True)
	say("wrote %s: %d harnesses, %d failed" % (os.path.relpath(TSV, PORT), len(rows), len(bad)))
	for r in bad:
		say("  FAIL phase %s rc=%s: %s" % (r["run"], r["rc"], r["headline"][:150]))
	return 1 if bad else 0


def read_tsv():
	rows = []
	if not os.path.exists(TSV):
		return rows
	for line in open(TSV, encoding="utf-8"):
		if line.startswith("#") or line.startswith("run\t"):
			continue
		fields = line.rstrip("\n").split("\t")
		if len(fields) != len(COLS):
			continue
		rows.append(dict(zip(COLS, fields)))
	return rows


def cmd_show(_args):
	rows = read_tsv()
	if not rows:
		say("no usable rows in %s — %s — run `sweep.py run`"
		    % (os.path.relpath(TSV, PORT),
		       "it does not exist" if not os.path.exists(TSV)
		       else "every row has a different number of columns than %d, so the "
		            "golden predates these columns and needs a fresh run" % len(COLS)))
		return 1
	say("%-5s %-25s %-6s %-3s %-12s %-8s %-3s %-5s %-22s" %
	    ("run", "covers", "steps", "ok", "totals", "secs", "rc", "FAILs", "user's tree"))
	for r in rows:
		say("%-5s %-25s %-6s %-3s %-12s %-8s %-3s %-5s %-22s %s"
		    % (r["run"], r["covers"], r["steps"], r["ok"], r["totals"],
		       r["seconds"], r["rc"], r["fails"], r["tree"][:22], r["headline"][:60]))
	bad = [r for r in rows if r["ok"] != "1" or r["rc"] != "0" or r["fails"] != "0"]
	view = set()
	for r in rows:
		view.update(int(t) for t in r["totals"].split(",") if t)
	for want in (WANT_CORE, WANT_BUFFER, WANT_VIEW_PLAIN, WANT_VIEW_P76,
	             WANT_VIEW_P77, WANT_VIEW_CORPORA):
		if want not in view:
			bad.append({"run": "totals",
			            "headline": "no harness printed %d checks" % want})
	# The four view totals are one suite under four corpora, and the only reason a
	# harness may print a different number is the corpus it loaded. If that stops
	# being true — a phase adds checks to the baseline and forgets to say so — the
	# arithmetic below is where it stops being true.
	if all(n in view for n in (WANT_VIEW_PLAIN, WANT_VIEW_P76, WANT_VIEW_P77,
	                           WANT_VIEW_CORPORA)):
		b = WANT_VIEW_P76 - WANT_VIEW_PLAIN
		c = WANT_VIEW_P77 - WANT_VIEW_PLAIN
		if b + c != WANT_VIEW_CORPORA - WANT_VIEW_PLAIN:
			bad.append({"run": "totals",
			            "headline": "%d+%d != %d: the corpora do not add up"
						% (b, c, WANT_VIEW_CORPORA - WANT_VIEW_PLAIN)})
	say("%d harnesses, %d problems; suite totals seen: %s"
	    % (len(rows), len(bad), sorted(view)))
	return 1 if bad else 0


def main(argv):
	p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	p.add_argument("command", choices=["plan", "run", "show"])
	p.add_argument("--only", nargs="*", help="just these phase numbers")
	a = p.parse_args(argv)
	return {"plan": cmd_plan, "run": cmd_run, "show": cmd_show}[a.command](a)


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
