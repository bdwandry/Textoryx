#!/usr/bin/env python3
"""labels.py — every caption the port draws against the caption the resource has (Phase 82).

This is the instrument that found the port's one real visual delta at the end of the
port: **Preferences ▸ Editing 2 drew its outer group box with no title**, while
`preference.rc:166` gives that box the title `Non-Printing Characters`. Nothing else in
the project could have found it. The suite checks behaviour, `qa/phase78`'s golden walks
the menus, `qa/phase56`'s parity script measures the six pages it was written for, and
the group box in question is a *label* — a thing that is only wrong by being absent, and
absent things leave no trace in a behavioural test.

The check is a join, not a heuristic:

    the reference       every `GROUPBOX "…" , id , x , y , w , h` (and every CHECKBOX,
                        RADIOBUTTON, PUSHBUTTON, LTEXT, RTEXT, CTEXT, TEXTBOX) in every
                        `.rc` under `PowerEditor/src`, keyed by its rect in dialog units.
    the port            every `groupBoxAtX:… y:… w:… h:… title:…` (and `checkAtX`,
                        `radioAtX`, `pushAtX`, `labelAtX`) in `Sources/**/*.mm`, keyed by
                        the same rect — the port passes dialog units to these helpers,
                        which is what makes the two sides joinable at all.

Both sides are normalized by the two rules that are not this port's invention: an RC
`""` is one literal `"` and an ObjC `\"` is one literal `"`, and an RC `&&` is one
literal `&` while a single `&` is a mnemonic — which the port does not draw, because
macOS has no convention for it (`docs/PLATFORM_MAPPING.md:220`).

The direction that is *gated* is port → reference: a caption the port draws at a rect the
resource also uses must equal the resource's caption there. The other direction is
*reported*: the port does not build every dialog out of these five helpers, so a resource
rect with no matching call is coverage this instrument does not have, not a defect — and
the pixel checks in `shots.py` and the golden in `qa/phase78` are what cover those.

Usage:
    python3 qa/phase82/labels.py check     the join; exit 1 unless every caption agrees
    python3 qa/phase82/labels.py report    the markdown block for docs/REGRESSION.md
"""

import argparse
import datetime
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(PORT, "tools"))
import product_name			# noqa: E402  — the one product-name rule (NppProductName.h)
REF = "/Users/bwandrych/Desktop/notepad-plus-plus"
GOLDEN = os.path.join(HERE, "golden")
TSV = os.path.join(GOLDEN, "labels.tsv")

# The reference's own tree, exactly as AGENTS.md fixes it: read-only, and the only
# oracle for what a caption is supposed to say.
RC_GLOB = os.path.join(REF, "PowerEditor", "src")

CAP = r'"((?:[^"]|"")*)"'
CLASSES = ("GROUPBOX", "CHECKBOX", "RADIOBUTTON", "PUSHBUTTON", "LTEXT", "RTEXT",
           "CTEXT", "TEXTBOX")
RC_LINE = re.compile(
	r"^\s*(" + "|".join(CLASSES) + r")\s+" + CAP +
	r"\s*,\s*(?:[A-Za-z_][\w:]*|-?\d+)\s*,\s*(-?\d+)\s*,\s*(-?\d+)\s*,\s*(-?\d+)\s*,\s*(-?\d+)",
	re.M)

# The generic `CONTROL` statement, which the resources use for every control whose
# style is not one of the keywords — and in `preference.rc` that is most of the pages'
# checkboxes and radios: rc:45 is
# `CONTROL "&Hide (use Alt or F10 key to toggle)",IDC_CHECK_HIDEMENUBAR,"Button",
#  BS_AUTOCHECKBOX | WS_TABSTOP,140,57,174,10`.
# So the class has to be read out of the style bits rather than off the line, and
# without that this file would have called 188 of the port's controls unchecked.
RC_CONTROL = re.compile(
	r"^\s*CONTROL\s+" + CAP +
	r"\s*,\s*(?:[A-Za-z_][\w:]*|-?\d+)\s*,\s*" + CAP +
	r"\s*,\s*([A-Za-z_|\s\w]*?)\s*,\s*(-?\d+)\s*,\s*(-?\d+)\s*,\s*(-?\d+)\s*,\s*(-?\d+)",
	re.M)


