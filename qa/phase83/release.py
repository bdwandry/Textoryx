#!/usr/bin/env python3
"""The release manifest and the generated tables of `docs/RELEASE_NOTES.md` and
`docs/HANDOVER.md`.

Phase 83's deliverable is a *claim a stranger can check*. Two rules make that
true here:

**Nothing in the two documents is typed.** Version, artifact names, byte sizes,
checksums, the suite totals, the open-issue list and the plugin-API gap are all
generated from what is on disk — `build/pkg/<version>/`, the built bundle,
`golden/plugin-api.tsv`, `golden/mapping.tsv` — so a document that has rotted is
impossible: the gate regenerates and diffs.

**A gap is stated with its size.** "The port is 1:1" is not a sentence this
project can print, because it is not true in every corner: 40 of the reference's
118 plugin messages are not answered, and the docked-container caption does not
draw. So the handover and the release notes carry those numbers, and the gate
fails if the documents and the measurements disagree in either direction — a gap
that got fixed but is still advertised, or a gap that grew in silence.

Commands:

    manifest              write golden/release.tsv from build/pkg/<version>/
    docs [--write]        regenerate (or check) the generated blocks
    blocks                every block the documents promise is there and non-empty
    suite --binary B --core N --buffer N --view N
                          record the suite totals a packaged bundle reported
    reference             the reference's own VERSION_PRODUCT_VALUE vs ours
    check                 the documents agree with the data, and the data with itself
"""

import datetime
import hashlib
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = os.path.dirname(os.path.dirname(HERE))
GOLDEN = os.path.join(HERE, "golden")
PKG = os.path.join(PORT, "build/pkg")

sys.path.insert(0, HERE)
import audit						# noqa: E402

sys.path.insert(0, os.path.join(PORT, "tools"))
import package as pkgtool			# noqa: E402  — the artifact stem it ships under
def p80():
	"""Phase 80's document tool, imported lazily.

	`docs.py` owns the `BEGIN GENERATED` markers and their replacement, so this tool
	asks it rather than writing the same format string twice: two copies of a marker
	are two ways for a block to be 'there' for one tool and missing for the other.
	"""
	sys.path.insert(0, os.path.join(PORT, "qa", "phase80"))
	import docs				# noqa: E402
	return docs


HANDOVER = "docs/HANDOVER.md"
NOTES = "docs/RELEASE_NOTES.md"

# The generated blocks each document must carry. A block named here and missing
# from the file is a failure in both directions: the document lost a table, or
# this tool lost a generator.
BLOCKS = {
	HANDOVER: ["open-issues", "api-gap", "proofs", "state"],
	NOTES: ["release", "limits"],
}

# The blocks that are generated FROM the release manifest — the artifact table and
# the state line that quote the artifacts' sizes and digests. `manifest` rewrites the
# ledger, so it is also the only thing that can keep these two honest: before this
# was fixed, `zsh qa/phase83/run.sh` rebuilt the artifacts, wrote new digests into
# release.tsv, and then failed its own `manifest` and `docs` steps because the two
# blocks still named the previous build. A recorder that leaves the repository
# inconsistent is not a recorder; it is a two-step command nobody runs twice.
MANIFEST_BLOCKS = {HANDOVER: ["state"], NOTES: ["release"]}


def sha256(path, block=1 << 20):
	h = hashlib.sha256()
	with open(path, "rb") as fh:
		for chunk in iter(lambda: fh.read(block), b""):
			h.update(chunk)
	return h.hexdigest()


def release_version():
	"""The version the artifacts are named after, read from the bundle.

	It reads the built bundle's `CFBundleVersion` rather than repeating the number,
	so the release notes cannot drift from the artifact they describe. Note this is
	the PORT's number, not the upstream one: `docs/PACKAGING.md` "Two
	versions, because a port has two things to say", and `cmd_reference` checks each
	axis against the source that owns it.
	"""
	app = None
	for name in sorted(os.listdir(PKG)) if os.path.isdir(PKG) else []:
		cand = os.path.join(PKG, name, "dmg", "Textoryx.app")
		if os.path.isdir(cand):
			app = cand
	if app is None:
		return None, None, None
	plist = os.path.join(app, "Contents/Info.plist")
	out = subprocess.run(["/usr/libexec/PlistBuddy", "-c", "Print :CFBundleVersion",
	                      "-c", "Print :CFBundleShortVersionString",
	                      "-c", "Print :CFBundleIdentifier", plist],
	                     capture_output=True, text=True).stdout.split()
	version, short, bundle_id = (out + ["", "", ""])[:3]
	return version, short, bundle_id


def upstream_version():
	"""The release of the Windows program this code was ported FROM, as the port
	itself states it: the four digits of `NppCore::version()`.

	Read from the source rather than from a bundle, because this axis has nothing to
	do with packaging — it is a claim about the code inside, and the event this gate
	watches is the reference moving on without anybody noticing here.
	"""
	text = audit.read(os.path.join(PORT, "NppCore", "src", "NppCore.cpp"))
	m = re.search(r"return\s*\{\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\}", text)
	return ".".join(m.groups()) if m else None


