#!/usr/bin/env python3
"""The reference's dialog tab order, read out of the Windows resource files.

Phase 79's keyboard half asks one question per dialog: which controls does the
reference's dialog manager stop on when the user presses Tab?  The answer is not a
convention and not a guess — it is written into the dialog templates themselves.
`::IsDialogMessageW` (run for every modeless dialog by Notepad_plus_Window.cpp:469)
walks the WS_TABSTOP controls in template order, so the `WS_TABSTOP` flags in the
`DIALOGEX` blocks of PowerEditor/src/**/*.rc ARE the reference's tab order.

Two rules, both Microsoft's, both applied here:

  * a control is a tab stop when its style list contains WS_TABSTOP; and
  * if NO control in a dialog carries WS_TABSTOP, the dialog manager treats every
    control as a stop.  The reference has dialogs of that shape, so the rule is not
    academic — without it they would read as having no tab order at all.

Two more flags of the template decide whether a control is a stop at all, and both are
read here rather than assumed:

  * `WS_VISIBLE` — a control the template does not show is not in the tab order to
    begin with. Several of the reference's controls are declared `NOT WS_VISIBLE`
    (the resource compiler's syntax for clearing a flag its control class sets by
    default) and shown later by code: the Style Configurator's "Transparency"
    checkbox (WordStyleDlg.rc:81) is one, and the port's equivalent is hidden until
    the same state arrives, so neither product tabs to it at first.
  * `WS_DISABLED` — the dialog manager's own test (IsDialogMessage's
    IsWindowEnabled check) skips a disabled control, so a disabled control is listed
    but never counted as a stop.

Static text, group boxes, icons and the rest of the `SS_*`/`BS_GROUPBOX` family are not
stops by their own right — but a static that carries `WS_TABSTOP` is, because the dialog
manager looks at the style and not at the class. The reference does exactly that with its
clickable labels (WordStyleDlg.rc:75-76), and the port stands one borderless button in for
each, which the join reads as a kind difference rather than two phantom controls.

The caption is compared with the '&' mnemonic removed, because that is what the user
sees and what the port's control titles hold: the template says "&Find what:" and the
port's label says "Find what:".

Output: one row per control, in template order —

    dialog  index  kind  caption  stop  visible  enabled  id

`stop` answers "does the reference's Tab stop here when the dialog has just opened":
the control is shown, enabled, and either carries WS_TABSTOP or the template has no
WS_TABSTOP at all.

Usage:  rcstops.py [dialog ...]        all dialogs, or only these
        rcstops.py --counts            one line per dialog: controls, stops
"""

import os
import re
import sys

REF = os.environ.get("NPP_REF", "/Users/bwandrych/Desktop/notepad-plus-plus")
SRC = os.path.join(REF, "PowerEditor", "src")

# The keywords a dialog template may hold, and what they mean for the tab order.
# "static" never stops on either platform; the rest are ordinary controls whose kind
# is the Win32 class the port stands in for it with (see NppTabStopKind in
# Sources/App/NppChromeAccessibility.h, which is the same table from the other side).
SIMPLE_KINDS = {
	"PUSHBUTTON": "push", "DEFPUSHBUTTON": "push",
	"CHECKBOX": "check", "RADIOBUTTON": "radio",
	"EDITTEXT": "edit", "COMBOBOX": "combo", "LISTBOX": "list",
	"SCROLLBAR": "scrollbar",
	"GROUPBOX": "static", "LTEXT": "static", "RTEXT": "static",
	"CTEXT": "static", "ICON": "static", "TEXTVIEW": "static",
}
# CONTROL "text", id, "class", style, x, y, w, h  — Microsoft's classes first.
CONTROL_CLASS_KINDS = {
	"button": "push",			# refined by the style bits below
	"edit": "edit",
	"combobox": "combo",
	"listbox": "list",
	"systreeview32": "tree",
	"syslistview32": "list",
	"msctls_trackbar32": "slider",
	"msctls_updown32": "spinner",
	"msctls_progress32": "static",
	"static": "static",
	"syslink": "link",
	"richedit50w": "text",
	"datetimesock": "datetime",
}
# A CONTROL "Button" is a check, a radio or a push, and the style bits say which —
# the same distinction the port makes from the control's accessibility role.
BUTTON_STYLE_KINDS = [
	(re.compile(r"\bBS_AUTORADIOBUTTON\b"), "radio"),
	(re.compile(r"\bBS_RADIOBUTTON\b"), "radio"),
	(re.compile(r"\bBS_AUTOCHECKBOX\b"), "check"),
	(re.compile(r"\bBS_CHECKBOX\b"), "check"),
	(re.compile(r"\bBS_3STATE\b"), "check"),
	(re.compile(r"\bBS_3STATEAUTO\b"), "check"),
]