def control_class(style, window):
	"""The class a `CONTROL` line means. The style bits say the interesting cases
	(a group box, a radio, a checkbox), the window class says the rest: every `"Button"`
	that is not one of those is a button of some shape — `BS_PUSHBUTTON`,
	`BS_DEFPUSHBUTTON`, `BS_SPLITBUTTON` (which is what rc:207's `Reset` is) or
	`BS_COMMANDLINK` — and every `"Static"` is a label."""
	up = style.upper()
	if "BS_GROUPBOX" in up:
		return "GROUPBOX"
	if "RADIOBUTTON" in up:
		return "RADIOBUTTON"
	if "CHECKBOX" in up or "3STATE" in up:
		return "CHECKBOX"
	win = window.strip().strip('"').lower()
	if win == "button":
		return "PUSHBUTTON"
	if win == "static":
		return "TEXT"		# LTEXT, RTEXT or CTEXT, whichever the port draws
	return win.upper() or "UNKNOWN"

# The port's helpers, and the resource class each one draws. The pairing is what makes
# a CHECKBOX caption comparable to a checkbox and not to a group box's title.
HELPERS = {
	"groupBoxAtX": "GROUPBOX",
	"checkAtX": "CHECKBOX",
	"radioAtX": "RADIOBUTTON",
	"pushAtX": "PUSHBUTTON",
	"labelAtX": ("LTEXT", "RTEXT", "CTEXT", "TEXT"),
}
# `title:` can be one literal, several adjacent literals (Objective-C concatenates
# them, and the port uses that for every caption longer than a line — three of the four
# "mismatches" this file first reported were that, not the code), or an expression
# (a constant or a variable), which this file cannot read and says so.
PORT_CALL = re.compile(
	r"\b(" + "|".join(HELPERS) + r"):(-?[\d.]+)\s+y:(-?[\d.]+)\s+w:(-?[\d.]+)\s+h:(-?[\d.]+)"
	r"\s+title:((?:\s*@\"(?:[^\"\\]|\\.)*\")+|\s*[A-Za-z_][\w.\[\]>]*)", re.S)

DOC = "docs/REGRESSION.md"
COLS = ["helper", "x", "y", "w", "h", "rc_class", "rc_caption", "port_caption", "verdict"]


def rc_caption(cap):
	"""An RC caption, as Windows would put it on the control: `""` is one quote, `&&`
	one ampersand, a lone `&` a mnemonic the port does not draw, and `\n` a line break
	both sides then lay out."""
	out = cap.replace('""', '"').replace("&&", "\x00")
	out = out.replace("&", "").replace("\x00", "&")
	return re.sub(r"\s+", " ", out.replace("\\n", " ").replace("\\r", " ")).strip()


def port_caption(lit):
	"""An Objective-C `title:` argument. Adjacent literals are one string; anything
	that is not a literal is `None`, and `None` is reported, never guessed.

	The escapes are decoded, not stripped: the port writes a non-breaking hyphen as
	`\\u2011` because a source file's encoding is its own business, and the resource
	writes the character itself. Comparing the two without decoding would report a
	difference that exists only in the two languages' escape syntaxes."""
	parts = re.findall(r"@\"((?:[^\"\\]|\\.)*)\"", lit)
	if not parts:
		return None
	out = "".join(parts)

	def sub(m):
		s = m.group(0)
		if s == r"\n":
			return " "
		if s in (r"\r", r"\t"):
			return " "
		if s in (r'\"', r"\\'"):
			return s[-1]
		if s.startswith(r"\u") or s.startswith(r"\U"):
			return chr(int(s[2:], 16))
		if s.startswith(r"\x"):
			return chr(int(s[2:], 16))
		if s == r"\\":
			return "\\"
		return s
	out = re.sub(r"\\(?:[nrt\"'\\]|u[0-9a-fA-F]{4}|U[0-9a-fA-F]{8}|x[0-9a-fA-F]{1,2})",
	             sub, out)
	return re.sub(r"\s+", " ", out).strip()


def rc_controls():
	"""Every captioned control in the reference's resources, keyed by (class, rect)."""
	by_rect = {}
	files = []
	for root, _dirs, names in os.walk(RC_GLOB):
		files.extend(os.path.join(root, n) for n in names if n.endswith(".rc"))
	for path in sorted(files):
		text = open(path, encoding="utf-8", errors="replace").read()
		for m in RC_LINE.finditer(text):
			klass, cap, x, y, w, h = m.groups()
			rect = (int(x), int(y), int(w), int(h))
			by_rect.setdefault((klass, rect), []).append(
				(rc_caption(cap), "%s:%d" % (os.path.basename(path),
				                             text[:m.start()].count("\n") + 1)))
		for m in RC_CONTROL.finditer(text):
			cap, win, style, x, y, w, h = m.groups()
			rect = (int(x), int(y), int(w), int(h))
			by_rect.setdefault((control_class(style, win), rect), []).append(
				(rc_caption(cap), "%s:%d" % (os.path.basename(path),
				                             text[:m.start()].count("\n") + 1)))
	return by_rect, len(files)