def port_version():
	"""This repository's own release number, from the seam that owns it
	(`NppProductName.h`'s `NppPortVersion`) — not from the bundle, which is built
	FROM it and is the thing being checked."""
	text = audit.read(os.path.join(PORT, "NppCore", "include", "NppProductName.h"))
	m = re.search(r'NppPortVersion\s*=\s*L"([0-9][^"]*)"', text)
	return m.group(1) if m else None


def artifacts():
	"""The two files a user would download, as they sit on disk right now."""
	version, _short, _id = release_version()
	if version is None:
		return version, []
	out = []
	# The reference's naming scheme with this product's stem, both from
	# `tools/package.py` — the file that writes the names is the file that says what
	# they are, so a rename moves the manifest and the artifacts together.
	stem = pkgtool.ARTIFACT_STEM
	for kind, pat in (("installer", "%s.%s.Installer.arm64.dmg" % (stem, version)),
	                  ("portable", "%s.%s.portable.arm64.zip" % (stem, version))):
		path = os.path.join(PKG, version, pat)
		if not os.path.exists(path):
			out.append({"artifact": pat, "kind": kind, "bytes": "MISSING",
			            "sha256": "-", "mtime": "-"})
			continue
		out.append({
			"artifact": pat,
			"kind": kind,
			"bytes": str(os.path.getsize(path)),
			"sha256": sha256(path)[:32],
			"mtime": datetime.datetime.fromtimestamp(
				os.path.getmtime(path)).strftime("%Y-%m-%d %H:%M"),
		})
	return version, out


def signing():
	"""What the shipped bundle's signature actually says, and what it means.

	Three separate facts, because they are easy to conflate and expensive to get
	wrong in a release note: who signed it (an `Authority`, or ad-hoc), whether the
	hardened runtime is on (a flag inside `flags=0x…(adhoc,runtime)` — matching the
	string `0x10002(runtime)` misses it, because the ad-hoc flag is in the same
	parentheses), and whether Gatekeeper would let it run. The last one is measured
	here as `accepted` with `override=security disabled`, which is this machine's
	assessment turned off, not a distribution signal — so the meaning says which it is.
	"""
	version, _s, _i = release_version()
	app = os.path.join(PKG, version, "dmg", "Textoryx.app") if version else None
	if not os.path.isdir(app):
		return "no bundle", "no bundle"
	details = subprocess.run(["codesign", "-dvv", app], capture_output=True,
	                         text=True).stderr
	ident = re.search(r"Authority=(.+)", details)
	adhoc = "Signature=adhoc" in details
	flags = re.search(r"flags=0x[0-9a-f]+\(([^)]*)\)", details)
	hardened = flags is not None and "runtime" in flags.group(1)
	team = re.search(r"TeamIdentifier=(\S+)(?: set)?", details)
	team_id = "" if not team or team.group(1) == "not" else team.group(1)
	spctl = subprocess.run(["spctl", "--assess", "-vv", "--type", "exec", app],
	                       capture_output=True, text=True)
	verdict = (spctl.stdout + spctl.stderr).strip().splitlines()
	accepted = any(v.split(":")[-1].strip().startswith("accepted") for v in verdict)
	overridden = any("override=security disabled" in v for v in verdict)
	who = ident.group(1).strip() if ident else ("ad-hoc" if adhoc else "unknown")
	if adhoc:
		meaning = "runs on the machine that built it and nowhere else"
	else:
		meaning = "distributable"
	if team_id:
		meaning += ", team `%s`" % team_id
	meaning += "; hardened runtime " + ("on" if hardened else "**off**")
	if accepted:
		meaning += ("; Gatekeeper accepts it only because this machine's assessment is "
		            "disabled (not a distribution signal)"
		            if overridden else "; Gatekeeper accepts it")
	else:
		meaning += ("; Gatekeeper refuses it: %s"
		            % (verdict[-1].split(":")[-1].strip()[:60] if verdict
		               else "no answer"))
	return who, meaning


def artifact_arch():
	"""What the shipped binary actually is, according to `lipo`.

	The release notes promise an architecture, so the promise is read out of the
	Mach-O rather than repeated from a document that says "arm64".
	"""
	version, _s, _i = release_version()
	binpath = (os.path.join(PKG, version, "dmg", "Textoryx.app",
	                        "Contents/MacOS/Textoryx")
	           if version else None)
	if not os.path.exists(binpath):
		return ""
	out = subprocess.run(["lipo", "-archs", binpath], capture_output=True,
	                     text=True).stdout.split()
	return " / ".join(out)


def suite_totals():
	"""The totals the *shipped* bundle reports, from `run.sh suite`."""
	path = os.path.join(GOLDEN, "suite.tsv")
	if not os.path.exists(path):
		return None
	rows = audit.read_tsv(path)
	return rows[0] if rows else None