DIALOG_RE = re.compile(r"^([A-Z][A-Z0-9_]*)\s+DIALOG(EX)?\s+\d+\s*,\s*\d+\s*,\s*\d+\s*,\s*\d+")
COMMENT_RE = re.compile(r"//[^\n]*|/\*.*?\*/", re.S)
STRING_RE = re.compile(r'"((?:[^"\\]|\\.)*)"')


def strip_comments(text):
	# Line comments and block comments, but not inside a string literal: the
	# reference's captions hold arbitrary text ("C:\path\to\file", "/* not a comment").
	out = []
	i = 0
	while i < len(text):
		ch = text[i]
		if ch == '"':
			m = STRING_RE.match(text, i)
			if m:
				out.append(m.group(0))
				i = m.end()
				continue
			out.append(ch)
			i += 1
			continue
		if ch == "/" and text[i + 1:i + 2] == "/":
			j = text.find("\n", i)
			i = len(text) if j < 0 else j
			continue
		if ch == "/" and text[i + 1:i + 2] == "*":
			j = text.find("*/", i + 2)
			i = len(text) if j < 0 else j + 2
			out.append(" ")
			continue
		out.append(ch)
		i += 1
	return "".join(out)


def split_fields(rest):
	"""Split one control line on commas that are not inside a string literal."""
	fields, cur, instr = [], "", False
	i = 0
	while i < len(rest):
		ch = rest[i]
		if instr:
			if ch == "\\" and i + 1 < len(rest):
				cur += rest[i:i + 2]
				i += 2
				continue
			cur += ch
			if ch == '"':
				instr = False
			i += 1
			continue
		if ch == '"':
			instr = True
			cur += ch
			i += 1
			continue
		if ch == ",":
			fields.append(cur.strip())
			cur = ""
			i += 1
			continue
		cur += ch
		i += 1
	fields.append(cur.strip())
	return [f for f in fields if f != ""]


def unquote(field):
	m = STRING_RE.match(field.strip())
	if m:
		return m.group(1).replace('\\"', '"').replace("\\\\", "\\")
	return field


def de_mnemonic(caption):
	"""The text as drawn: Win32's '&' introduces a mnemonic, '&&' is a literal '&'."""
	out, i = [], 0
	while i < len(caption):
		if caption[i] == "&" and i + 1 < len(caption):
			if caption[i + 1] == "&":
				out.append("&")
				i += 2
				continue
			i += 1
			continue
		out.append(caption[i])
		i += 1
	return "".join(out)


def is_disabled(style):
	"""WS_DISABLED, unless a NOT clears it (the compiler's syntax for both)."""
	return bool(re.search(r"\bWS_DISABLED\b", style)) and not re.search(
		r"\bNOT\s+WS_DISABLED\b", style)


def is_tabstop(style):
	"""Whether the line makes the control a tab stop, as a tri-state.

	True — the line carries WS_TABSTOP. False — the line says nothing, which is what most
	control lines do, and which Microsoft's second rule then resolves at dialog level.
	None — the line says `NOT WS_TABSTOP`, the compiler's syntax for clearing the style,
	and the author's own decision to keep the control out of the Tab order: the updater's
	and the Preference box's "?" note buttons (Notepad_plus.rc:1509, preference.rc:170)
	and the shortcut mapper's read-only info pane (ShortcutMapper.rc:33,
	`ES_READONLY | NOT WS_TABSTOP`) are all of this shape. A dialog whose other controls
	carry no WS_TABSTOP must not re-admit one through the fallback: the fallback describes
	a template that never mentions the style, not one that explicitly turns it off.
	"""
	if re.search(r"\bNOT\s+WS_TABSTOP\b", style):
		return None
	return bool(re.search(r"\bWS_TABSTOP\b", style))