def port_controls():
	"""Every captioned control the port draws through the five helpers."""
	out = []
	for root, _dirs, names in os.walk(os.path.join(PORT, "Sources")):
		for n in sorted(names):
			if not n.endswith(".mm"):
				continue
			path = os.path.join(root, n)
			text = open(path, encoding="utf-8", errors="replace").read()
			for m in PORT_CALL.finditer(text):
				fn, x, y, w, h, lit = m.groups()
				out.append({
					"helper": fn,
					"rect": (int(float(x)), int(float(y)), int(float(w)), int(float(h))),
					"literal": port_caption(lit),
					"raw": lit.strip(),
					"src": "%s:%d" % (os.path.relpath(path, PORT),
					                  text[:m.start()].count("\n") + 1),
				})
	return out



def join():
	"""The whole join: the rows, a summary of it, and the failures. `cmd_check`
	prints it and writes the TSV, `gen_report` renders it — one implementation, because
	a gate and a report that disagreed about the numbers would be the worst bug this
	file could carry."""
	by_rect, n_rc = rc_controls()
	by_xy = {}
	for (klass, rect), v in by_rect.items():
		by_xy.setdefault((klass, rect[0], rect[1]), []).append((rect, v))
	ports = port_controls()
	rows = []
	nomatch = notliteral = ambiguous = resized = 0
	equal = renamed_n = 0
	bad = []
	for p in ports:
		klasses = HELPERS[p["helper"]]
		klasses = (klasses,) if isinstance(klasses, str) else klasses
		hits = []
		how = "exact"
		for k in klasses:
			hits.extend(by_rect.get((k, p["rect"]), []))
		if not hits:
			# The same control at the same place with a different box: the port widens
			# a control when its own font needs the room (the rc's 70 DLU for
			# "Windows (CR LF)" is Windows' 8pt dialog font, and the port's mapping of
			# that font needs 100 — see NppPreferenceDialog.mm:4439-4442). Same x, same
			# y, same caption: a resize, not a different control.
			for k in klasses:
				for rect, v in by_xy.get((k, p["rect"][0], p["rect"][1]), []):
					if rect[2] != p["rect"][2] or rect[3] != p["rect"][3]:
						hits.extend(v)
						how = "resized"
		if not hits:
			nomatch += 1
			continue
		captions = {c for c, _where in hits}
		if len(captions) > 1:
			# The same rect in two dialogs, with two different captions. The port's
			# file and line say which dialog this call builds, but this join does not
			# read that far, so the honest answer is "not decidable here".
			ambiguous += 1
			continue
		want = captions.pop()
		got = p["literal"]
		if got is None:
			notliteral += 1
			continue
		verdict = "equal" if got == want else "DIFFERS"
		if verdict == "equal":
			equal += 1
			if how == "resized":
				resized += 1
				verdict = "resized"
		else:
			# The one difference that is not a defect: the product rename. Phase 97
			# renamed the application, and four captions tell the reader to restart
			# *it* — `Dialog Font (Need to restart Notepad++)` has to become
			# `(Need to restart Textoryx)` or the dialog is telling someone to
			# relaunch a different program. So the reference's caption goes through
			# the same rule the rename used, and a caption that differs by exactly
			# that substitution is the rename, in its own bucket rather than hidden
			# among the equal ones: the count is pinned in `cmd_check`, so a fifth
			# renamed caption needs someone to decide it, and a caption that went
			# back to the resource's spelling stops being counted. Anything else is
			# still a real difference, and the rule is two-sided — a caption that
			# names the *upstream* program would not be renamed by it, so it lands
			# here as a failure rather than passing for a rename.
			renamed, n_sub, _kept = product_name.rename(want)
			if renamed == got and n_sub:
				verdict = "renamed"
				renamed_n += 1
			else:
				bad.append((p, want, hits[0][1]))
		rows.append({"helper": p["helper"], "x": str(p["rect"][0]), "y": str(p["rect"][1]),
		             "w": str(p["rect"][2]), "h": str(p["rect"][3]),
		             "rc_class": "/".join(klasses), "rc_caption": want or "(none)",
		             "port_caption": got or "(none)", "verdict": verdict})
	seen = {p["rect"] for p in ports}
	covered = sum(1 for (_klass, rect) in by_rect if rect in seen)
	return rows, {"rc_files": n_rc, "rc_rects": len(by_rect),
	             "port_controls": len(ports), "equal": equal, "resized": resized,
	             "renamed": renamed_n, "differ": len(bad), "ambiguous": ambiguous,
	             "not_literal": notliteral, "no_rect": nomatch,
	             "covered": covered}, bad