def phase_rows():
	"""The phase index, from PHASE_LOG.md's own table. The count is not repeated
	here on purpose: PHASE_COUNT in `qa/phase80/docs.py` is the only place the
	pipeline's length is written down, and a second copy in a docstring is a
	statement that goes stale the moment a phase is added.

	The entry cell is optional in the source: a phase that landed inside another
	phase's work says `in 70` where the others say `[entry](#…)`, and a regex that
	insists on the link silently loses Phase 69 — which then reads as a phase that
	never happened, in a table whose job is to count phases. The status cell is the
	part that matters, so the row is matched on `| N | scope | status | anything |`.
	"""
	text = audit.read(os.path.join(PORT, "docs/PHASE_LOG.md")).split("\n")
	rows = []
	inside_index = False
	for line in text:
		if line.startswith("<!-- BEGIN GENERATED: index -->"):
			inside_index = True
			continue
		if line.startswith("<!-- END GENERATED: index -->"):
			break
		if not inside_index:
			continue
		m = re.match(r"^\| (\d+) \| (.+?) \| (✅|⬜|⏳) \| (.*?) \| (.*?) \|$", line)
		if m:
			rows.append({"phase": m.group(1), "title": m.group(2),
			             "status": m.group(3), "qa": m.group(5).strip("`— ")})
	return rows


def gen_state():
	"""The release state, as of the last run of this harness."""
	version, arts = artifacts()
	if version is None:
		raise RuntimeError("no artifacts under build/pkg/ — run "
		                   "`python3 tools/package.py all` before this gate")
	who, meaning = signing()
	rows = ["| what | value |", "|---|---|"]
	# A port has two version numbers, and this table used to carry one row labelled
	# with the *reference's* notation while holding the port's number — true while
	# they were the same number, false the moment the port began numbering its own
	# releases. Both axes get a row now, because a reader who is handed one number
	# cannot tell which product it describes. See docs/PACKAGING.md, "Two versions,
	# because a port has two things to say".
	rows.append("| version (this port's own release) | **%s** |" % version)
	up = upstream_version()
	if up:
		d = up.split(".")
		y = "".join(d[1:]).rstrip("0") or "0"
		rows.append("| ported from | the upstream release **%s**, which this "
		            "application reports to plugins as `%s` |"
		            % (up, "%s.%s" % (d[0], y)))
	rows.append("| architecture | %s |" % (artifact_arch() or "not built"))
	for a in arts:
		rows.append("| `%s` | %s bytes, sha256 `%s…`, built %s |"
		            % (a["artifact"], f"{int(a['bytes']):,}" if a["bytes"].isdigit()
		               else a["bytes"], a["sha256"], a["mtime"]))
	rows.append("| signing identity | %s — %s |" % (who, meaning))
	t = suite_totals()
	if t:
		rows.append("| the self-test road | %s core, %s buffer, %s editor checks, all "
		            "passing — in the staged, signed **Debug** bundle on %s; the "
		            "Release artifact compiles the suite out, so it is not a check you "
		            "can run on the download |"
		            % (t["core"], t["buffer"], t["view"], t["date"]))
	else:
		# Absent is not the same as passing, and a table that silently drops the
		# row invites the reader to assume the suite ran.
		rows.append("| the self-test road | **not measured** — run "
		            "`zsh qa/phase83/run.sh suite`, which writes "
		            "`qa/phase83/golden/suite.tsv` |")
	docs = sorted(f for f in os.listdir(os.path.join(PORT, "docs"))
	              if f.endswith(".md"))
	rows.append("| documents | %d in `docs/`, plus `README.md` and `AGENTS.md` |"
	            % len(docs))
	rows.append("")
	rows.append("*The checksums are the first 32 hex digits of the file's SHA-256 "
	            "at the time this table was generated; the full digests are in "
	            "`qa/phase83/golden/release.tsv`, and `zsh qa/phase83/run.sh "
	            "manifest` recomputes them.*")
	return "\n".join(rows)


def gen_open_issues():
	"""Every place the port is not the Windows program, generated from the ledger."""
	path = os.path.join(GOLDEN, "mapping.tsv")
	if not os.path.exists(path):
		raise RuntimeError("%s is missing — run `python3 qa/phase83/audit.py "
		                   "mapping --bless`" % os.path.relpath(path, PORT))
	rows = audit.read_tsv(path)
	out = ["| ledger row | the Windows mechanism | the state, in the ledger's words | "
	       "where to look |", "|---|---|---|---|"]
	for r in rows:
		# The ledger's own cells are already markdown — backticked paths, `NPPM_*`
		# names — so wrapping them in backticks again produced ``double`` ones and
		# mangled the first path in every row. They are quoted as written.
		out.append("| %s | %s | %s | %s |"
		           % (r["line"], r["mechanism"], r["status"], r["where"]))
	out.append("")
	total = audit.audit_mapping()[0]
	# Which phases own this work is derived from the pipeline tables, not typed here.
	# It used to read "the pipeline is complete", which was generated from nothing: a
	# sentence about the project's own state, hardcoded in a generator whose whole
	# purpose is to reflect state, and it went stale the day four phases were opened.
	open_phases = sorted(n for (n, _scope, status, _line) in p80().log_rows()
	                     if status != "\u2705")
	if open_phases:
		owners = ("Phases %s own the open work, one each"
		          % ", ".join(str(n) for n in open_phases))
	else:
		owners = "the pipeline is closed, so nothing is scheduled"
	out.append("**%d of the ledger's %d rows are not simply ported: %d partial, %d "
	           "with no counterpart.** Nothing is marked \"planned\": %s, and planned "
	           "work always carries a phase number, so a row is either done, partial "
	           "with a named open issue, or impossible with a stated reason. "
	           "`python3 qa/phase83/audit.py mapping` recomputes the ledger and "
	           "fails on any row that is neither."
	           % (len(rows), len(total),
	              sum(1 for r in rows if r["kind"] == "partial"),
	              sum(1 for r in rows if r["kind"] != "partial"), owners))
	return "\n".join(out)