def is_visible(style):
	"""Whether the template shows the control when the dialog is created.

	Most lines carry no WS_VISIBLE at all and mean "shown": the resource compiler's
	control classes set it. A NOT WS_VISIBLE clears it, and that is the syntax the
	reference's templates use for the controls its C++ shows later.
	"""
	return not re.search(r"\bNOT\s+WS_VISIBLE\b", style)


def logical_lines(lines):
	"""Join the template lines the reference wrapped.

	A .rc control line continues on the next physical line when it ends with a comma or a
	pipe — the first is a wrapped argument list, the second a wrapped style list — and
	Notepad++'s templates do wrap both ways:

	  UserDefineDialog.rc:29-30   "Fold compact" — caption on one line, class and style on
	                              the next;
	  ColourPopup.rc:25-27        the colour LISTBOX's WS_TABSTOP sits on the third line of
	                              a style list wrapped twice.

	Reading only the first physical line drops the control's style, and with it its
	WS_TABSTOP: the colour popup then looks like a template that never mentions the style,
	which turns on the fallback and puts its push button in the Tab order too. Five lines
	in the whole reference are wrapped, and both spellings are covered here.
	"""
	# (joined text, the physical line its first piece came from), 1-based: an exceptions
	# row that cites "the template line" has to be able to name it.
	out = []
	buf = ""
	start = 0
	for no, ln in enumerate(lines, 1):
		s = (buf + " " + ln.strip()).strip() if buf else ln.strip()
		if not buf:
			start = no
		if s.endswith(",") or s.endswith("|"):
			buf = s
			continue
		buf = ""
		out.append((s, start))
	if buf:
		out.append((buf, start))
	return out


def parse_rc(path):
	"""[(dialog, index, kind, caption, stop, visible, enabled, id, path, line)].

	The last two are the file and the physical line the control's template line starts at,
	carried so that a difference can be cited to the line that causes it.
	"""
	raw = open(path, encoding="utf-8", errors="replace").read()
	text = strip_comments(raw)
	rows = []
	lines = logical_lines(text.replace("\r\n", "\n").replace("\r", "\n").split("\n"))
	i = 0
	while i < len(lines):
		m = DIALOG_RE.match(lines[i][0].strip())
		if not m:
			i += 1
			continue
		dialog = m.group(1)
		# the template body: BEGIN ... END at one nesting level (a dialog holds no
		# nested BEGIN/END, but a MENU in the same file does, and dialogs are nested
		# nowhere — depth is tracked anyway so a stray END cannot end the block early)
		j = i + 1
		while j < len(lines) and lines[j][0].strip() != "BEGIN":
			j += 1
		if j >= len(lines):
			break
		k = j + 1
		depth = 1
		controls = []
		while k < len(lines):
			(s, line) = lines[k]
			s = s.strip()
			if s.startswith("BEGIN"):
				depth += 1
			elif s.startswith("END"):
				depth -= 1
				if depth == 0:
					break
			else:
				c = parse_control(s)
				if c:
					controls.append(c + (line,))
			k += 1
		# The second of Microsoft's two rules: no WS_TABSTOP anywhere means every
		# control is a stop.  Applied to the whole template, as the dialog manager
		# sees the whole template.
		any_tabstop = any(c[2] is True for c in controls)
		for n, (kind, caption, tabstop, dis, vis, cid, line) in enumerate(controls):
			# The dialog manager's own test, in its own order: the control has to be
			# there, be enabled, and be a stop.
			#
			# A static is a stop when its own line says WS_TABSTOP. That is not the
			# textbook case, but the reference uses it: the Style Configurator's two
			# clickable labels are LTEXT with WS_TABSTOP (WordStyleDlg.rc:75-76), so the
			# reference's Tab does land on them and a rule that said "statics never stop"
			# would report the port's buttons there as controls the template never named.
			# The fallback ("no WS_TABSTOP anywhere means every control is a stop") is NOT
			# applied to statics: a dialog whose author forgot the flags entirely should
			# not gain label stops in the comparison, and none of the dialogs this phase
			# compares is of that shape.
			stop = bool(vis) and dis is False and tabstop is not None and (
				(kind != "static" and (tabstop is True or not any_tabstop))
				or (kind == "static" and tabstop is True))
			rows.append((dialog, n, kind, caption, int(stop), int(vis),
			             int(not dis), cid, path, line))
		i = k + 1
	return rows