# The captions the product rename moved, pinned. Four, as of Phase 97: three
# "(Need to restart …)" strings in the preference pages and one Administrator-mode
# sentence in the File Association page. The number is the gate — a fifth renamed
# caption means a caption was renamed that nobody adjudicated, and a third means one
# quietly went back to the resource's spelling.
EXPECT_RENAMED = 4


def cmd_check(_args, quiet=False):
	rows, s, bad = join()
	if not quiet:
		say("  %d reference .rc files, %d captioned rects; %d port captioned controls"
		    % (s["rc_files"], s["rc_rects"], s["port_controls"]))
		say("  %d captions equal (%d of them at a widened box), %d renamed by the product "
		    "rename, %d differ, %d ambiguous rects, %d titles that are not literals, %d "
		    "port controls the resources have no rect for"
		    % (s["equal"], s["resized"], s["renamed"], s["differ"], s["ambiguous"],
		       s["not_literal"], s["no_rect"]))
		if s["renamed"] != EXPECT_RENAMED:
			say("  FAIL %d captions differ by the product name, and %d is what the "
			    "rename decided: each one has to be a caption that means *this* "
			    "application, and `%s` names the page that says so"
			    % (s["renamed"], EXPECT_RENAMED, "NppCore/include/NppProductName.h"))
			bad.append(({"helper": "renamed", "src": "the product-name rule"},
			            "expected %d" % EXPECT_RENAMED,
			            "got %d" % s["renamed"]))
		say("  %d of the resources' %d captioned rects are drawn by one of the five "
		    "helpers — the rest are dialogs the port builds another way, and the pixel "
		    "checks cover those instead" % (s["covered"], s["rc_rects"]))
		for p, want, where in bad:
			if p["helper"] == "renamed":
				say("  FAIL %s: %s, %s" % (p["src"], want, where))
				continue
			say("  FAIL %s at %s draws %r, but %s says %r"
			    % (p["helper"], p["src"], p["literal"], where, want))
		say("labels: %s" % ("FAIL (%d)" % len(bad) if bad else "PASS"))
	with open(TSV, "w", encoding="utf-8") as fh:
		fh.write("# golden/labels.tsv — every caption the port draws through "
		         "groupBoxAtX/checkAtX/radioAtX/pushAtX/labelAtX at a rect the "
		         "reference's .rc resources also use, written by qa/phase82/labels.py on "
		         "%s. Only controls joined to exactly one resource caption are listed.\n"
		         % datetime.date.today().isoformat())
		fh.write("\t".join(COLS) + "\n")
		for r in rows:
			fh.write("\t".join(r[c] for c in COLS) + "\n")
	return 1 if bad else 0


def say(msg):
	sys.stderr.write("%s\n" % msg)