# The five disjoint buckets are `audit.bucket`'s, not a second copy: the audit's
# summary and this document's table must put every message in the same column, and
# two implementations of a priority order are how they stop agreeing.
one_state = audit.bucket


def gen_api_gap():
	"""The plugin-facing message surface, counted rather than described."""
	path = os.path.join(GOLDEN, "plugin-api.tsv")
	if not os.path.exists(path):
		raise RuntimeError("%s is missing — run `python3 qa/phase83/audit.py "
		                   "messages --bless`" % os.path.relpath(path, PORT))
	rows = audit.read_tsv(path)
	for r in rows:
		r["bucket"] = one_state(r)
	total = len(rows)
	groups = {}
	for r in rows:
		groups.setdefault(r["bucket"], []).append(r)
	if sum(len(v) for v in groups.values()) != total:
		raise RuntimeError("the buckets do not partition the surface: %d rows in %s"
		                   % (sum(len(v) for v in groups.values()),
		                      ", ".join("%s=%d" % kv
		                                for kv in sorted(groups.items()))))
	def n(k):
		return len(groups.get(k, []))
	out = ["| the reference's published `NPPM_*` messages | count | what a plugin gets |",
	       "|---|---|---|",
	       "| **served by the port** | **%d** | the reference's answer |" % n("served"),
	       "| recognised, answers nothing | %d | the reference's failure value: the "
	       "`case` exists, the support does not |" % n("recognised"),
	       "| **not served, and the port has the mechanism** | **%d** | **the gap**: a "
	       "silent `FALSE`/`0` out of the relay tail, so the plugin misbehaves and "
	       "nothing says why |" % n("to-implement"),
	       "| deprecated by the reference | %d | not worth serving |" % n("deprecated"),
	       "| impossible on this platform, by decision | %d | a decision this port made "
	       "and gives its reason for, below |" % n("port-impossible"),
	       "| no macOS counterpart | %d | a decision, recorded below |"
	       % n("no-counterpart"),
	       "| **total published** | **%d** | |" % total,
	       "",
	       "The reference publishes %d messages in `Notepad_plus_msgs.h` and keeps %d "
	       "`NPPM_INTERNAL_*` in `resource.h` for the host itself; the internal ones are "
	       "out of scope, because a plugin cannot send them. \u201cServed\u201d is Phase "
	       "80's definition, read out of the dispatcher's `switch`: a `case` whose whole "
	       "body is `return 0;` is recognised, not served. The same %d is what "
	       "`docs/PLUGIN_API.md` and `qa/phase80/docs.py guide` report, because there is "
	       "one parser of that switch."
	       % (total, audit.internal_count()[0], n("served")),
	       "",
	       "### The %d messages still to serve" % n("to-implement"), ""]
	if groups.get("to-implement"):
		out += ["This is the whole gap, and it is small enough to name. Every message "
		        "here is one the port could answer with machinery it already has and "
		        "does not: the `case` is absent, so the call falls through to the relay "
		        "tail and the plugin gets a silent `FALSE`. "
		        "`docs/PLATFORM_MAPPING.md`'s mechanism ledger carries the row this work "
		        "belongs to, marked open, and that row names the phase that closes it, "
		        "so this list and the ledger cannot drift into describing different "
		        "work. Each description is the reference's own comment, quoted from its "
		        "header.",
		        "",
		        "| message | what the reference's own comment says it is for |",
		        "|---|---|"]
		for r in groups["to-implement"]:
			out.append("| `%s` | %s |" % (r["name"], r["doc"][:150]))
	else:
		# Phase 88 emptied this bucket, and the paragraph above describes a list that
		# no longer exists — so the empty case gets its own words rather than a
		# heading over a bare table. No phase number is named here on purpose: this
		# generator has already been caught hardcoding a sentence about the project's
		# own state, and "which phase closed it" is history, not data.
		out += ["The gap is empty. Every message the port leaves unanswered is "
		        "unanswered by a decision, and the two groups below name each one with "
		        "the reason beside it. The list is generated from the dispatcher's "
		        "`switch`, so a message that starts being served leaves it on its own; "
		        "one that stops being served without a decision recorded next to it "
		        "fails `python3 qa/phase83/audit.py messages`, which is the check that "
		        "keeps an empty gap from quietly refilling.", ""]
	if groups.get("port-impossible"):
		# The reasons are this repository's sentences, from `PORT_IMPOSSIBLE` in
		# audit.py, and they are the point of that table: the reference's comment
		# explains what the message does on Windows, which is not the question a
		# reader of this port's handover is asking.
		out += ["", "### The %d this port decided it cannot serve"
		        % n("port-impossible"), "",
		        "None of these is an oversight, and none is a message that merely looks "
		        "Windows-shaped: each is a decision this port made, and the right-hand "
		        "column is this repository's own reason, generated from "
		        "`PORT_IMPOSSIBLE` in `qa/phase83/audit.py`. An entry whose message the "
		        "dispatcher starts serving fails that audit, so the list cannot quietly "
		        "outlive the code that made it true.",
		        "",
		        "| message | why this port cannot serve it |", "|---|---|"]
		for r in groups["port-impossible"]:
			out.append("| `%s` | %s |" % (r["name"], r["reason"]))
	if groups.get("no-counterpart"):
		# The sentence names the handle types these messages actually use, derived
		# from the signatures in the reference's own comments. A first draft here
		# said "an `HMENU`, an Authenticode publisher", and the table it sits above
		# lists six `HWND`s and neither of those two things: a generated document
		# may not be looser than the data it is generated from.
		sigs = [r["doc"][:r["doc"].find(")") + 1] or r["doc"][:60]
		        for r in groups["no-counterpart"]]
		kinds = sorted({h for s_ in sigs
		                for h in ("HWND", "HMENU", "HINSTANCE", "HBITMAP") if h in s_})
		out += ["", "### The %d with no macOS counterpart" % n("no-counterpart"), "",
		        "Each of these takes or hands back a Windows handle \u2014 %s \u2014 so "
		        "there is no value to pass in and none to hand back; the port lets "
		        "the message fall through to the relay tail rather than inventing an "
		        "answer. The wording in the right-hand column is the reference's own, "
		        "not a judgement about the port."
		        % " or ".join("`%s`" % k for k in kinds),
		        "",
		        "| message | why |", "|---|---|"]
		for r in groups["no-counterpart"]:
			out.append("| `%s` | %s |" % (r["name"], r["doc"][:150]))
	if groups.get("recognised"):
		out += ["", "### The one that is recognised and answers nothing", "",
		        "It is the difference between a message that is not implemented and one "
		        "that looks implemented from the outside: the `case` is there, so nothing "
		        "is relayed and nothing is answered.",
		        "",
		        "| message | what the reference's comment says |", "|---|---|"]
		for r in groups["recognised"]:
			out.append("| `%s` | %s |" % (r["name"], r["doc"][:150]))
	return "\n".join(out)


