#!/usr/bin/env python3
"""Write golden/exceptions.tsv from the current gaps, with the reference's own line cited.

The file is reviewed, not trusted — but writing 55 rows by hand invites a citation that
was guessed rather than looked up, and a guessed citation is worse than no citation. So
this script asks the join what differs and takes the citation from the parser's record of
which template line each control came from. The reason text is the author's, chosen per
claim; the script cannot invent a difference (it reads the measurement) and cannot drop
one (the join fails while any gap is unexplained).

Run it, read the file it writes, then run ./run.sh stale: a row whose difference has gone
away is a lie by omission, and `stale` is what catches that.

    python3 qa/phase79/mkexceptions.py > qa/phase79/golden/exceptions.tsv
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import checklist as C

# The reasons, per claim. Each says what the reference does, why the port differs, and
# what the user gets. The order rows are individual because each is a different layout
# decision; the not-rc-stop rows share one reason because they share one cause — the
# Windows dialog convention that a push button is not a tab stop, which is a property of
# the templates as a whole rather than of any one control.
NOT_RC_STOP = ("the reference's template keeps this control out of its tab order "
               "(no WS_TABSTOP) and its dialog manager follows the template; AppKit "
               "makes every enabled control a stop, so the port's Tab order is a "
               "superset — the reference's route is intact and Tab additionally reaches "
               "what the reference expects you to click")

ORDER = {
	("IDD_STRING_DLG", "push", "OK"):
		"macOS puts the default button right of Cancel; the template declares OK first",
	("IDD_FIND_REPLACE_DLG", "push", "Find Next"):
		"the port's builder adds the Find-mode controls in reading order; the reference's "
		"dialog manager walks the template's declaration order, which is not it",
	("IDD_SHORTCUTSCINT_DLG", "check", "CTRL"):
		"the port builds the conflict list first (it is the window's main control); the "
		"template declares it last, so its dialog manager reaches it last",
	("IDD_PLUGINSADMIN_DLG", "push", "Next"):
		"the port adds the tab strip before the search row; the reference creates its tab "
		"strip after the template's children, so it is last in the child list the dialog "
		"manager walks",
	("IDD_SHORTCUTMAPPER_DLG", "push", "✕"):
		"same as the Plugins Admin: the grid is created after the template's children, so "
		"the reference reaches it last and the port reaches it where it is drawn",
	("IDD_GLOBAL_USERDEFINE_DLG", "push", "Styler"):
		"the visible page's Styler buttons are met before the main dialog's own controls "
		"in the port's view tree; the reference's child dialogs are created after the "
		"main template's children, so their controls come last in its child list",
}

KIND = {
	("IDD_STYLER_DLG", "static", "Go to settings"):
		"the reference's clickable label is an LTEXT (ROLE_SYSTEM_STATICTEXT over the OS "
		"bridge); AppKit has no clickable static, so the port draws a borderless button "
		"and the role is AXButton — the label is still the accessible name",
	("IDD_STYLER_DLG", "static", "What is Global override?"):
		"the reference's clickable label is an LTEXT (ROLE_SYSTEM_STATICTEXT over the OS "
		"bridge); AppKit has no clickable static, so the port draws a borderless button "
		"and the role is AXButton — the label is still the accessible name",
}

EXTRA = {
	("IDD_STYLER_DLG", "push", "Go to settings"):
		"the same control as the kind row above, seen from the stop list: the join's "
		"template side calls it a static and the port's side calls it a button",
	("IDD_STYLER_DLG", "push", "What is Global override?"):
		"the same control as the kind row above, seen from the stop list: the join's "
		"template side calls it a static and the port's side calls it a button",
}

HEADER = """\
# golden/exceptions.tsv — every difference between the port's dialog Tab order and the
# reference's, with the reason and the citation that make it a decision instead of a gap.
#
# Columns: dialog, claim, kind, caption, reason, citation.
#
#   claim      which side of the join spoke: `not-rc-stop` (the port stops here and the
#              reference's template does not), `order` (the same control, met at a
#              different point of the walk), `kind` (the same control, a different kind
#              of control), `extra` (the port has a stop the reference's template has no
#              row for), `reach` (the reference stops here and the port cannot reach it —
#              there are none of these, and a row here would be a defect being excused).
#   citation   for a not-rc-stop row, the template line that keeps the control out of the
#              reference's tab order; for the others, the code that makes the difference.
#
# Written by qa/phase79/mkexceptions.py and then read. qa/phase79/checklist.py stale
# requires every row here to still describe a difference that exists; mode_join requires
# every difference to have a row. Together they are the reason the file cannot rot.
#
# dialog\tclaim\tkind\tcaption\treason\tcitation
"""


# The rows the map cannot answer, with the line that was read by hand.
#
# A not-rc-stop row is normally cited by the control's caption, but the Find dialog's
# resize toggle has no caption in the template (`PUSHBUTTON "",IDD_RESIZE_TOGGLE_BUTTON,
# 393,168,16,14`) while the port draws a glyph there, so the caption lookup cannot see it.
CITE_OVERRIDE = {
	("IDD_FIND_REPLACE_DLG", "not-rc-stop", "push", "˄"):
		"PowerEditor/src/ScintillaComponent/FindReplaceDlg.rc:98",
}

# …and the rows whose reason is not the claim's general one.
REASON_OVERRIDE = {
	("IDD_FIND_REPLACE_DLG", "not-rc-stop", "push", "˄"):
		"the template's resize toggle draws nothing and carries no WS_TABSTOP; the port "
		"draws the \u02c4 glyph there (the Tier-2 mapping the pixel phases recorded), so "
		"the port's stop has a caption the template has none for, and neither product "
		"puts it in the tab order",
}


def cite_for(cites, name, kind, caption):
	"""The template line a difference's control came from, or ""."""
	cite = cites.get((name, kind, caption), "")
	if cite:
		return cite
	# A composed window's rows are keyed by the sub-template the control is declared in.
	for t in C.rc_templates(name):
		cite = cites.get((t, kind, caption), "")
		if cite:
			return cite
	# And the join's two sides may name the kind differently for the same control (the
	# Style Configurator's clickable labels: a static over there, a button over here).
	for other in ("static", "push", "check", "radio", "edit", "text", "combo", "list"):
		if other == kind:
			continue
		cite = cites.get((name, other, caption), "")
		if cite:
			return cite
		for t in C.rc_templates(name):
			cite = cites.get((t, other, caption), "")
			if cite:
				return cite
	return ""