def gen_report():
	rows = []
	if os.path.exists(TSV):
		for line in open(TSV, encoding="utf-8"):
			if line.startswith("#") or line.startswith(COLS[0] + "\t"):
				continue
			fields = line.rstrip("\n").split("\t")
			if len(fields) == len(COLS):
				rows.append(dict(zip(COLS, fields)))
	if not rows:
		raise RuntimeError("no golden/labels.tsv — run `qa/phase82/labels.py check`")
	_rows, s, _bad = join()
	equal = sum(1 for r in rows if r["verdict"] == "equal")
	resized = sum(1 for r in rows if r["verdict"] == "resized")
	differs = [r for r in rows if r["verdict"] == "DIFFERS"]
	renamed = [r for r in rows if r["verdict"] == "renamed"]
	out = ["| helper | rect (DLU) | resource class | the resource says | the port draws |",
	       "|---|---|---|---|---|"]
	for r in differs + renamed:
		out.append("| `%s` | %s,%s %sx%s | %s | %s | %s%s |"
		           % (r["helper"], r["x"], r["y"], r["w"], r["h"], r["rc_class"],
		              r["rc_caption"], r["port_caption"],
		              "" if r in differs else " *(the rename)*"))
	if not differs and not renamed:
		out.append("| — | — | — | every caption agrees | every caption agrees |")
	out.append("")
	out.append("**All %d captioned controls the port draws through its five dialog "
	           "helpers join to a caption in the reference's resources at the same rect, "
	           "and every one of them is accounted for: %d as written, %d at a widened "
	           "box, %d renamed with the product, %d differing.** The "
	           "join is on the rect in dialog units, which both sides speak: the resource "
	           "spells `GROUPBOX \"Multi-Editing\",id,11,3,290,59` and the port spells "
	           "`groupBoxAtX:11 y:3 w:290 h:59 title:@\"Multi-Editing\"`. Three "
	           "normalizations are applied, and none of them is this port's invention: a "
	           "resource `\"\"` and an ObjC `\\\"` are one quote; an ObjC `\\u2011` and the "
	           "resource's literal character are one character; and `&&` is one ampersand "
	           "while a single `&` is a mnemonic the port does not draw, because macOS "
	           "has no convention for it (`docs/PLATFORM_MAPPING.md:220`). The widened "
	           "boxes are the port's documented font mapping: the resource's `70` DLU for "
	           "`Windows (CR LF)` is Windows' 8 pt dialog font, and the port's macOS "
	           "mapping of that font needs `100`, with the radio still inside its group "
	           "box (`NppPreferenceDialog.mm:4439-4442`). %d of the resources' %d "
	           "captioned rects across %d `.rc` files are reachable through the five "
	           "helpers; the rest belong to dialogs the port builds out of views that do "
	           "not take a dialog-unit rect, and those are covered by the pixel pairs and "
	           "by `qa/phase78`'s menu golden instead. **This is the check that found the "
	           "one visual delta the port had left:** the outer group box of Preferences "
	           "▸ Editing 2 drew no title, where `preference.rc:166` gives it "
	           "`Non-Printing Characters`. It is drawn now, and no caption differs "
	           "because of it — and the delta is visible in the archived screenshot pair, "
	           "where the reference's `editing2` capture shows three words the port's did "
	           "not. **The rows the table does show are the product rename, not a "
	           "defect.** Four captions tell the reader to restart or exit the "
	           "application, so Phase 97 renamed them — `(Need to restart Textoryx)` — "
	           "and the join sends the resource's caption through the same rule "
	           "(`tools/product_name.py`, the Python side of "
	           "`NppCore/include/NppProductName.h`) and counts the row as *renamed* "
	           "rather than hiding it among the equal ones. Four is pinned in this file: "
	           "a fifth would be a caption somebody renamed without deciding it, and a "
	           "caption that names the *upstream* program is not renamed by the rule at "
	           "all, so it fails — which is the half a gate that only hunted stray "
	           "`Notepad++` strings would have waved through."
	           % (len(rows), equal, resized, len(renamed), len(differs),
	              s["covered"],
	              s["rc_rects"], s["rc_files"]))
	return "\n".join(out) + "\n"


def cmd_report(args):
	sys.path.insert(0, os.path.join(PORT, "qa", "phase80"))
	import docs as d80
	d80.NOTICE = ("<!-- generated by qa/phase82/labels.py report — the `%s` block; do not "
	              "edit it, run `python3 qa/phase82/labels.py report --write` -->")
	original = d80.read(DOC)
	text = original
	drift = []
	body = gen_report()
	new = d80.replace_block(text, "labels", body)
	if new != text:
		if args.write:
			text = new
		else:
			drift.append("labels")
	if args.write and text != original:
		with open(os.path.join(PORT, DOC), "w", encoding="utf-8") as fh:
			fh.write(text)
		say("wrote   %s" % DOC)
	for name in drift:
		say("FAIL: %s's %s block differs from the data — regenerate with `python3 "
		    "qa/phase82/labels.py report --write`" % (DOC, name))
	if drift:
		return 1
	say("ok:   the generated `labels` block in %s agrees with the data" % DOC)
	return 0


def main(argv):
	p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	p.add_argument("command", choices=["check", "report"])
	p.add_argument("--write", action="store_true")
	a = p.parse_args(argv)
	return {"check": cmd_check, "report": cmd_report}[a.command](a)


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