def gen_proofs():
	"""The ladder: what to run, in which order, and what each rung is for.

	Derived from the harnesses that exist rather than from a list someone keeps in a
	document. A `qa/phaseNN/run.sh` is a rung; its README's first heading is the claim
	it makes; and the grouping in `qa/phase82/sweep.py` says which of them share one
	invocation, because `qa/phase73/run.sh` is itself the family's regression — so
	Phases 66-68 and 70-72 are proven inside it and would be double-counted here.

	Phases 0-65 are absent from the table, and the table says so with a count instead
	of letting the reader discover the gap: their proof is a block in the application's
	own self-test road, which every rung below re-runs without naming it. A harness
	that runs without stating a claim in its README is named, because a rung whose
	claim nobody wrote down is a rung nobody can re-run on purpose.
	"""
	qa = os.path.join(PORT, "qa")
	sweep = audit.read(os.path.join(qa, "phase82", "sweep.py"))
	group = re.search(r"RUNS = \[(.*?)\n\]", sweep, re.S)
	rides = {}
	if group:
		for m in re.finditer(r'"(\d+)", \[([^\]]*)\]', group.group(1)):
			for p in re.findall(r'"(\d+)"', m.group(2)):
				if p != m.group(1):
					# int keys: the ladder walks int phases, so a dict keyed by
					# strings would answer "not there" for every one of them while
					# its own len() cheerfully reported six. The first draft of this
					# table therefore said "itself" for all seventeen rungs.
					rides[int(p)] = m.group(1)

	phases = sorted(int(n[5:]) for n in os.listdir(qa)
	                if re.match(r"^phase\d+$", n)
	                and os.path.exists(os.path.join(qa, n, "run.sh")))
	out = ["| harness | what it is for, in its own README's first line | runs inside |",
	       "|---|---|---|"]
	silent = []
	for n in phases:
		claim = ""
		readme = os.path.join(qa, "phase%d" % n, "README.md")
		if os.path.exists(readme):
			for line in audit.read(readme).split("\n"):
				if line.startswith("# "):
					claim = line[2:].strip()
					break
		if not claim:
			silent.append("phase%d" % n)
			claim = "*(`run.sh` with no README: the harness states no claim)*"
		out.append("| `qa/phase%d` | %s | %s |"
		           % (n, claim[:150],
		              "`qa/phase%s`" % rides[n] if n in rides else "itself"))

	road = sorted(set(int(m) for m in re.findall(
		r"_runPhase(\d+)SelfTests",
		audit.read(os.path.join(PORT, "Sources/App/AppDelegate.mm")))))
	done = [int(r["phase"]) for r in phase_rows() if r["status"] == audit.DONE]
	no_rung = [n for n in done if n not in phases and n not in
	           {int(k) for k in rides}]
	readme_only = sorted(int(n[5:]) for n in os.listdir(qa)
	                     if re.match(r"^phase\d+$", n)
	                     and os.path.exists(os.path.join(qa, n, "README.md"))
	                     and not os.path.exists(os.path.join(qa, n, "run.sh")))
	out.append("")
	out.append("**%d runnable harnesses**, %d of them riding inside `qa/phase73`'s "
	           "sweep. **%d completed phases have no runnable harness of their own**, "
	           "and that is not a hole in the evidence: `%d` phases have a "
	           "`_runPhaseNNSelfTests:` block in the shipped application "
	           "(`Sources/App/AppDelegate.mm`), which every rung above re-runs as part "
	           "of the suite, and the phase log's index names what each phase left "
	           "behind. Phases %s have a README and no `run.sh`: their README is the "
	           "record of a gate that runs inside the suite rather than as a script."
	           % (len(phases), len(rides), len(no_rung), len(road),
	              ", ".join(str(n) for n in readme_only)))
	if silent:
		out.append("")
		out.append("**%d harness(es) run without stating a claim: %s.**"
		           % (len(silent), ", ".join(silent)))
	return "\n".join(out)