def main():
	d = C.Dump(C.DUMP)
	if not d.checked():
		return 1
	dialogs = d.dialogs()
	cites = C.rc_cite_map()
	seen = set()
	rows = []
	for name in sorted(dialogs):
		matched, port_only, order, reach = C.join_dialog(name, dialogs[name])
		for (claim, k, c) in C.verdict_rows(name, matched, port_only, order, reach):
			if (name, claim, k, c) in seen:
				continue
			seen.add((name, claim, k, c))
			if claim == "not-rc-stop":
				reason = NOT_RC_STOP
			elif claim == "order":
				reason = ORDER.get((name, k, c), "UNWRITTEN — say why")
			elif claim == "kind":
				reason = KIND.get((name, k, c), "UNWRITTEN — say why")
			elif claim == "extra":
				reason = EXTRA.get((name, k, c), "UNWRITTEN — say why")
			else:
				reason = "UNWRITTEN — a reach gap is a defect, not an exception"
			key = (name, claim, k, c)
			cite = CITE_OVERRIDE.get(key) or cite_for(cites, name, k, c)
			reason = REASON_OVERRIDE.get(key, reason)
			rows.append((name, claim, k, c, reason, cite))
	out = [HEADER]
	for r in rows:
		out.append("\t".join(x.replace("\t", " ") for x in r) + "\n")
	sys.stdout.write("".join(out))
	unwritten = sum(1 for r in rows if "UNWRITTEN" in r[4])
	uncited = sum(1 for r in rows if not r[5])
	sys.stderr.write("%d rows, %d without a written reason, %d without a citation\n"
	               % (len(rows), unwritten, uncited))
	return 0


if __name__ == "__main__":
	sys.exit(main())
