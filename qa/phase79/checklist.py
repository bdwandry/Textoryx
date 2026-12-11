#!/usr/bin/env python3
"""qa/phase79 — Accessibility (VoiceOver) and keyboard navigation, measured from outside.

Phase 79 gives the port two things the Windows original gets from the operating system
for free: an accessibility tree for the chrome it draws itself, and a dialog key loop.
Neither is demonstrable from inside the process — asking the port's own code what it set
is self-confirming, the trap Phase 76 wrote down — so this harness measures both the way
a screen reader and a keyboard user do:

  * the **tree** comes from `tools/nppax`, an AXUIElement client that attaches to the
    running port and prints what the Accessibility API answers;
  * the **drawn text** comes from the port's own dump (`NPP_QA_P79_AX_DUMP`), because
    only the view knows what it painted. The dump puts the drawn string next to the
    vended string on one row, and `chrome` requires the vended string to be what the
    outside client actually reads;
  * the **tab order** is compared against the reference's dialog templates: the
    WS_TABSTOP flags in the DIALOGEX blocks ARE the reference's Tab order
    (::IsDialogMessageW, run for every modeless dialog by Notepad_plus_Window.cpp:469,
    walks those controls in template order). Neither side is derived from the other.

Modes
  rc        the reference's templates, parsed, with its counts pinned.
  dump      the port's dump — every dialog's loop closed, an initial responder, and the
            text it draws equal to the text it vends.
  chrome    the outside AX tree against the dump: same items, same names, same verbs.
  tree      golden/tree.tsv — the outside tree's chrome rows, byte-identical.
  join      the two tab orders walked together, every row with a verdict.
  stale     the other half of an honest exceptions table: a reason whose difference has
            gone away is a lie by omission.
  golden    golden/join.tsv re-derived and required byte-identical.

Env: NPP_QA_P79_DUMP (the port's dump), NPP_QA_P79_AX (the nppax TSV),
NPP_QA_P79_BLESS=1 (rewrite the golden files instead of comparing), NPP_REF.
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = os.path.dirname(os.path.dirname(HERE))
REF = os.environ.get("NPP_REF", "/Users/bwandrych/Desktop/notepad-plus-plus")
DUMP = os.environ.get("NPP_QA_P79_DUMP", "/tmp/p79-qa/ax.tsv")
AXTREE = os.environ.get("NPP_QA_P79_AX", "/tmp/p79-qa/nppax.tsv")
GOLDEN = os.path.join(HERE, "golden")
BLESS = os.environ.get("NPP_QA_P79_BLESS") == "1"

sys.path.insert(0, HERE)
import rcstops									# noqa: E402

# The reference's own counts, pinned. The whole join keys off them: if the reference's
# templates change shape, this is where the phase notices, not in a join that quietly
# re-blessed itself.
REF_DIALOGS = 61
REF_CONTROLS = 956
REF_STOPS = 360

# The port's dialogs whose controls come from more than one template. The reference
# hosts sub-dialogs inside a parent (PreferenceDlg.cpp:301-307 creates the page dialogs
# as children of IDD_PREFERENCE_BOX; UserDlg.h keeps the styler dialogs inside
# IDD_GLOBAL_USERDEFINE_DLG), and the port builds the same union into one window, so one
# window's tab order is the concatenation of its templates'.
#
# The order of the list is the order the user meets them, not the order the headers
# declare them: the reference's ControlsTab calls TabBar::activateAt(0)
# (ControlsTab.cpp:32) on the vector built at UserDefineDialog.cpp:1054-1057, which puts
# "Folder && Default" on screen first, and the port's tab view lists the same four pages
# in the same order (NppUserDefineDialog.mm:847-850). The first entry is also what the
# join calls the visible page: everything after it is `other-page` until the user
# selects it, which is what the reference's dialog manager reports too — a control on a
# page that is not displayed is not in the tab order.
COMPOSE = {
	"IDD_PREFERENCE_BOX": ["IDD_PREFERENCE_BOX", "IDD_PREFERENCE_SUB_GENERAL"],
	"IDD_GLOBAL_USERDEFINE_DLG": ["IDD_GLOBAL_USERDEFINE_DLG", "IDD_FOLDER_STYLE_DLG",
	                              "IDD_KEYWORD_STYLE_DLG", "IDD_COMMENT_STYLE_DLG",
	                              "IDD_SYMBOL_STYLE_DLG"],
}

# Controls the reference does not put in a dialog template at all: its C++ creates them
# after the template's children exist. The .rc parser cannot see them, so a join that read
# only the templates would report the port's matching control as one the reference never
# had. Each row below is the style the reference actually created it with, because that
# style decides whether its dialog manager stops there — the same WS_TABSTOP flag the
# templates carry, written in C++ instead of in a template.
#
#   (kind, caption, stop, citation)
CODE_STOPS = {
	"IDD_FIND_REPLACE_DLG": [
		("control:systabcontrol32", "", True,
		 "FindReplaceDlg.cpp:360 _tab.init + :363-367 five insertAtEnd (Find, Replace, "
		 "Find in Files, Find in Projects, Mark); TabBar.cpp:66-67 WS_TABSTOP in the "
		 "style given to CreateWindowEx(WC_TABCONTROL)"),
	],
	"IDD_GLOBAL_USERDEFINE_DLG": [
		("control:systabcontrol32", "", True,
		 "UserDefineDialog.cpp:1059 _ctrlTab.createTabs(_wVector) over the four pages "
		 "named at :1054-1057; ControlsTab.h:40 'class ControlsTab final : public "
		 "TabBar', :48 TabBar::init; TabBar.cpp:66-67 WS_TABSTOP"),
	],
	"IDD_PLUGINSADMIN_DLG": [
		("control:systabcontrol32", "", True,
		 "pluginsAdmin.cpp:156 _tab.init + :160-164 insertAtEnd (available, updates, "
		 "installed, incompatible, disabled); TabBar.cpp:66-67 WS_TABSTOP"),
		("list", "", True,
		 "pluginsAdmin.h:113-116 PluginViewList::initView -> ListView.cpp:41-47 "
		 "CreateWindowExW(WC_LISTVIEW, WS_CHILD | WS_BORDER | LVS_REPORT | ...); five "
		 "exist, one per tab (pluginsAdmin.h:135 'ListView _ui'), and the selected tab's "
		 "is the one on screen; the template declares no WS_TABSTOP anywhere, so the "
		 "dialog manager's fallback makes every enabled visible child a stop"),
	],
	"IDD_SHORTCUTMAPPER_DLG": [
		("list", "", True,
		 "BabyGridWrapper.cpp:31-34 CreateWindowEx(0, L\"BABYGRID\", ..., WS_CHILD | "
		 "WS_VISIBLE | WS_TABSTOP | WS_BORDER); the grid's own window is the dialog's "
		 "child, so the LISTBOX BabyGrid.cpp:2843-2844 makes inside it is not, and is "
		 "not in the dialog's tab order"),
	],
}


def rc_cite_map():
	"""{(dialog, kind, caption): "PowerEditor/src/…/x.rc:LINE"} for the reference's side.

	An exceptions row that says "the template keeps this control out of the tab order" is
	worth nothing unless a reader can open the file at the line that does it. The first
	template row wins, which is the right answer for the captioned controls this is used
	for: a caption in one template names one control.
	"""
	out = {}
	for (d, i, kind, c, stop, vis, en, cid, path, line) in rc_rows():
		key = (d, kind, cap(c))
		if key in out:
			continue
		rel = path
		marker = "/PowerEditor/"
		if marker in path:
			rel = path[path.index(marker) + 1:]
		out[key] = "%s:%d" % (rel, line)
	return out


def code_controls(dialog):
	"""The code-created rows, in the shape rc_controls() returns them."""
	return [(dialog, k, c, bool(stop)) for (k, c, stop, _cite) in CODE_STOPS.get(dialog, [])]


# The two sides name a control's kind at different levels, and one pair of names is not
# a difference: the reference's tab strip is WC_TABCONTROL (SysTabControl32 in the
# templates), and the port's stand-in for it is AppKit's tab view or segmented control,
# chosen in the pixel phases for the look Win32 draws. Everything else the two sides
# agree on already — check is check, comboedit is an editable combo on both.
KIND_EQUIV = {
	"control:systabcontrol32": "tabs",
	"nstabviewsegmentedcontrol": "tabs",
	"nstabview": "tabs",
	"nssegmentedcontrol": "tabs",
}


def kind_eq(rc_kind, port_kind):
	"""Do these two kind names mean the same control?"""
	a = KIND_EQUIV.get(rc_kind.lower(), rc_kind.lower())
	b = KIND_EQUIV.get(port_kind.lower(), port_kind.lower())
	return a == b


def cap(c):
	"""Both sides spell 'no caption' differently: the dump leaves the field empty, the
	ctl rows write a dash, the templates have nothing at all."""
	return "" if c in ("", "-") else c


# ---------------------------------------------------------------------------
# the port's dump
# ---------------------------------------------------------------------------

class Dump:
	"""The TSV one launch writes (-[_qa79CollectAx] in Sources/App/AppDelegate.mm).

	Header lines carry what the port states about itself; rows are
	menubar/toolbar/tabbar/statusbar/mainloop/dialog/stop/ctl.
	"""

	def __init__(self, path):
		self.headers = {}
		self.rows = []
		if not os.path.exists(path):
			raise SystemExit("no dump at %s — run ./run.sh dump first" % path)
		for line in open(path, encoding="utf-8"):
			line = line.rstrip("\n")
			if not line:
				continue
			if line.startswith("#"):
				f = line[1:].split("\t")
				self.headers[f[0].strip()] = f[1].strip() if len(f) > 1 else ""
				continue
			self.rows.append(line.split("\t"))

	def checked(self):
		"""Fail loudly on a dump that did not finish: the seam catches its own
		exceptions and writes what it has, so a truncated file must never read as a
		small-but-valid one."""
		if "exception" in self.headers:
			print("  FAIL: the dump's collector threw: %s %s"
			      % (self.headers.get("exception"), self.headers.get("reason", "see the log")))
			return False
		if "done" not in self.headers:
			print("  FAIL: the dump has no '# done' trailer — it was cut short")
			return False
		return True

	def of(self, kind):
		return [r for r in self.rows if r[0] == kind]

	def dialogs(self):
		"""{name: {stops: [(kind, caption)], ctls: [(kind, caption, why)], ...}}"""
		out = {}
		for r in self.of("dialog"):
			out[r[1]] = {"stops": int(r[2]), "cycle": r[3], "initial": r[4],
			             "built": r[5], "list": [], "ctls": []}
		for r in self.of("stop"):
			if r[1] in out:
				out[r[1]]["list"].append((r[3], cap(r[4] if len(r) > 4 else "")))
		for r in self.of("ctl"):
			if r[1] in out:
				out[r[1]]["ctls"].append((r[3], cap(r[4] if len(r) > 4 else ""),
				                          r[5] if len(r) > 5 else "?",
				                          r[6] if len(r) > 6 else ""))
		return out


# ---------------------------------------------------------------------------
# the reference's side
# ---------------------------------------------------------------------------

_RC_ROWS = None


def rc_rows():
	global _RC_ROWS
	if _RC_ROWS is None:
		_RC_ROWS = rcstops.all_rows()
	return _RC_ROWS


def rc_templates(dialog):
	return COMPOSE.get(dialog, [dialog])


def rc_controls(dialog):
	"""[(template, kind, caption, stop)] in the order the reference's dialog manager walks,
	for one port window.

	The template's own children first, in template order, with the templates of a composed
	window concatenated; then CODE_STOPS, because a control the C++ creates after
	DialogBoxIndirect has instantiated the template is last in the child list the dialog
	manager walks.
	"""
	out = []
	for t in rc_templates(dialog):
		for (d, i, kind, c, stop, vis, en, cid, _path, _line) in rc_rows():
			if d == t:
				out.append((t, kind, c, bool(stop)))
	out += code_controls(dialog)
	return out


# ---------------------------------------------------------------------------
# the exceptions table
# ---------------------------------------------------------------------------

def read_exceptions():
	"""golden/exceptions.tsv — every difference between the two tab orders, with the
	reason and the citation that turn it into a decision instead of a gap."""
	rows = []
	path = os.path.join(GOLDEN, "exceptions.tsv")
	if not os.path.exists(path):
		return rows
	for line in open(path, encoding="utf-8"):
		line = line.rstrip("\n")
		if not line or line.startswith("#"):
			continue
		f = line.split("\t")
		if len(f) < 6:
			continue
		rows.append({"dialog": f[0], "claim": f[1], "kind": f[2], "caption": f[3],
		             "reason": f[4], "cite": f[5]})
	return rows


def exception_key(row):
	return (row["dialog"], row["claim"], row["kind"], row["caption"])


# ---------------------------------------------------------------------------
# the join
# ---------------------------------------------------------------------------

def join_stops(name, port_stops):
	"""The port's Tab order against the template's control order.

	The matcher is positional and greedy in template order, which is what both products
	actually are: the reference's dialog manager walks the template, the port's chain
	walks the view tree its builder filled in that same order. A row matches when the
	captions agree (the reference's '&' mnemonic already consumed) or when neither side
	has a caption and the kinds agree — a captionless EDITTEXT or COMBOBOX has no name
	to compare, only a kind and a place.

	Returns (matched, port_only, order): `order` names a control the port reaches out of
	the template's order, which within one template is a real difference.
	"""
	ctl = rc_controls(name)
	used = set()
	matched, port_only, order = [], [], []
	pos = -1
	for (kind, caption) in port_stops:
		hit = None
		# first try forward from where the walk has got to, then anywhere: the second
		# pass is what lets an out-of-order control be recognised as the same control
		# instead of being reported as two unrelated gaps
		for start in (pos + 1, 0):
			for j in range(start, len(ctl)):
				if j in used:
					continue
				(t, k, c, stop) = ctl[j]
				# A captioned template row must be met by the same text: that is the
				# whole comparison. A captionless one says the reference draws nothing
				# there, so it matches on kind and place instead — the Find dialog's
				# resize toggle is `PUSHBUTTON ""` (FindReplaceDlg.rc:98) and the port
				# puts the "˄" glyph in that exact spot.
				# A captioned template row must be met by the same text: that is the
				# whole comparison. A captionless one says the reference draws nothing
				# there, so it matches on kind and place instead — the Find dialog's
				# resize toggle is `PUSHBUTTON ""` (FindReplaceDlg.rc:98) and the port
				# puts the "˄" glyph in that exact spot. The rule reads the same from
				# either side: whichever of the two has no caption, the other one's text
				# is not a difference.
				if caption:
					if kind_eq(k, kind) and (c == caption or not c):
						hit = j
						break
				elif kind_eq(k, kind):
					hit = j
					break
			if hit is not None:
				break
		if hit is None:
			port_only.append((kind, caption))
			continue
		used.add(hit)
		(t, k, c, stop) = ctl[hit]
		matched.append((t, kind, caption, stop))
		# The order claim is made only for controls both sides name. A captionless
		# EDITTEXT or COMBOBOX is one of several interchangeable rows in the template, so
		# "this one came too early" is not a fact about it — reporting it would put a
		# difference on the exceptions table that no reader could check.
		if hit < pos and caption:
			order.append((t, kind, caption))
		pos = hit if caption else max(pos, hit)
	return matched, port_only, order


def join_reach(name, ctls):
	"""Every control the reference's template declares as a stop, and what the port does
	with it.

	The templates can only say what a dialog DECLARES; they cannot say what it shows
	after its init code has run. The dump's `ctl` rows fill that gap: they list every
	control the port's window owns with the reason it is or is not a Tab stop in this
	state. So the verdicts are:

	  stop        the port reaches it too — parity
	  hidden      the port has it and does not show it here (Win32: a hidden control is
	              not in the tab order either) — a state, not a defect
	  disabled    shown but not enabled; the reference's dialog manager skips it too
	  not-a-stop  shown, enabled, and NOT in the port's chain — a defect
	  missing     the port has no such control at all — a defect
	  kind        the same caption, a different kind of control — a defect, because it is
	              what VoiceOver speaks
	"""
	ctl = rc_controls(name)
	pool = list(ctls)
	out = []
	for (t, kind, caption, stop) in ctl:
		if not stop:
			continue
		hit = None
		# A template caption of "" means there is nothing to compare, not that the port
		# must be silent: the reference's own IDC_FINDPREV is a PUSHBUTTON with no text
		# whose arrow the C++ paints from a bitmap, and the port draws that arrow as the
		# glyph "◀" (a Tier-2 mapping the pixel phases recorded). So a captionless row
		# matches on kind and place, in the order the pool is consumed.
		for i, (pk, pc, why, _cls) in enumerate(pool):
			if caption and pc == caption:
				hit = i
				break
			if not caption and kind_eq(kind, pk):
				hit = i
				break
		if hit is None:
			# A control the port has no row for is a defect — unless it belongs to a
			# page of a multi-page dialog that is not the one on screen. The reference
			# builds those pages on demand (a Win32 property sheet creates a page when it
			# is first shown, and Notepad++'s preference box and user-defined-language
			# editor do exactly that), so at first open the reference has no such control
			# either: the templates declare every page, the window shows one. The count is
			# pinned in golden/join.tsv, so a page the port stops building moves a number
			# the harness compares instead of hiding behind this rule.
			out.append((t, kind, caption,
			            "other-page" if t != rc_templates(name)[0] else "missing"))
			continue
		pk, pc, why, _cls = pool.pop(hit)
		verdict = why
		if why == "stop" and not kind_eq(kind, pk):
			verdict = "kind:%s" % pk
		out.append((t, kind, caption, verdict))
	return out


def join_dialog(name, dialog):
	"""One dialog's two sides, walked together."""
	matched, port_only, order = join_stops(name, dialog["list"])
	reach = join_reach(name, dialog["ctls"])
	return matched, port_only, order, reach


# The verdicts that need no explanation, because they describe a state the user can see
# rather than a control the port cannot reach: a hidden control is not in the reference's
# tab order either, and a disabled one is skipped by its dialog manager.
STATE_VERDICTS = ("hidden", "disabled", "other-page")


def verdict_rows(name, matched, port_only, order, reach):
	"""Every difference this dialog shows, as (claim, kind, caption) keys."""
	diffs = []
	for (k, c) in port_only:
		diffs.append(("extra", k, c))
	# The claim in the other direction, and the one this phase exists to find: the port
	# stops here and the reference's template does not. Notepad++'s templates leave most
	# push buttons and edit fields out of the tab order on purpose — the Windows dialog
	# convention is that Enter activates the default button and Tab walks the controls you
	# type into, not the buttons — while AppKit makes every enabled control a stop. So a
	# row here is a control the reference declares but keeps out of its own tab order: a
	# decision with a template line behind it, not a control the port invented.
	#
	# Only for controls both sides name: a captionless EDITTEXT or COMBOBOX is one of
	# several interchangeable rows in the template, and "the reference kept *this* one
	# out" is not a fact about it.
	for (t, k, c, rc_stop) in matched:
		if not rc_stop and c:
			diffs.append(("not-rc-stop", k, c))
	for (t, k, c) in order:
		diffs.append(("order", k, c))
	for (t, k, c, verdict) in reach:
		if verdict in STATE_VERDICTS:
			continue
		if verdict.startswith("kind:"):
			diffs.append(("kind", k, c))
		elif verdict in ("not-a-stop", "not-installed"):
			diffs.append(("reach", k, c))
		elif verdict == "missing":
			diffs.append(("reach", k, c))
	return diffs


def mode_join(argv):
	d = Dump(DUMP)
	if not d.checked():
		return 1
	exceptions = {exception_key(r): r for r in read_exceptions()}
	dialogs = d.dialogs()
	counts = {"stop": 0, "hidden": 0, "disabled": 0, "other-page": 0, "not-a-stop": 0,
	          "missing": 0, "kind": 0, "extra": 0, "order": 0, "explained": 0,
	          "gap": 0, "not-installed": 0,
	          "not-rc-stop": 0, "reach": 0}
	lines = []
	for name in sorted(dialogs):
		matched, port_only, order, reach = join_dialog(name, dialogs[name])
		# Each number is counted once, from one place: the reach verdicts for what the
		# reference's stop is in the port, and the claim rows for every difference. The
		# first version counted `extra`, `order` and `kind` from both sides of the same
		# fact and reported twice the defects there were.
		for (_t, _k, _c, verdict) in reach:
			if verdict in counts:
				counts[verdict] += 1
		for (claim, k, c) in verdict_rows(name, matched, port_only, order, reach):
			if claim in counts:
				counts[claim] += 1
			key = (name, claim, k, c)
			if key in exceptions:
				counts["explained"] += 1
				lines.append("explained\t%s\t%s\t%s\t%s" % (name, claim, k, c))
			else:
				counts["gap"] += 1
				lines.append("GAP\t%s\t%s\t%s\t%s" % (name, claim, k, c))
	for line in lines:
		print(line)
	print("stops=%d hidden=%d disabled=%d other-page=%d not-a-stop=%d not-installed=%d "
	      "missing=%d reach=%d kind=%d extra=%d not-rc-stop=%d order=%d explained=%d "
	      "gap=%d"
	      % (counts["stop"], counts["hidden"], counts["disabled"], counts["other-page"],
	         counts["not-a-stop"], counts["not-installed"], counts["missing"],
	         counts["reach"], counts["kind"], counts["extra"], counts["not-rc-stop"],
	         counts["order"], counts["explained"], counts["gap"]))
	if BLESS:
		path = os.path.join(GOLDEN, "join.tsv")
		os.makedirs(GOLDEN, exist_ok=True)
		open(path, "w", encoding="utf-8").write(render_join(dialogs))
		print("wrote %s" % path)
	return 1 if counts["gap"] else 0


def render_join(dialogs):
	"""golden/join.tsv — one row per dialog: what the two sides declare and what the
	measurement says about each of them. Pinned so a change in either product's tab order
	is a visible edit to a file rather than a silent shift in a report."""
	out = ["# golden/join.tsv — the port's dialog Tab order against the reference's dialog\n",
	       "# templates, as one launch of the port reported it. Regenerate with\n",
	       "#   NPP_QA_P79_BLESS=1 python3 qa/phase79/checklist.py join\n",
	       "# The file is reviewed, not trusted: every difference it counts is either a\n",
	       "# state the user can see (hidden, disabled) or a row of golden/exceptions.tsv.\n",
	       "dialog\tport_stops\tport_ctls\trc_stops\tstop\thidden\tdisabled\t"
	       "other-page\tnot-a-stop\tnot-installed\tmissing\tkind\textra\torder\t"
	       "not_rc_stop\n"]
	for name in sorted(dialogs):
		matched, port_only, order, reach = join_dialog(name, dialogs[name])
		n_rc = len([1 for (_t, _k, c, rs) in matched if not rs and c])
		v = {"stop": 0, "hidden": 0, "disabled": 0, "other-page": 0, "not-a-stop": 0,
		     "not-installed": 0, "missing": 0, "kind": 0}
		for (_t, _k, _c, verdict) in reach:
			if verdict in v:
				v[verdict] += 1
			elif verdict.startswith("kind:"):
				v["kind"] += 1
		out.append("%s\t%d\t%d\t%d\t%d\t%d\t%d\t%d\t%d\t%d\t%d\t%d\t%d\t%d\t%d\n"
		           % (name, len(dialogs[name]["list"]), len(dialogs[name]["ctls"]),
		              len([c for c in rc_controls(name) if c[3]]),
		              v["stop"], v["hidden"], v["disabled"], v["other-page"],
		              v["not-a-stop"], v["not-installed"], v["missing"], v["kind"],
		              len(port_only), len(order), n_rc))
	return "".join(out)


def mode_stale(argv):
	"""Every exceptions row must still describe a difference that exists."""
	d = Dump(DUMP)
	if not d.checked():
		return 1
	dialogs = d.dialogs()
	present = set()
	for name in sorted(dialogs):
		matched, port_only, order, reach = join_dialog(name, dialogs[name])
		present.update((name,) + k
		               for k in verdict_rows(name, matched, port_only, order, reach))
	rows = read_exceptions()
	stale = 0
	for r in rows:
		if exception_key(r) not in present:
			print("  FAIL: %s %s %r no longer differs — the reason is stale (%s)"
			      % (r["dialog"], r["claim"], r["caption"], r["cite"]))
			stale += 1
	print("%d exceptions on file, %d stale" % (len(rows), stale))
	return 1 if stale else 0


def mode_golden(argv):
	d = Dump(DUMP)
	if not d.checked():
		return 1
	dialogs = d.dialogs()
	text = render_join(dialogs)
	path = os.path.join(GOLDEN, "join.tsv")
	if BLESS:
		os.makedirs(GOLDEN, exist_ok=True)
		open(path, "w", encoding="utf-8").write(text)
		print("wrote %s (%d dialogs)" % (path, len(dialogs)))
		return 0
	if not os.path.exists(path):
		print("  FAIL: golden/join.tsv is missing — bless a run first")
		return 1
	old = open(path, encoding="utf-8").read()
	if old == text:
		print("golden/join.tsv: identical to what this launch reports (%d dialogs)"
		      % len(dialogs))
		return 0
	import difflib
	print("  FAIL: golden/join.tsv differs from what this launch reports")
	for line in list(difflib.unified_diff(old.split("\n"), text.split("\n"),
	                                      "golden", "measured", lineterm=""))[:16]:
		print("    " + line)
	return 1


# ---------------------------------------------------------------------------
# the reference's templates, and the port's dump, on their own
# ---------------------------------------------------------------------------

def mode_rc(argv):
	rows = rc_rows()
	dialogs = dict.fromkeys(r[0] for r in rows)
	stops = sum(r[4] for r in rows)
	print("%d dialogs, %d controls, %d tab stops in the reference's templates"
	      % (len(dialogs), len(rows), stops))
	bad = 0
	for (what, got, want) in (("dialogs", len(dialogs), REF_DIALOGS),
	                          ("controls", len(rows), REF_CONTROLS),
	                          ("tab stops", stops, REF_STOPS)):
		if got != want:
			print("  FAIL: %d %s, expected %d — the reference's templates changed"
			      % (got, what, want))
			bad += 1
	return 1 if bad else 0


def mode_dump(argv):
	d = Dump(DUMP)
	ok = d.checked()
	print("dump: %s" % DUMP)
	print("  menubar %s items, %s drawn, right shortcuts %s"
	      % (d.headers.get("menubar-items"), d.headers.get("menubar-drawn"),
	         d.headers.get("menubar-right-shortcuts")))
	print("  toolbar %s items · tabbar %s · statusbar %s"
	      % (d.headers.get("toolbar-items"), d.headers.get("tabbar-items"),
	         d.headers.get("statusbar-items")))
	print("  main window: %s" % " ".join(r[1] for r in d.of("mainloop")))
	dialogs = d.dialogs()
	for n in sorted(dialogs):
		v = dialogs[n]
		if v["cycle"] != "cycle":
			print("  FAIL: %s key loop is %s" % (n, v["cycle"]))
			ok = False
		if v["initial"] != "initial":
			print("  FAIL: %s has no initial first responder" % n)
			ok = False
		if v["built"] in ("none", "absent"):
			print("  FAIL: %s could not be built by the dump (%s)" % (n, v["built"]))
			ok = False
	# The state column that names a defect rather than a decision: the chain was
	# installed over every stop the window has, so a control that takes first responder
	# and is still not in the chain means the chain leaked — usually through a view
	# AppKit keeps for itself, which the dump's `miss` rows name.
	#
	# `not-a-stop` is deliberately NOT a failure here. It says the view declines first
	# responder, and whether it should is a question the port cannot answer from inside:
	# it depends on the reference's template line for that control (a WS_TABSTOP or not,
	# or the dialog's fallback). The join answers it, with the citation. Reproducing the
	# reference's Tab order means declining some controls AppKit would have made stops —
	# the reference's clickable statics are the case this came up on.
	unreached = [(n, k, c, why) for n in sorted(dialogs)
	             for (k, c, why, _cls) in dialogs[n]["ctls"]
	             if why == "not-installed"]
	for (n, k, c, why) in unreached:
		print("  FAIL: %s shows %s %r (%s) but Tab does not reach it"
		      % (n, k, c or "(captionless)", why))
	declined = sum(1 for v in dialogs.values() for (_k, _c, why, _cls) in v["ctls"]
	               if why == "not-a-stop")
	ok = ok and not unreached
	n_ctl = sum(len(v["ctls"]) for v in dialogs.values())
	n_stop = sum(len(v["list"]) for v in dialogs.values())
	print("  %d dialogs, %d controls, %d Tab stops; %d shown control(s) Tab cannot "
	      "reach, %d declined"
	      % (len(dialogs), n_ctl, n_stop, len(unreached), declined))
	# The drawn text and the vended text are the port's promise; a row where they
	# differ, or where the bar has not drawn at all, is the drift this dump exists for.
	drift = 0
	for (kind, a, b) in (("menubar", 2, 3), ("tabbar", 2, 3), ("statusbar", 2, 3)):
		for r in d.of(kind):
			if len(r) <= max(a, b) or r[a] != r[b] or r[a] == "<not-drawn>":
				print("  FAIL: %s item %s draws %r and vends %r"
				      % (kind, r[1], r[a] if len(r) > a else "?",
				         r[b] if len(r) > b else "?"))
				drift += 1
	print("  drawn vs vended: %d row(s) differ" % drift)
	return 1 if (not ok or drift) else 0


# ---------------------------------------------------------------------------
# the outside tree (tools/nppax) against the port's dump
# ---------------------------------------------------------------------------
#
# The dump can only say what the port asked AppKit to report. This is the other side:
# what an AX client — VoiceOver, Switch Control, Cursor Reader — actually reads back.
# The two agreeing is the phase's whole claim; the two disagreeing is the defect class
# this harness found on its first run, where every drawn chrome item answered
# AXEnabled=false in the tree while the port's own dump said "enabled".

# nppax's columns, in its own order: depth, role, subrole, title, description, value,
# roleDescription, help, enabled, "x y w h", and with --actions the verbs.
AX_ROLE, AX_SUB, AX_TITLE, AX_DESC, AX_VALUE, AX_ROLEDESC, AX_HELP, AX_ENABLED, \
	AX_RECT, AX_ACTIONS = range(1, 11)


def read_tree(path):
	"""The nppax TSV as rows of dicts, with each row's children grouped by depth."""
	if not os.path.exists(path):
		raise SystemExit("no tree at %s — run ./run.sh chrome first" % path)
	rows = []
	for line in open(path, encoding="utf-8"):
		line = line.rstrip("\n")
		if not line or line.startswith("#"):
			continue
		f = line.split("\t")
		if len(f) < 10:
			continue
		d = {"depth": int(f[0]), "role": f[AX_ROLE], "subrole": f[AX_SUB],
		     "title": f[AX_TITLE], "desc": f[AX_DESC], "value": f[AX_VALUE],
		     "roledesc": f[AX_ROLEDESC], "help": f[AX_HELP], "enabled": f[AX_ENABLED],
		     "rect": f[AX_RECT], "actions": f[AX_ACTIONS] if len(f) > AX_ACTIONS else "-"}
		rows.append(d)
	return rows


def children_of(rows, i):
	"""The rows that sit under rows[i], in tree order."""
	out = []
	depth = rows[i]["depth"]
	for j in range(i + 1, len(rows)):
		if rows[j]["depth"] <= depth:
			break
		if rows[j]["depth"] == depth + 1:
			out.append(rows[j])
	return out


def find_role(rows, role, roledesc=None):
	"""The first row with this role (and, if given, this role description)."""
	for i, r in enumerate(rows):
		if r["role"] == role and (roledesc is None or r["roledesc"] == roledesc):
			return i
	return -1


def compare_surface(label, want, got, name_of, tree, dump):
	"""One surface: the dump's items against the tree's, in order.

	`want` is the dump's rows, `got` the tree's children. `name_of(row)` picks the column
	where the item's name lives — AXTitle for a button, a tab and a menu bar item, AXValue
	for a static text, because that is where AppKit puts it for each of them.
	"""
	bad = 0
	if len(want) != len(got):
		print("  FAIL: %s vends %d items, the tree has %d" % (label, len(want), len(got)))
		return 1
	for (w, g) in zip(want, got):
		wname = w[3] if len(w) > 3 else ""
		gname = name_of(g)
		if wname != gname:
			print("  FAIL: %s %s: the dump vends %r, the outside client reads %r"
			      % (label, w[1], wname, gname))
			bad += 1
		# The enabled state, which is the fact this comparison exists for: the port's
		# own -isEnabled answer never reaches an AX client (see enabledprobe.m), so a
		# surface that regressed to it reads "false" here while the dump still says
		# "enabled".
		wd = w[5] if len(w) > 5 else ""
		if wd and (g["enabled"] == "false") != (wd == "disabled"):
			print("  FAIL: %s %s: the dump says %s, the outside client reads "
			      "AXEnabled=%s" % (label, w[1], wd, g["enabled"]))
			bad += 1
		if g["enabled"] == "false" and label != "toolbar":
			# A toolbar button really can be disabled — the reference greys one out for
			# a command that has nothing to do (Undo with nothing to undo, Playback with
			# no macro) — but a dimmed menu bar item, tab or status field is a screen
			# reader being told to ignore chrome that works.
			print("  FAIL: %s %s answers AXEnabled=false — VoiceOver will not offer it"
			      % (label, g["title"] or g["value"] or w[1]))
			bad += 1
		if g["actions"] in ("-", "") and label != "statusbar":
			# A static text has nothing to do; everything else here is pressable, and a
			# name with no verb is a thing a user can hear but not use.
			print("  FAIL: %s %s offers no action at all" % (label, g["title"] or w[1]))
			bad += 1
	return bad


def mode_chrome(argv):
	d = Dump(DUMP)
	if not d.checked():
		return 1
	rows = read_tree(AXTREE)
	bad = 0
	print("tree: %s (%d elements)" % (AXTREE, len(rows)))

	# The menu bar the port draws (the reference's is the OS's own, from SetMenu).
	i = find_role(rows, "AXMenuBar")
	if i < 0:
		print("  FAIL: the tree has no AXMenuBar — the drawn chrome is invisible to "
		      "a screen reader")
		return 1
	bad += compare_surface("menubar", d.of("menubar"), children_of(rows, i),
	                       lambda r: r["title"], rows, d)
	for r in children_of(rows, i):
		if "AXPress" not in r["actions"]:
			print("  FAIL: the menu bar item %r offers %s, not AXPress"
			      % (r["title"], r["actions"]))
			bad += 1

	i = find_role(rows, "AXToolbar")
	if i < 0:
		print("  FAIL: the tree has no AXToolbar")
		bad += 1
	else:
		bad += compare_surface("toolbar", d.of("toolbar"), children_of(rows, i),
		                       lambda r: r["title"], rows, d)

	i = find_role(rows, "AXTabGroup")
	if i < 0:
		print("  FAIL: the tree has no AXTabGroup for the document tab bar")
		bad += 1
	else:
		bad += compare_surface("tabbar", d.of("tabbar"), children_of(rows, i),
		                       lambda r: r["title"], rows, d)

	# The status bar is an AXGroup whose role description says what it is, because the
	# port's bar is a drawn view rather than STATUSCLASSNAME.
	i = find_role(rows, "AXGroup", "status bar")
	if i < 0:
		print("  FAIL: the tree has no status bar group")
		bad += 1
	else:
		bad += compare_surface("statusbar", d.of("statusbar"), children_of(rows, i),
		                       lambda r: r["value"], rows, d)

	print("  chrome: %d problem(s)" % bad)
	return 1 if bad else 0


def render_tree():
	"""golden/tree.tsv — the chrome as the outside client reads it, one row per element:
	role, subrole, name, the column the name came from, the verbs, the enabled state.
	This is what a screen reader says, which makes it the phase's most honest artifact."""
	rows = read_tree(AXTREE)
	out = ["# golden/tree.tsv — the port's drawn chrome as an AXUIElement client reads it\n",
	       "# (tools/nppax, from outside the process). Regenerate with\n",
	       "#   NPP_QA_P79_BLESS=1 python3 qa/phase79/checklist.py tree\n",
	       "# surface\tdepth\trole\tsubrole\tname\tname-attribute\tverbs\tenabled\n"]
	surfaces = [("menubar", "AXMenuBar", None), ("toolbar", "AXToolbar", None),
	            ("tabbar", "AXTabGroup", None), ("statusbar", "AXGroup", "status bar")]
	for (label, role, roledesc) in surfaces:
		i = find_role(rows, role, roledesc)
		if i < 0:
			out.append("%s\t-1\tMISSING\t\t\t\t\t\n" % label)
			continue
		for c in children_of(rows, i):
			name, attr = (c["value"], "AXValue") if label == "statusbar" \
			             else (c["title"], "AXTitle")
			out.append("%s\t%d\t%s\t%s\t%s\t%s\t%s\t%s\n"
			           % (label, c["depth"], c["role"], c["subrole"], name, attr,
			              c["actions"], c["enabled"]))
	return "".join(out)


def mode_tree(argv):
	if BLESS:
		os.makedirs(GOLDEN, exist_ok=True)
		path = os.path.join(GOLDEN, "tree.tsv")
		open(path, "w", encoding="utf-8").write(render_tree())
		print("wrote %s" % path)
		return 0
	path = os.path.join(GOLDEN, "tree.tsv")
	if not os.path.exists(path):
		print("  FAIL: golden/tree.tsv is missing — bless a run first")
		return 1
	old = open(path, encoding="utf-8").read()
	newtext = render_tree()
	if old == newtext:
		n = len([l for l in newtext.split("\n") if l and not l.startswith("#")])
		print("golden/tree.tsv: identical to what the outside client reads (%d items)" % n)
		return 0
	import difflib
	print("  FAIL: golden/tree.tsv differs from what the outside client reads")
	for line in list(difflib.unified_diff(old.split("\n"), newtext.split("\n"),
	                                      "golden", "measured", lineterm=""))[:20]:
		print("    " + line)
	return 1


def main(argv):
	if not argv:
		print(__doc__)
		return 0
	mode, rest = argv[0], argv[1:]
	fn = {"rc": mode_rc, "dump": mode_dump, "join": mode_join, "stale": mode_stale,
	      "golden": mode_golden, "chrome": mode_chrome, "tree": mode_tree}.get(mode)
	if fn is None:
		print("no such mode: %s" % mode)
		return 2
	return fn(rest)


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