def short_name(mechanism):
	"""A ledger row's mechanism, reduced to the few words that name it.

	The words *before* the first backtick when there are any: the Alt-mnemonics row
	writes its example inside the parentheses, and taking the first backticked token
	called the mechanism "`&File`" — a name that is not the thing, in a sentence a
	reader has no reason to doubt.
	"""
	lead = mechanism.split("`")[0].strip()
	first = mechanism.split("`")[1] if "`" in mechanism else mechanism
	first = (lead or first).split("(")[0].strip().rstrip(",/").strip()
	if not lead:
		first = "`%s`" % first
	return first if len(first) <= 34 else first[:34].strip() + "…"


def gen_limits():
	"""The release notes' known limitations, derived rather than remembered."""
	_rows, done, pending, partial, deltas, undecorated, unpointed = \
		audit.audit_mapping()
	msgs = audit.read_tsv(os.path.join(GOLDEN, "plugin-api.tsv"))
	to_implement = sum(1 for r in msgs if r["verdict"] == "to-implement")
	who, meaning = signing()
	lines = []
	n = 1

	def item(text):
		nonlocal n
		lines.append("%d. %s" % (n, text))
		n += 1

	if partial:
		item("**%d mechanisms are ported in part.** They are listed row by row in "
		     "[`docs/HANDOVER.md`](HANDOVER.md)'s open-issues table, generated from "
		     "`docs/PLATFORM_MAPPING.md`." % len(partial))
	if to_implement:
		item("**%d of the reference's %d published plugin-facing `NPPM_*` messages are "
		     "defined in the port and not served.** A plugin that sends one gets a "
		     "silent zero out of the relay tail. The list, with the reference's own "
		     "description of each message, is in the api-gap table of "
		     "[`docs/HANDOVER.md`](HANDOVER.md)."
		     % (to_implement, len(msgs)))
	if deltas:
		# The examples are the rows the ledger actually holds, not a remembered list:
		# the first draft of this sentence named "the Windows version query", which is
		# not one of the four, and it would have been believed for years.
		item("**%d mechanisms have no macOS counterpart and are not going to have "
		     "one** — %s. Each is a decision with its reason in the ledger."
		     % (len(deltas),
		        "; ".join(short_name(r["mechanism"]) for r in deltas)))
	if "ad-hoc" in who or "adhoc" in meaning:
		item("**These artifacts are signed ad-hoc.** They run on the machine that "
		     "built them and nowhere else: `Developer ID` signing and notarization "
		     "need an Apple developer identity, which this machine does not have. "
		     "`docs/PACKAGING.md` §Notarization is the recipe; set "
		     "`NPP_SIGN_IDENTITY` and rebuild.")
	item("**The plugin API is a macOS bundle ABI, not the Windows DLL ABI.** Windows "
		 ".dll plugins do not load; `docs/PLUGIN_MIGRATION.md` is the porting path. "
		 "This is the one decision every plugin author meets first.")
	arch = artifact_arch()
	if arch and "x86_64" not in arch:
		item("**The build is `%s` only.** `ARCHS=\"arm64 x86_64\"` fails on the SDK's "
			 "`BOOL` today, which is a plugin-ABI question rather than a build flag "
			 "(`docs/PACKAGING.md`), so there is no Intel slice and nothing here tests "
			 "the Rosetta path." % arch)
	return "\n".join(lines)


def gen(name):
	return {
		"open-issues": gen_open_issues,
		"api-gap": gen_api_gap,
		"proofs": gen_proofs,
		"state": gen_state,
		"release": gen_state,
		"limits": gen_limits,
	}[name]()