def parse_control(s):
	"""One template line, or None when it is not a control."""
	head = s.split(None, 1)[0] if s else ""
	if head in ("STYLE", "EXSTYLE", "CAPTION", "FONT", "MENU", "CLASS", "LANGUAGE",
	            "ICON", "VERSION", "CHARACTERS", "DATETIME"):
		if head != "ICON":
			return None
	if head == "CONTROL":
		fields = split_fields(s[len("CONTROL"):])
		if len(fields) < 4:
			return None
		caption = unquote(fields[0])
		cid = unquote(fields[1])
		# L"SysListView32" and "SysListView32" are the same class to the resource
		# compiler — the L is a wide-literal marker, not part of the name.
		cls = unquote(fields[2]).lstrip("Ll").strip('"').lower()
		style = fields[3]
		if cls == "button":
			kind = "push"
			for pat, name in BUTTON_STYLE_KINDS:
				if pat.search(style):
					kind = name
					break
		else:
			kind = CONTROL_CLASS_KINDS.get(cls, "control:" + cls)
		if kind == "edit" and re.search(r"\bES_MULTILINE\b", style):
			kind = "text"
		return (kind, de_mnemonic(caption), is_tabstop(style),
		        is_disabled(style), is_visible(style), cid)
	if head in SIMPLE_KINDS:
		fields = split_fields(s[len(head):])
		if not fields:
			return None
		kind = SIMPLE_KINDS[head]
		# The keywords with a caption hold a string first; EDITTEXT/COMBOBOX/LISTBOX
		# start with the id.  Telling them apart by quoting is exactly what the
		# resource compiler does.
		if STRING_RE.match(fields[0]):
			caption = unquote(fields[0])
			rest = fields[1:]
		else:
			caption = ""
			rest = fields
		cid = unquote(rest[0]) if rest else ""
		# The layout is id, x, y, w, h and then the style list: the styles are
		# pipe-separated and hold no commas, so everything after the fifth field is
		# the style, and an EDITTEXT with none simply ends at the height.
		style = ",".join(rest[5:]) if len(rest) > 5 else ""
		if kind == "edit" and re.search(r"\bES_MULTILINE\b", style):
			kind = "text"
		if kind == "combo" and not re.search(r"\bCBS_DROPDOWNLIST\b", style):
			kind = "comboedit"		# CBS_DROPDOWN: editable, the port's NSComboBox
		return (kind, de_mnemonic(caption), is_tabstop(style),
		        is_disabled(style), is_visible(style), cid)
	return None


def all_rows():
	rows = []
	for root, _dirs, files in os.walk(SRC):
		for fn in sorted(files):
			if fn.endswith(".rc"):
				rows += parse_rc(os.path.join(root, fn))
	return rows


def main(argv):
	counts = "--counts" in argv
	wanted = [a for a in argv if not a.startswith("--")]
	rows = all_rows()
	if wanted:
		rows = [r for r in rows if r[0] in wanted]
	if counts:
		for d in dict.fromkeys(r[0] for r in rows):
			ctl = [r for r in rows if r[0] == d]
			print("%-32s %3d controls %3d shown %3d stops"
			      % (d, len(ctl), sum(r[5] for r in ctl), sum(r[4] for r in ctl)))
		print("%d dialogs, %d controls, %d tab stops"
		      % (len(set(r[0] for r in rows)), len(rows), sum(r[4] for r in rows)))
		return 0
	print("dialog\tindex\tkind\tcaption\tstop\tvisible\tenabled\tid")
	for r in rows:
		print("\t".join(str(x) for x in r))
	return 0


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