def cmd_manifest(_args):
	version, arts = artifacts()
	if version is None:
		print("phase83: no artifacts under build/pkg/ — run `python3 "
		      "tools/package.py all`", file=sys.stderr)
		return 1
	full = []
	for a in arts:
		path = os.path.join(PKG, version, a["artifact"])
		full.append({"artifact": a["artifact"], "kind": a["kind"],
		             "bytes": a["bytes"],
		             "sha256": sha256(path) if a["bytes"].isdigit() else "-",
		             "mtime": a["mtime"]})
	ledger = os.path.join(GOLDEN, "release.tsv")
	before = audit.read(ledger) if os.path.exists(ledger) else None
	audit.write_tsv(ledger,
	                "The release manifest: the artifacts of record, their byte sizes "
	                "and full SHA-256 digests, recomputed by `zsh qa/phase83/run.sh "
	                "manifest`.",
	                ["artifact", "kind", "bytes", "sha256", "mtime"], full,
	                by="qa/phase83/release.py manifest")
	print("wrote %s: version %s, %d artifact(s)"
	      % (os.path.relpath(ledger, PORT), version, len(full)))
	for a in full:
		print("   %-44s %12s bytes  %s…" % (a["artifact"],
		                                    f"{int(a['bytes']):,}", a["sha256"][:24]))
	# The ledger moved, so the two documents that quote it moved with it. Re-running
	# the packaging tool rebuilds the DMG and the zip, and a rebuilt image is not
	# byte-identical to the last one even when the program inside it is: the digests
	# move every time, and the tables that quote them would otherwise be left
	# describing a build that is no longer on disk.
	if audit.read(ledger) != before:
		rc = cmd_docs(["--write"], MANIFEST_BLOCKS)
		if rc:
			return rc
		print("      the artifacts moved, so the blocks that quote them were "
		      "regenerated: %s" % ", ".join("%s:%s" % (d, b)
		                                    for d, bs in MANIFEST_BLOCKS.items()
		                                    for b in bs))
	return 0


def cmd_docs(args, blocks=None):
	d80 = p80()
	d80.NOTICE = ("<!-- generated by qa/phase83/release.py docs — the `%s` block; do "
	              "not edit it, run `python3 qa/phase83/release.py docs --write` -->")
	write = "--write" in args
	blocks = blocks or BLOCKS
	drift = []
	for doc, names in blocks.items():
		path = os.path.join(PORT, doc)
		if not os.path.exists(path):
			print("phase83: %s does not exist yet" % doc, file=sys.stderr)
			return 1
		original = d80.read(path)
		text = original
		for name in names:
			try:
				body = gen(name)
			except Exception as exc:				# noqa: BLE001
				print("phase83: block %s in %s: %s" % (name, doc, exc),
				      file=sys.stderr)
				return 1
			new = d80.replace_block(text, name, body)
			if new == text:
				continue
			if write:
				text = new
			else:
				drift.append("%s:%s" % (doc, name))
		if write and text != original:
			with open(path, "w", encoding="utf-8") as fh:
				fh.write(text)
			print("wrote   %s" % doc)
	if drift:
		for name in drift:
			print("phase83: the %s block disagrees with the data — regenerate" % name,
			      file=sys.stderr)
		return 1
	seen = sum(len(b) for b in blocks.values())
	print("ok:   all %d generated block(s) in %s agree with the data"
	      % (seen, " and ".join(sorted(blocks))))
	return 0


def cmd_check(_args):
	rc = cmd_docs([])
	version, arts = artifacts()
	missing = [a["artifact"] for a in arts if a["bytes"] == "MISSING"]
	if missing:
		print("phase83: the release has no %s" % ", ".join(missing), file=sys.stderr)
		rc = 1
	manifest = os.path.join(GOLDEN, "release.tsv")
	if not os.path.exists(manifest):
		print("phase83: no %s — run `python3 qa/phase83/release.py manifest`"
		      % os.path.relpath(manifest, PORT), file=sys.stderr)
		rc = 1
	else:
		rows = audit.read_tsv(manifest)
		fresh = {a["artifact"]: a for a in arts}
		for r in rows:
			now = fresh.get(r["artifact"])
			if now is None or now["sha256"] != r["sha256"][:32]:
				print("phase83: %s on disk is not what the manifest recorded — the "
				      "manifest predates the artifact, or the artifact moved"
				      % r["artifact"], file=sys.stderr)
				rc = 1
	if rc == 0:
		print("ok:   the release manifest, the artifacts and the documents agree "
		      "(version %s)" % version)
	return rc


def d80_begin(name):
	return p80().BEGIN % name


def d80_end(name):
	return p80().END % name


def cmd_blocks(_args):
	"""Every generated block the documents promise is there, and is not empty.

	`docs` proves the blocks agree with the data; this proves they exist at all, which
	is the failure mode of a generator that was interrupted mid-write: the prose stays
	and the table is simply gone, and a reader never notices a table they never saw.
	"""
	bad = []
	for doc, blocks in BLOCKS.items():
		path = os.path.join(PORT, doc)
		if not os.path.exists(path):
			bad.append("%s does not exist" % doc)
			continue
		text = audit.read(path)
		for name in blocks:
			b, e = d80_begin(name), d80_end(name)
			if text.count(b) != 1:
				bad.append("%s: %d '%s' block(s), expected exactly 1"
				           % (doc, text.count(b), name))
				continue
			if text.count(e) != 1:
				bad.append("%s: the '%s' block opens and never closes" % (doc, name))
				continue
			body = text.split(b, 1)[1].split(e, 1)[0].strip()
			if len(body.splitlines()) < 3:
				bad.append("%s: the '%s' block is empty" % (doc, name))
			elif body.splitlines()[0].startswith("<!-- generated by"):
				if len(body.splitlines()) < 4:
					bad.append("%s: the '%s' block has a notice and no table"
					           % (doc, name))
	if bad:
		for line in bad:
			print("phase83: %s" % line, file=sys.stderr)
		return 1
	print("ok:   %d document(s), %d generated block(s), all present and non-empty"
	      % (len(BLOCKS), sum(len(v) for v in BLOCKS.values())))
	return 0


def cmd_suite(args):
	"""Record the suite totals a packaged bundle reported, for the handover to quote.

	The handover's state table must not type 199/159/3460: it reads them from here, and
	here records which binary reported them and when. A table that names its bundle is
	the difference between a number and a measurement.
	"""
	def flag(name, default=None):
		for i, a in enumerate(args):
			if a == name and i + 1 < len(args):
				return args[i + 1]
		return default

	binary = flag("--binary")
	core, buf = flag("--core"), flag("--buffer")
	view = flag("--view")
	if not all((binary, core, buf, view)):
		print("phase83: suite needs --binary --core --buffer --view", file=sys.stderr)
		return 1
	if not os.path.exists(binary):
		print("phase83: the bundle that reported the totals does not exist: %s"
		      % binary, file=sys.stderr)
		return 1
	audit.write_tsv(os.path.join(GOLDEN, "suite.tsv"),
	                "The suite totals the sources report inside a staged, signed "
	                "bundle, with the bundle that reported them and the date. "
	                "`docs/HANDOVER.md`'s state table is generated from this file, so "
	                "the handover quotes a measurement rather than a number someone "
	                "remembered.",
	                ["core", "buffer", "view", "binary", "date"],
	                [{"core": core, "buffer": buf, "view": view,
	                  # Absolute, not relative to the port: the bundle that reported
	                  # the totals is a staging directory outside this tree, and a
	                  # path that climbs out of the repository four times to get
	                  # there is not a citation anybody can read.
	                  "binary": os.path.abspath(binary),
	                  "date": datetime.datetime.now().strftime("%Y-%m-%d %H:%M")}],
	                by="qa/phase83/run.sh suite (qa/phase83/release.py)")
	print("wrote %s: %s / %s / %s from %s"
	      % (os.path.relpath(os.path.join(GOLDEN, "suite.tsv"), PORT),
	         core, buf, view, os.path.abspath(binary)))
	return 0


def cmd_reference_version(_args):
	"""The version the Windows release carries, read from the reference's own header.

	The release notes print a version, and the artifact is named after it, and a plugin
	reads it back through `NPPM_GETNPPVERSION`. Four notations of one fact is Phase 81's
	rule; this is the fifth and the only one outside this tree — `resource.h`'s
	`VERSION_PRODUCT_VALUE`, which is what the reference's installer and its About
	dialog are built from. If the reference moves on and nobody notices, the release
	notes are quietly describing a different program.
	"""
	text = audit.read(os.path.join(audit.REF, "PowerEditor/src/resource.h"))
	m = re.search(r"#\s*define\s+VERSION_PRODUCT_VALUE\s+L\"([0-9.]+)", text)
	if not m:
		print("phase83: no VERSION_PRODUCT_VALUE in the reference's resource.h — the "
		      "reference moved its version somewhere else and this gate needs to know "
		      "where", file=sys.stderr)
		return 1
	want = m.group(1)

	# This used to be one equation — "the artifacts are named what the reference
	# releases" — and it was wrong in a way that only a port can get into. A port
	# has two versions and they answer different questions:
	#
	#   the UPSTREAM version (`NppCore::version()`) says which release of the
	#   Windows program this code was ported from. It is what that function
	#   returns, what NPPM_GETNPPVERSION answers in its internal notation, and the
	#   number this gate exists to watch: if the reference moves on and nobody
	#   notices, the release notes are quietly describing a different program.
	#   the PORT version (`NppPortVersion`) says which release of THIS repository a
	#   person downloaded. It is what the bundle declares, what the artifacts are
	#   named after and what the GitHub release is tagged.
	#
	# Equating them meant the second number could not exist. So: two checks, one per
	# axis, each comparing against the source that owns it rather than against a
	# copy of the other.
	up = upstream_version()
	if up is None:
		print("phase83: NppCore::version() is not readable in NppCore/src/NppCore.cpp — "
		      "the port's upstream axis has no home for this gate to read", file=sys.stderr)
		return 1
	if up != want:
		print("phase83: the reference releases %s and the port says it was ported from %s"
		      % (want, up), file=sys.stderr)
		return 1

	have, _short, _id = release_version()
	if have is None:
		print("phase83: no artifacts under build/pkg/ to compare with", file=sys.stderr)
		return 1
	port = port_version()
	if port is None:
		print("phase83: NppPortVersion is not readable in NppCore/include/NppProductName.h",
		      file=sys.stderr)
		return 1
	if have != port:
		print("phase83: the artifacts are named %s and the seam says the port is %s — one "
		      "of them is stale, and the one a person acts on is the file name"
		      % (have, port), file=sys.stderr)
		return 1
	print("ok:   the reference releases %s and the port says it was ported from %s; the "
	      "artifacts carry the port's own %s" % (want, up, port))
	return 0


def main(argv):
	if not argv:
		print(__doc__)
		return 2
	cmd = argv[0]
	return {"manifest": cmd_manifest, "docs": cmd_docs, "check": cmd_check,
	        "blocks": cmd_blocks, "suite": cmd_suite,
	        "reference": cmd_reference_version}.get(cmd, lambda a: 2)(argv[1:])


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
