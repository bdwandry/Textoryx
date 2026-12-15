#!/usr/bin/env python3
"""Phase 78 — the feature surface, and what the port does about each item.

Seventy-seven phases proved the port does what the port does, one feature at a
time. This phase asks the inverse question: walk the Windows version's whole
feature surface and say, for every item on it, which box it falls in —

    parity    the port has it, in the same place, with the same label, and a
              check exists that would fail if it drifted;
    delta     the port has an equivalent that differs, and the reason is on
              record (the Tier-2/3/4 notes);
    refused   the port does not do it, as a decision (a Win32-only mechanism
              with no macOS counterpart, or a platform rule);
    gap       nobody decided anything.  **The harness fails on any gap.**

The spine is not a list a person types. It is `IDR_M30_MENU`, the menu resource
the Windows application actually loads (`Notepad_plus_Window.cpp:77`:
`nppClass.lpszMenuName = MAKEINTRESOURCE(IDR_M30_MENU)`) — every POPUP and every
MENUITEM in it, at 443..1372 of `PowerEditor/src/Notepad_plus.rc`. That is the
feature surface as the original ships it, and it is machine-readable, so a
feature the reference has and nobody thought about cannot be missing from the
checklist: the checklist is generated from the resource.

Each item's command name is then resolved to its **number** through
`menuCmdID.h` (`IDM_LANG_ADA` = `IDM_LANG + 42` = 45000 + 42). Numbers, not
names, are what the join is made on, and for two reasons:

  * the port builds several menus programmatically (`IDM_VIEW_FOLD_1 + i`,
    `IDM_LANG + i`), so a name-based diff reports hundreds of false gaps; and
  * the number is the real contract — `shortcuts.xml`, `contextMenu.xml`, the
    toolbar and the plugin API (`NPPM_GETMENUINFO`, `FuncItem`) all carry it,
    so two products that agree on the numbers agree on the feature.

`idmap` mode proves the two products' id spaces are the same numbers
(`NppCore/include/menuCmdID.h` vs the reference's `menuCmdID.h` + the `IDCMD`
block of its `resource.h`), which is what licenses using the reference's menu
resource as the port's checklist at all.

The port's side of the join is not source-grepping either: `-[AppDelegate
_qa78DumpMenuTree:]` walks the built menus through `nppMainMenuTree()` — the
Phase-72 `NppMenuNode` view, which is the reference's own four positional
questions (`GetMenuItemCount`/`GetMenuString`/`GetSubMenu`/`GetMenuItemID`) —
and writes the tree it really built. So both sides are "what the application
shows", read the same way.

Modes
    idmap        the two id spaces are the same numbers
    ref          the reference's menu tree, parsed and resolved (also writes the
                 derived table `golden/reference.tsv`)
    port         read a dump written by the app and report its shape
    join         reference vs dump: per-item status, and the gap list
    checklist    the full classified table (golden/checklist.tsv), derived
    report       regenerate docs/FEATURE_CHECKLIST.md and require it identical

Environment: NPP_QA_P78_REF (the reference checkout), NPP_QA_P78_PORT (this
checkout), NPP_QA_P78_DUMP (a dump file), NPP_QA_P78_GOLDEN (a golden dir).
"""

import os
import re
import sys
import hashlib
from collections import OrderedDict

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = os.environ.get("NPP_QA_P78_PORT", os.path.dirname(os.path.dirname(HERE)))
REF = os.environ.get("NPP_QA_P78_REF", os.path.join(os.path.dirname(PORT), "notepad-plus-plus"))
GOLDEN = os.environ.get("NPP_QA_P78_GOLDEN", os.path.join(HERE, "golden"))

REF_RC = os.path.join(REF, "PowerEditor", "src", "Notepad_plus.rc")
REF_IDS = os.path.join(REF, "PowerEditor", "src", "menuCmdID.h")
REF_RES = os.path.join(REF, "PowerEditor", "src", "resource.h")
PORT_IDS = os.path.join(PORT, "NppCore", "include", "menuCmdID.h")

# The product-name rule, in the one place a harness needs it. The reference's label
# with `Notepad++` replaced by this product's name is what the port's label must be
# for a decided row to count as the same row — see is_decided_rename(). Both values
# are read from the source of truth (NppCore/include/NppProductName.h) rather than
# typed again here, so the harness cannot drift from the product.
PRODUCT_NAME = "Notepad++"


def _port_product():
    path = os.path.join(PORT, "NppCore", "include", "NppProductName.h")
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = re.match(r'\s*inline constexpr const wchar_t\* NppProductName\s*=\s*L"([^"]+)"', line)
            if m:
                return m.group(1)
    raise SystemExit("NppProductName is not readable in %s" % path)


PORT_PRODUCT = _port_product()

MENU_RESOURCE = "IDR_M30_MENU"


def read(path):
    with open(path, encoding="utf-8", errors="replace") as fh:
        return fh.read().replace("\r\n", "\n").replace("\r", "\n")


# --------------------------------------------------------------------------
# the id space
# --------------------------------------------------------------------------

_DEFINE = re.compile(r"^[ \t]*#[ \t]*define[ \t]+([A-Za-z_][A-Za-z_0-9]*)[ \t]+([^\r\n/]+?)\s*(?://.*)?$")


def parse_defines_text(text):
    """Every `#define NAME expr` in header text, in file order.

    Only integer expressions are kept; anything a C compiler could expand to
    something else (a string, a cast) is skipped rather than guessed at, and
    `idmap` fails if a name the menu needs is one of those.
    """
    out = OrderedDict()
    for line in text.split("\n"):
        if "#" not in line or "define" not in line:
            continue
        m = _DEFINE.match(line)
        if not m:
            continue
        name, expr = m.group(1), m.group(2).strip()
        if not re.fullmatch(r"[A-Za-z_0-9+\-*/() \t]+", expr):
            continue
        out.setdefault(name, expr)
    return out


def parse_defines(path):
    return parse_defines_text(read(path))


def resolve(defines):
    """name -> int, evaluating the `(IDM_LANG + 42)` arithmetic.

    A name whose expression mentions an unknown name is left unresolved and
    reported: silently treating that as 0 would make every id under that base
    collide, and the whole point of the join is that ids are distinct.
    """
    values, unresolved = {}, set()

    def value(name, seen=()):
        if name in values:
            return values[name]
        if name in seen or name not in defines:
            unresolved.add(name)
            return None
        expr = defines[name]
        names = re.findall(r"[A-Za-z_][A-Za-z_0-9]*", expr)
        for other in names:
            if value(other, seen + (name,)) is None:
                unresolved.add(name)
                return None
        # Evaluate the arithmetic itself, with every identifier replaced by the
        # number it just resolved to. `/` becomes `//`: C truncates toward zero
        # and Python floors, which differ only for negative operands, and the
        # id space has none (every base is a positive literal).
        sub = expr
        for other in sorted(set(names), key=len, reverse=True):
            sub = re.sub(r"\b%s\b" % re.escape(other), "(%d)" % values[other], sub)
        sub = sub.replace("/", "//")
        if not re.fullmatch(r"[0-9+\-*/() \t]+", sub):
            unresolved.add(name)
            return None
        try:
            v = int(eval(sub, {"__builtins__": {}}, {}))   # noqa: S307 — digits and +-* only
        except Exception:
            unresolved.add(name)
            return None
        values[name] = v
        return v

    for name in list(defines):
        value(name)
    return values, unresolved


def _idcmd_range():
    """The 1-based line range of the IDCMD block in the reference's resource.h."""
    lines = read(REF_RES).split("\n")
    lo = next(i for i, l in enumerate(lines) if re.match(r"#\s*define\s+IDCMD\b", l.strip()))
    hi = next(i for i, l in enumerate(lines) if re.match(r"#\s*define\s+IDCMD_LIMIT\b", l.strip()))
    return lo + 1, hi + 1


def _idcmd_lines():
    lo, hi = _idcmd_range()
    return f"{lo}-{hi}"


def idcmd_block():
    """The reference's `IDCMD` accelerator block, from `resource.h`, as numbers.

    Found by its own delimiters (`#define IDCMD` .. `#define IDCMD_LIMIT`), not
    by a line number, so the reference moving it does not break the probe. The
    whole header is the dependency pool for its arithmetic — `IDC_PREV_DOC` is
    `(IDCMD+3)` — and the dialog ids it also mentions are dependencies only,
    never compared: they are Windows resource numbers, not commands.
    """
    lines = read(REF_RES).split("\n")
    lo, hi = _idcmd_range()
    block = parse_defines_text("\n".join(lines[lo - 1:hi]))
    pool = dict(parse_defines(REF_RES))
    pool.update(parse_defines(REF_IDS))
    pool.update(block)
    vals, _ = resolve(pool)
    return OrderedDict((n, vals[n]) for n in block if n in vals), [n for n in block if n not in vals]


_SPACE = None


def id_space():
    """(ref_idm, ref_bad, port_idm, port_bad, idcmd, idcmd_bad), cached."""
    global _SPACE
    if _SPACE is not None:
        return _SPACE
    ref_vals, ref_bad = resolve(parse_defines(REF_IDS))
    port_vals, port_bad = resolve(parse_defines(PORT_IDS))
    idcmd, idcmd_bad = idcmd_block()
    _SPACE = (ref_vals, ref_bad, port_vals, port_bad, idcmd, idcmd_bad)
    return _SPACE


def cmd_idmap():
    print("--- the command-id space: the reference's numbers vs the port's")
    ref, ref_bad, port, port_bad, idcmd, idcmd_bad = id_space()
    if ref_bad or port_bad or idcmd_bad:
        print(f"  FAIL\tunresolved names: menuCmdID.h reference {sorted(ref_bad)[:6]} port "
              f"{sorted(port_bad)[:6]} · resource.h block {sorted(idcmd_bad)[:6]}")
        return 1

    # The port has no resource.h, so the IDCMD block lives in its menuCmdID.h.
    # Anything else in the reference's resource.h is a dialog or icon id — a
    # Windows resource number with no macOS counterpart, deliberately not ported.
    shared = sorted(set(k for k in ref if k.startswith("IDM_")) | set(k for k in port if k.startswith("IDM_")))
    both = [k for k in shared if k in ref and k in port]
    only_ref = [k for k in shared if k not in port]
    only_port = [k for k in shared if k not in ref]
    drift = [k for k in both if ref[k] != port[k]]

    print(f"  {'OK  ' if not drift else 'FAIL'}\t{len(both)} IDM_* names carry the same number in both")
    for k in drift[:12]:
        print(f"        DRIFT {k}: reference {ref[k]} vs port {port[k]}")
    if only_ref:
        print(f"  FAIL\t{len(only_ref)} reference ids the port does not define: {only_ref[:10]}")
    if only_port:
        print(f"  note \t{len(only_port)} ids only the port defines: {', '.join(only_port[:6])}")

    bad = [k for k in idcmd if k not in port or port[k] != idcmd[k]]
    print(f"  {'OK  ' if not bad else 'FAIL'}\tthe IDCMD block (the reference's resource.h:"
          f"{_idcmd_lines()}, the port's menuCmdID.h) agrees on {len(idcmd) - len(bad)} of {len(idcmd)}")
    for k in bad[:8]:
        print(f"        DRIFT {k}: reference {idcmd.get(k)} vs port {port.get(k)}")

    # The digest of the shared space, so a change to one number is visible in one line.
    blob = "\n".join(f"{k}={ref[k]}" for k in both).encode()
    print(f"  digest\tthe shared id space is {hashlib.sha256(blob).hexdigest()[:16]}… "
          f"({len(both)} names, {min(ref.values())}..{max(ref.values())})")
    return 1 if (drift or only_ref or bad) else 0


# --------------------------------------------------------------------------
# the reference's menu tree
# --------------------------------------------------------------------------

_STR = re.compile(r'"((?:[^"\\]|\\.)*)"')


def rc_label(raw):
    """One .rc quoted label → (displayed text, access-key index).

    Windows' menu-resource rule, which the reference's `purgeMenuItemString`
    implements and the port's `tools/gen_menu_mnemonics.py` re-implements: a
    single `&` marks the next character as the access key and is not displayed,
    while `&&` displays one literal `&`. So `"Cu&t"` displays "Cut" underlining
    the `u`, `"Ignore Case && Whole Word"` displays "Ignore Case & Whole Word"
    with **no** access key, and `"&&&"` is a literal `&` that then takes the next
    character as its key.

    The index is a position in the *displayed* text, in UTF-16 code units — the
    same unit the port's table uses. For every label in `IDR_M30_MENU` that is
    also a Python index, because those labels are all BMP.
    """
    raw = raw.replace('\\"', '"').replace("\\\\", "\\")
    disp = []
    mnemonic = -1
    i = 0
    while i < len(raw):
        c = raw[i]
        if c == "&":
            if i + 1 < len(raw) and raw[i + 1] == "&":
                disp.append("&")
                i += 2
                continue
            if mnemonic < 0:
                mnemonic = len(disp)
            i += 1
            continue
        disp.append(c)
        i += 1
    return "".join(disp), mnemonic


def strip_mnemonic(label):
    """The displayed text only — the rule above, without the index."""
    return rc_label(label)[0]


def parse_reference_menu():
    """The rows of `IDR_M30_MENU`, in display order.

    Each row: dict(pos=path of positions, depth, menu=0-based top-level index,
    path=label path, kind=item|popup, label, id, value, sep).

    The resource contains **two** `POPUP "&Language"` entries on purpose (the
    flat list and the A-Z compact one) and removes one at boot
    (`Notepad_plus.cpp:280-287`), so `menu` keeps them apart: a label path would
    merge them and hide the very thing the boot code decides.
    """
    lines = read(REF_RC).split("\n")
    start = next(i for i, l in enumerate(lines) if l.startswith(f"{MENU_RESOURCE} MENU"))
    values = id_space()[0]

    rows = []
    stack = []                              # open popups: (label, index-in-parent, depth)
    counters = {}                           # parent positions -> next index
    top = -1
    depth = 0                               # BEGINs currently open
    pending = None                          # a POPUP whose BEGIN has not arrived yet

    def emit(kind, label, idm, flags="", mnemonic=-1):
        parent = tuple(s[1] for s in stack)
        idx = counters.get(parent, 0)
        counters[parent] = idx + 1
        rows.append(dict(positions=list(parent) + [idx], index=idx, depth=len(stack), menu=top,
                         path="/".join([s[0] for s in stack] + ([label] if kind != "sep" else [])),
                         kind=kind, label=label, id=idm or "", value=values.get(idm) if idm else None,
                         flags=flags, mnemonic=mnemonic))
        return idx

    i = start + 1
    while i < len(lines):
        line = lines[i].strip()
        if line == "BEGIN":
            depth += 1
            if pending:
                stack.append((pending[0], emit("popup", pending[0], pending[1], pending[2],
                                               pending[3]), depth))
                pending = None
        elif line == "END":
            if stack and stack[-1][2] == depth:
                stack.pop()
            depth -= 1
            if depth <= 0:
                break
        elif line.startswith("POPUP"):
            m = _STR.search(line)
            idm = re.search(r"\bID[M][A-Z_0-9]*\b", line)
            if not stack and pending is None:
                top += 1
            disp, mn = rc_label(m.group(1)) if m else ("", -1)
            pending = (disp, idm.group(0) if idm else "", _flags(line, idm), mn)
        elif line.startswith("MENUITEM"):
            idm = re.search(r"\bID[M][A-Z_0-9]*\b", line)
            if "SEPARATOR" in line:
                emit("sep", "", "")
            else:
                m = _STR.search(line)
                disp, mn = rc_label(m.group(1)) if m else ("", -1)
                emit("item", disp, idm.group(0) if idm else "", _flags(line, idm), mn)
        i += 1
    if pending or stack or depth:
        raise RuntimeError("the menu resource did not close cleanly")
    # `menu` is the top-level position, which is what the port's dump reports too.
    # It is not the count of popups: the resource appends three bare MENUITEMs
    # after "&?" (＋ and ✕, plus the ▼ popup), so the resource has 17 top-level
    # rows while the live menu bar has 13 popups and 3 glyphs.
    for r in rows:
        r["menu"] = r["positions"][0]
    return rows, i + 1


def _flags(line, idm):
    """What follows the command name on a MENUITEM/POPUP line: `GRAYED`, `HELP`,
    `CHECKED`, `INACTIVE`. These are the resource's own statements about the
    item's initial state — `MENUITEM "Recent Window", IDM_DROPLIST_LIST, GRAYED`
    and `MENUITEM "＋", IDM_FILE_NEW, HELP` (the `HELP` style is what makes
    Windows right-justify the item in the menu bar, which is why ＋ and ✕ sit at
    the right end) — and the port has to answer for them too."""
    if not idm:
        return ""
    tail = line[idm.end():]
    parts = [p.strip() for p in tail.replace("|", ",").split(",")]
    return " ".join(p for p in parts if p and not p.startswith("//"))


def cmd_ref():
    print(f"--- the Windows feature surface: {MENU_RESOURCE} in {os.path.relpath(REF_RC, REF)}")
    rows, end_line = parse_reference_menu()
    if not rows:
        print("  FAIL\tthe menu resource was not found — the spine is missing")
        return 1
    kinds = {}
    for r in rows:
        kinds[r["kind"]] = kinds.get(r["kind"], 0) + 1
    items = [r for r in rows if r["kind"] == "item"]
    named = [r for r in items if r["id"]]
    unresolved = [r for r in items if r["id"] and r["value"] is None]
    dupes = {}
    for r in named:
        dupes.setdefault(r["value"], []).append(r)
    shared = {v: rs for v, rs in dupes.items() if len(rs) > 1}

    print(f"  parsed\tlines up to {end_line}: {kinds.get('popup', 0)} POPUP, "
          f"{kinds.get('item', 0)} MENUITEM, {kinds.get('sep', 0)} SEPARATOR")
    print(f"  {'OK  ' if not unresolved else 'FAIL'}\t{len(named)} of {len(items)} items carry a command, "
          f"{len(named) - len(unresolved)} resolve to a number via menuCmdID.h")
    for r in unresolved[:8]:
        print(f"        UNRESOLVED {r['id']} at {r['path']}")
    print(f"  {'OK  ' if not shared else 'note '}\t{len(dupes)} distinct command ids "
          + (f"({len(shared)} of them appear more than once — the reference reuses ids for the same "
             f"command in two menus, e.g. {', '.join(sorted(rs[0]['id'] for rs in shared.values())[:4])})"
             if shared else ""))

    print("  surface\ttop-level popups, in the order the resource lists them:")
    for r in [x for x in rows if x["depth"] == 0]:
        kids = [x for x in rows if x["depth"] == 1 and x["positions"][:-1] == r["positions"]]
        n_item = len([x for x in kids if x["kind"] == "item"])
        n_pop = len([x for x in kids if x["kind"] == "popup"])
        n_sep = len([x for x in kids if x["kind"] == "sep"])
        deeper = len([x for x in rows if x["depth"] > 1 and x["positions"][0] == r["positions"][0]])
        print(f"        {r['label']:<12} {n_item:>3} items  {n_pop:>2} submenus  {n_sep:>2} separators"
              f"  {deeper:>3} deeper rows")
    total = len([x for x in rows if x["depth"] > 0])
    print(f"  total \t{total} rows below the menu bar, {len(items)} of them commands")
    return 1 if unresolved else 0


# --------------------------------------------------------------------------
# the port's tree, as the application wrote it
# --------------------------------------------------------------------------

DUMP_PATH = os.environ.get("NPP_QA_P78_DUMP", "/tmp/p78/menu-tree.tsv")


def read_dump(path=None):
    """The dump `-[AppDelegate _qa78DumpMenuTree]` wrote.

    Rows are the app's own; the `#` header carries the two boot-time decisions
    a static read of the resource cannot answer (which Language popup survived,
    how many languages are excluded), so the join never has to assume them.
    """
    path = path or DUMP_PATH
    if not os.path.exists(path):
        raise SystemExit(f"no dump at {path} — launch the app with NPP_QA_P78_MENU_DUMP={path}")
    rows, header = [], {}
    for line in read(path).split("\n"):
        if not line:
            continue
        if line.startswith("#"):
            key, _, val = line[1:].partition("\t")
            header[key.strip()] = val.strip()
            continue
        menu, depth, positions, kind, label, cmd, mnemonic = line.split("\t")
        rows.append(dict(menu=int(menu), depth=int(depth), positions=positions, kind=kind,
                         label=label, value=int(cmd), mnemonic=int(mnemonic),
                         id="", index=-1, path="", flags="", parent=""))
    # The parent's label, from the position path: the runtime regions are named by
    # the submenu they hang off ("Recent Files", a plugin's own popup), and the id
    # alone cannot tell a dynamic row from a static one — the reference inserts
    # many of them with id -1 and dispatches them by position
    # (Notepad_plus.cpp:557, :568, :5973).
    by_pos = {(r["menu"], r["positions"]): r for r in rows}
    for r in rows:
        if "." in r["positions"]:
            parent = by_pos.get((r["menu"], r["positions"].rsplit(".", 1)[0]))
            r["parent"] = parent["label"] if parent else ""
    return rows, header


def rc_menu_to_port(rc_menu, compact):
    """The top-level index the port uses for a top-level position of the resource.

    The resource lists 14 popups (two of them "&Language") and three bare items;
    the live bar has 13 popups and three glyphs, because
    `Notepad_plus.cpp:280-287` removes one Language popup at boot — the flat one
    when `_isLangMenuCompact` (the default), the A-Z one otherwise. The port never
    builds the one that would be removed, so the observable tree is the same and
    the indices shift by one after position 6. `resource.h:790-802`'s MENUINDEX_*
    are the reference's own names for these positions.
    """
    if rc_menu <= 4:
        return rc_menu
    if rc_menu == 5:
        return None if compact else 5
    if rc_menu == 6:
        return 5 if compact else None
    if 7 <= rc_menu <= 13:
        return rc_menu - 1
    if 14 <= rc_menu <= 16:
        return rc_menu - 1
    return None


# --------------------------------------------------------------------------
# the join, and the verdicts
# --------------------------------------------------------------------------

# The four verdicts a row can end with, and what each one costs.
#
#   parity   the port has the item, in the same menu, with the same label.
#   delta    the port answers the same command through a different label or
#            mechanism, and the reason is recorded (the Tier-2/3/4 notes).
#   refused  the port does not offer it, as a decision, with the reason.
#   gap      nobody decided. **The harness fails.**
VERDICTS = ("parity", "delta", "refused", "gap")

# Rows that are not the port's to answer for: the Language popup the boot
# removes, and the separators, which are structural and compared as a shape
# (count and position per menu) rather than one by one.
STRUCTURAL = ("variant-inactive", "structural")


def load_decisions():
    """The human-authored justifications, keyed by `id` or `id@path`.

    Only rows the join cannot call `parity` need an entry here, which keeps the
    file short and makes every entry a claim that can be argued with. A row that
    needs one and has none is a `gap`.
    """
    path = os.path.join(GOLDEN, "decisions.tsv")
    out = {}
    if not os.path.exists(path):
        return out
    for line in read(path).split("\n"):
        if not line.strip() or line.startswith("#"):
            continue
        cols = line.split("\t")
        if len(cols) < 4:
            continue
        key = cols[1] + ("" if not cols[2] else "@" + cols[2])
        out[key] = dict(id=cols[1], path=cols[2], status=cols[3], reason=cols[4] if len(cols) > 4 else "",
                        evidence=cols[5] if len(cols) > 5 else "")
    return out


def join(compact=None, dump=None):
    """Every resource row, with its verdict. Order is the resource's own."""
    rows, _ = parse_reference_menu()
    dump_rows, header = read_dump(dump)
    if compact is None:
        compact = header.get("langMenuCompact", "yes") == "yes"
    decisions = load_decisions()

    by_menu = {}
    for r in dump_rows:
        by_menu.setdefault(r["menu"], []).append(r)
    by_value = {}
    for r in dump_rows:
        if r["value"] > 0:
            by_value.setdefault(r["value"], []).append(r)

    out = []
    for r in rows:
        pm = rc_menu_to_port(r["menu"], compact)
        mine = by_menu.get(pm, [])
        row = dict(r)
        row["port_menu"] = pm
        row["port_label"] = ""
        row["port_positions"] = ""
        if pm is None:
            row["verdict"] = "variant-inactive"
            row["note"] = "the resource's other &Language popup: the boot removes it " \
                          "(Notepad_plus.cpp:280-287), so neither product shows it"
            out.append(row)
            continue
        if r["kind"] == "sep":
            row["verdict"] = "structural"
            out.append(row)
            continue
        if r["kind"] == "popup":
            hit = [p for p in mine if p["kind"] == "popup" and p["label"] == r["label"]]
            if hit:
                row["port_label"], row["port_positions"] = hit[0]["label"], hit[0]["positions"]
                row["verdict"] = "parity" if hit[0]["mnemonic"] == r["mnemonic"] else "gap"
                if row["verdict"] == "gap":
                    row["note"] = (f"the port underlines position {hit[0]['mnemonic']}, the "
                                   f"resource says {r['mnemonic']}")
            else:
                row["verdict"] = "gap"
            out.append(_decide(row, decisions))
            continue
        hit = [p for p in mine if p["value"] == r["value"] and p["kind"] in ("item", "glyph")]
        if hit:
            row["port_label"], row["port_positions"] = hit[0]["label"], hit[0]["positions"]
            same_label = hit[0]["label"] == r["label"]
            same_key = hit[0]["mnemonic"] == r["mnemonic"]
            row["verdict"] = "parity" if (same_label and same_key) else "gap"
            if not same_label:
                row["note"] = f"the port labels it '{hit[0]['label']}'"
            elif not same_key:
                row["note"] = (f"the port's access key is at {hit[0]['mnemonic']}, the "
                               f"resource says {r['mnemonic']}")
            out.append(_decide(row, decisions))
            continue
        elsewhere = [p for v, ps in by_value.items() if v == r["value"] for p in ps
                     if p["kind"] in ("item", "glyph")]
        if elsewhere:
            row["port_label"] = elsewhere[0]["label"]
            row["port_positions"] = elsewhere[0]["positions"]
            row["verdict"] = "gap"
            row["note"] = f"the port answers this command in menu {elsewhere[0]['menu']} instead"
            out.append(_decide(row, decisions))
            continue
        row["verdict"] = "gap"
        out.append(_decide(row, decisions))
    return out, dump_rows, header, compact


def _decide(row, decisions):
    """A row the join could not call parity is whatever the decisions table says;
    with no entry it stays a gap, and the harness fails on a gap."""
    if row["verdict"] == "parity":
        row.setdefault("note", "")
        return row
    key = (row["id"] or "") + ("" if not row["path"] else "@" + row["path"])
    d = decisions.get(key) or decisions.get(row["id"] or "")
    if d:
        row["verdict"] = d["status"]
        row["note"] = d["reason"]
        row["evidence"] = d["evidence"]
    else:
        row["verdict"] = "gap"
        row.setdefault("note", row.get("note", ""))
    return row


def dynamic_rows(joined, dump_rows, compact, regions=None):
    """Every port row the resource does not list, each attributed to a region.

    Both products fill parts of the menu at runtime — the recent-files list, the
    window list, the saved macros, the user commands, the plugin commands, the
    user-defined languages — and the resource lists none of those (the File
    popup's block has no MRU rows at all; `menuCmdID.h`'s own comment counts
    "Exit"'s position "without counting 'Recent files history' items"). So these
    are not gaps in the resource's favour. An *unattributed* one is: it means the
    port shows something no part of the reference adds.
    """
    regions = regions or runtime_regions()
    listed = {}
    for r in joined:
        if r["port_menu"] is not None and r.get("value"):
            listed.setdefault(r["port_menu"], set()).add(r["value"])
    accounted, unaccounted = [], []
    for p in dump_rows:
        if p["kind"] == "sep" or p["value"] <= 0:
            continue
        if p["value"] in listed.get(p["menu"], set()):
            continue
        name, cite = region_of(p, regions)
        (accounted if name else unaccounted).append((name, cite, p))
    return accounted, unaccounted


def fmt_row(r):
    return "\t".join([str(r["menu"]), ".".join(str(x) for x in r["positions"]), r["kind"],
                      r["path"], r["label"], r["id"], str(r["value"] or ""), r["verdict"],
                      r.get("note", "")])


# --------------------------------------------------------------------------
# the tray popup, and the runtime regions
# --------------------------------------------------------------------------

# The second MENU resource in the same file. The reference tracks it as its own
# popup (`IDR_SYSTRAYPOPUP_MENU`, rc:1374-1387); its single `POPUP "Popup"`
# wrapper is the HMENU artifact — the submenu is the thing TrackPopupMenu is
# handed — so the wrapper is dropped and its children are the surface.
TRAY_RESOURCE = "IDR_SYSTRAYPOPUP_MENU"
TRAY_PORT_MENU = 100


def runtime_regions():
    """Where the reference itself adds menu rows at runtime, as row tests.

    The resource is the *static* spine. Neither product's live menu is only the
    spine, and the reference's own code says where: `PluginsManager.cpp:626-632`
    inserts Plugins Admin and a separator; `:579-610` inserts a submenu per plugin
    and the plugin's commands inside it; `lastRecentFileList.cpp:87-135` builds the
    "&Recent Files" submenu and its rows; `menuCmdID.h:657-664`'s two MRU ranges are
    the Window menu's document list and the ▼ drop list; `Notepad_plus.cpp:633` and
    `:674` insert the external-lexer and user-defined languages; and `:557`, `:568`
    and `:5973` insert the saved macros and user commands with
    `static_cast<UINT_PTR>(-1)` — no command id at all, because those rows are
    dispatched by *position* in the menu.

    Each test is deliberately narrow. A row from one of these regions is not a gap
    in the resource's favour; but a row that belongs to none of them, in a menu
    that has no runtime region, is exactly the failure worth catching: the port
    offering something the Windows version does not.
    """
    _, _, port, _, _, _ = id_space()
    v = lambda n: port[n]
    in_range = lambda p, a, b: v(a) <= p["value"] <= v(b)
    position_row = lambda p: p["value"] == -1 and p["kind"] == "item"
    return [
        ("Plugins Admin row", lambda p: p["value"] == v("IDM_SETTING_PLUGINADM"),
         "PluginsManager.cpp:626-632 (the row, plus a separator)"),
        ("plugin rows", lambda p: p["menu"] == 10 and
         (p["kind"] == "popup" or (p["kind"] == "item" and p["parent"] != "Plugins")),
         "PluginsManager.cpp:579-610 (a submenu per plugin, its commands inside)"),
        ("saved macros", lambda p: p["menu"] == 8 and position_row(p),
         "Notepad_plus.cpp:557 / :5973 (id -1: dispatched by position)"),
        ("user commands", lambda p: p["menu"] == 9 and position_row(p),
         "Notepad_plus.cpp:568 (id -1: dispatched by position)"),
        ("window list", lambda p: in_range(p, "IDM_WINDOW_MRU_FIRST", "IDM_WINDOW_MRU_LIMIT"),
         "menuCmdID.h:657-658, filled by the Window menu's BuildMenuFile"),
        ("drop list", lambda p: v("IDR_DROPLIST_MENU") <= p["value"] < v("IDR_DROPLIST_MENU") + 100,
         "menuCmdID.h:662-664, the ▼ popup's list"),
        ("external-lexer languages", lambda p: in_range(p, "IDM_LANG_EXTERNAL", "IDM_LANG_EXTERNAL_LIMIT"),
         "Notepad_plus.cpp:633"),
        ("user-defined languages", lambda p: v("IDM_LANG_USER") + 1 <= p["value"] <= v("IDM_LANG_USER_LIMIT"),
         "Notepad_plus.cpp:674 (IDM_LANG_USER + i + 1 — the bare IDM_LANG_USER row is the static "
         "\"User-Defined\" item of the resource, not a runtime one)"),
        ("recent files", lambda p: p["menu"] == 0 and p["parent"] == "Recent Files",
         "lastRecentFileList.cpp:87-135 (the submenu and its rows)"),
        ("tray popup", lambda p: p["menu"] == TRAY_PORT_MENU,
         "IDR_SYSTRAYPOPUP_MENU — compared as its own spine, see the `tray` mode"),
    ]


def region_of(row, regions):
    for name, test, cite in regions:
        if test(row):
            return name, cite
    return None, None

def parse_menu_resource(name):
    """Any MENU resource in the reference's .rc, parsed the same way."""
    global MENU_RESOURCE
    keep = MENU_RESOURCE
    try:
        MENU_RESOURCE = name
        return parse_reference_menu()[0]
    finally:
        MENU_RESOURCE = keep


def cmd_tray():
    print(f"--- the tray popup: {TRAY_RESOURCE}")
    rows = parse_menu_resource(TRAY_RESOURCE)
    kids = [r for r in rows if r["depth"] == 1]
    print(f"  parsed\t{len(kids)} rows inside the wrapper "
          f"({len([r for r in kids if r['kind'] == 'item'])} items, "
          f"{len([r for r in kids if r['kind'] == 'sep'])} separators)")
    dump, _ = read_dump()
    mine = [r for r in dump if r["menu"] == TRAY_PORT_MENU]
    bad = 0
    if len(mine) != len(kids):
        print(f"  FAIL\tthe port's tray popup has {len(mine)} rows, the resource has {len(kids)}")
        bad = 1
    for r, p in zip(kids, mine):
        ok = r["kind"] == p["kind"] and (r["kind"] == "sep" or
                                         (r["label"] == p["label"] and r["value"] == p["value"] and
                                          r["mnemonic"] == p["mnemonic"]))
        if not ok:
            print(f"  DIFFER\tslot {r['index']}: resource {r['kind']} '{r['label']}' "
                  f"[{r['value']}] vs port {p['kind']} '{p['label']}' [{p['value']}]")
            bad = 1
    if not bad:
        print(f"  OK  \tall {len(kids)} rows agree, item for item, in order, with the same "
              f"command and access key")
    return bad


# --------------------------------------------------------------------------
# the shape check: is the port's menu the resource's menu, in order?
# --------------------------------------------------------------------------

def same_row(r, p):
    """One resource row against one dump row. Separators match each other; popups
    match on label and access key (a POPUP has no command); items match on
    command, label and access key."""
    if r["kind"] != p["kind"] and not (r["kind"] == "popup" and p["kind"] == "glyph"):
        return False
    if r["kind"] == "sep":
        return True
    if r["kind"] == "popup":
        return r["label"] == p["label"] and r["mnemonic"] == p["mnemonic"]
    return (r["value"] == p["value"] and r["label"] == p["label"]
            and r["mnemonic"] == p["mnemonic"])


def static_ids(rows, compact):
    """The command numbers the resource itself lists, per port menu index.

    The runtime regions are named by id ranges, and a range can overlap the
    resource: `IDM_WINDOW_MRU_FIRST` is both the Window menu's GRAYED placeholder
    in the resource and the first id the runtime document list uses, and
    `IDM_LANG_USER` is the resource's "User-Defined" row while
    `IDM_LANG_USER + i + 1` are the runtime UDL rows (Notepad_plus.cpp:674). So a
    row is only allowed to be *runtime* when the resource does not list that
    command in that menu at all — otherwise a static row filed in the wrong place
    would be excused as if the reference had added it.
    """
    out = {}
    for r in rows:
        pm = rc_menu_to_port(r["menu"], compact)
        if pm is not None and r.get("value"):
            out.setdefault(pm, set()).add(r["value"])
    return out


def is_product_rename(ref_text, port_text):
    """Is the port's text the reference's text under the product-name rule?

    The rule lives in `NppCore/include/NppProductName.h`: a string that names this
    application says Textoryx, a string that names the Windows program keeps its
    name. A harness that compares the two products' strings therefore has to allow
    exactly that and nothing else — everything else about the string still has to
    agree, because the point of the comparison is to catch a string that changed in
    a way nobody wrote down.
    """
    return bool(ref_text) and ref_text.replace(PRODUCT_NAME, PORT_PRODUCT) == port_text


def is_decided_rename(ref, port, decided):
    """A resource row a decision accounts for, met by the port's row for the same
    command — the shape the Textoryx rebrand makes.

    `is_decided` alone is not enough here, because the existing use of a decision is
    "the port does not have this row at all" (the two updater rows, deleted on both
    products): the walker skips the resource row and moves on. A renamed row is the
    opposite — the port *does* have it, one label away — and skipping the resource
    row would then report the port's row as an extra one and misalign everything
    after it, which is what the first run of the rebrand did.

    So the pair is consumed together when the decision covers the resource row and
    the two rows are the same row under exactly one difference: the label, renamed
    by the product-name rule (NppCore/include/NppProductName.h — the reference's
    label with `Notepad++` replaced by this product's name, and nothing else). The
    command number, the kind and the access key still have to agree, so this cannot
    excuse a row that moved, changed command or lost its mnemonic.
    """
    if not is_decided(ref, decided) or ref["kind"] != port["kind"]:
        return False
    if ref["label"].replace(PRODUCT_NAME, PORT_PRODUCT) != port["label"]:
        return False
    if ref["kind"] == "item":
        return bool(ref["value"]) and ref["value"] == port["value"]
    if ref["kind"] == "popup":
        return ref["mnemonic"] == port["mnemonic"]
    return False


def align(ref_rows, port_rows, regions, decided, listed):
    """Walk the two sequences together; the only rows either side may have that
    the other does not are runtime-region rows (plus the separator one of them
    brought), and resource rows a decision has already accounted for. Returns the
    first disagreement, or None.

    The separator rule needs a word: a runtime region that inserts a row often
    inserts a separator with it (Plugins Admin does exactly that,
    `PluginsManager.cpp:626-632`), and that separator is not in the resource. So a
    separator may be skipped only immediately after a runtime row was skipped, and
    only where the resource does not have a separator of its own at that point —
    otherwise a missing separator would be waved through.
    """
    i = j = 0
    after_runtime = False
    after_decided = False
    while i < len(ref_rows) or j < len(port_rows):
        if i < len(ref_rows) and j < len(port_rows) and same_row(ref_rows[i], port_rows[j]):
            i += 1
            j += 1
            after_runtime = after_decided = False
            continue
        # a row the port has, renamed by the product-name rule (see
        # is_decided_rename) — consume both sides, they are the same row
        if i < len(ref_rows) and j < len(port_rows) and \
                is_decided_rename(ref_rows[i], port_rows[j], decided):
            i += 1
            j += 1
            after_runtime = after_decided = False
            continue
        if i < len(ref_rows) and is_decided(ref_rows[i], decided):
            i += 1
            after_decided = True
            continue
        # The same courtesy the runtime rows get, on the other side: a resource row
        # a decision accounts for can take a separator with it, because that is what
        # the reference does — Notepad_plus.cpp:572-581 deletes the two updater rows
        # by command and then the separator they left behind by position. Only
        # allowed where the port has no separator of its own at that point.
        if i < len(ref_rows) and ref_rows[i]["kind"] == "sep" and after_decided and \
                (j >= len(port_rows) or port_rows[j]["kind"] != "sep"):
            i += 1
            continue
        if j < len(port_rows):
            if port_rows[j]["kind"] != "sep":
                name, _ = region_of(port_rows[j], regions)
                if name and port_rows[j]["value"] not in listed:
                    j += 1
                    after_runtime = True
                    continue
            elif after_runtime and (i >= len(ref_rows) or ref_rows[i]["kind"] != "sep"):
                j += 1
                continue
        if i < len(ref_rows) and j >= len(port_rows):
            return dict(kind="missing", row=ref_rows[i])
        if i >= len(ref_rows):
            return dict(kind="extra", row=port_rows[j])
        return dict(kind="differs", ref=ref_rows[i], port=port_rows[j])
    return None


def decided_keys():
    """The rows a decision accounts for, as (id, path) pairs plus bare ids."""
    decisions = load_decisions()
    exact, anywhere = set(), set()
    for d in decisions.values():
        if d["status"] not in ("delta", "refused"):
            continue
        if d["path"]:
            exact.add((d["id"], d["path"]))
        elif d["id"]:
            anywhere.add(d["id"])
    return exact, anywhere


def is_decided(row, decided):
    exact, anywhere = decided
    if (row["id"], row["path"]) in exact:
        return True
    return bool(row["id"]) and row["id"] in anywhere


def cmd_shape():
    print("--- the shape of each menu: the resource's rows, in order, against the port's")
    rows, _ = parse_reference_menu()
    dump, header = read_dump()
    compact = header.get("langMenuCompact", "yes") == "yes"
    regions = runtime_regions()
    decided = decided_keys()
    listed_by_menu = static_ids(rows, compact)
    bad = 0
    for top in [r for r in rows if r["depth"] == 0]:
        pm = rc_menu_to_port(top["menu"], compact)
        if pm is None:
            continue
        ref_rows = [r for r in rows if r["menu"] == top["menu"] and 0 < r["depth"] <= 3]
        port_rows = [p for p in dump if p["menu"] == pm and p["depth"] > 0]
        listed = listed_by_menu.get(pm, set())
        drift = align(ref_rows, port_rows, regions, decided, listed)
        n_dyn = len([p for p in port_rows if p["kind"] != "sep" and p["value"] not in listed
                     and region_of(p, regions)[0]])
        n_dec = len([r for r in ref_rows if is_decided(r, decided)])
        tail = []
        if n_dyn:
            tail.append(f"+{n_dyn} runtime")
        if n_dec:
            tail.append(f"{n_dec} decided")
        if drift is None:
            print(f"  OK  \t{top['label']:<10} {len(ref_rows):>3} resource rows in {len(port_rows):>3} "
                  f"port rows" + (f"  ({', '.join(tail)})" if tail else ""))
        else:
            bad += 1
            if drift["kind"] == "missing":
                r = drift["row"]
                print(f"  FAIL\t{top['label']}: the port has nothing for '{r['label']}' "
                      f"[{r['id']}] at position {r['index']}")
            elif drift["kind"] == "extra":
                p = drift["row"]
                print(f"  FAIL\t{top['label']}: the port has '{p['label']}' [{p['value']}] where "
                      f"the resource has nothing — and it belongs to no runtime region")
            else:
                r, p = drift["ref"], drift["port"]
                print(f"  FAIL\t{top['label']}: resource '{r['label']}' [{r['id']}] vs port "
                      f"'{p['label']}' [{p['value']}] at position {r['index']}")
    empties = [name for name, _, _ in regions
               if not [p for p in dump if p["kind"] != "sep"
                       and p["value"] not in listed_by_menu.get(p["menu"], set())
                       and region_of(p, regions)[0] == name]]
    if empties:
        print(f"  note \tthese runtime regions were empty in this launch, so their rows were not "
              f"exercised: {', '.join(empties)}")
    return bad


def cmd_join():
    print("--- the Windows surface vs the tree the port built")
    joined, dump_rows, header, compact = join()
    counts = {}
    for r in joined:
        counts[r["verdict"]] = counts.get(r["verdict"], 0) + 1
    print(f"  dump   \t{os.path.relpath(DUMP_PATH, os.getcwd()) if DUMP_PATH.startswith('/') else DUMP_PATH}"
          f": {len(dump_rows)} rows, langMenuCompact={header.get('langMenuCompact')}, "
          f"excludedLanguages={header.get('excludedLanguages')}")
    print(f"  resource\t{len(joined)} rows: " +
          "  ".join(f"{k}={counts.get(k, 0)}" for k in ("parity", "delta", "refused", "gap") + STRUCTURAL))
    gaps = [r for r in joined if r["verdict"] == "gap"]
    if gaps:
        print(f"  GAP\t{len(gaps)} rows the port does not answer for and no decision explains:")
        for r in gaps[:40]:
            print(f"        {r['path']}  [{r['id']} = {r['value']}]  {r.get('note', '')}")
        if len(gaps) > 40:
            print(f"        … and {len(gaps) - 40} more")
    dyn, unaccounted = dynamic_rows(joined, dump_rows, compact)
    regions = {}
    for name, _, p in dyn:
        regions.setdefault(name, []).append(p)
    print(f"  dynamic\t{len(dyn)} rows the port adds that the resource does not list, "
          f"all in {len(regions)} runtime region(s)"
          + (": " + ", ".join(f"{k} ({len(v)})" for k, v in sorted(regions.items())) if regions else ""))
    for p in unaccounted[:12]:
        print(f"  UNATTRIBUTED\tmenu {p['menu']} position {p['positions']}: '{p['label']}' "
              f"[{p['value']}] — no part of the reference adds this")
    return 1 if (gaps or unaccounted) else 0


def cmd_needs():
    """Every row that needs a decision, as the rows a person has to justify."""
    joined, dump_rows, header, compact = join()
    need = [r for r in joined if r["verdict"] == "gap"]
    print(f"--- {len(need)} rows need a verdict (id, path, status, reason, evidence)")
    for r in need:
        print(f"{r['id']}\t{r['path']}\tdelta\t\t{r.get('note', '')}")
    return 0


CHECKLIST_COLS = ("menu", "positions", "kind", "path", "label", "id", "value", "mnemonic",
                  "verdict", "note")


def checklist_rows():
    """The whole table, derived: every resource row with its verdict."""
    joined, dump_rows, header, compact = join()
    return joined, dump_rows, header, compact


def write_checklist(path):
    rows, dump_rows, header, compact = checklist_rows()
    out = ["\t".join(CHECKLIST_COLS)]
    for r in rows:
        out.append("\t".join(str(x) for x in [
            r["menu"], ".".join(str(p) for p in r["positions"]), r["kind"], r["path"], r["label"],
            r["id"], r["value"] if r["value"] is not None else "", r["mnemonic"],
            r["verdict"], r.get("note", "")]))
    out.append(f"# langMenuCompact={header.get('langMenuCompact')} "
               f"excludedLanguages={header.get('excludedLanguages')} dump_rows={len(dump_rows)}")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        fh.write("\n".join(out) + "\n")
    return len(rows)


def stale_decisions():
    """Decisions that no longer explain anything: the row is parity now, or gone."""
    joined, _, _, _ = checklist_rows()
    by_key = {}
    for r in joined:
        by_key.setdefault((r["id"], r["path"]), []).append(r)
    decisions = load_decisions()
    stale = []
    for key, d in decisions.items():
        hits = by_key.get((d["id"], d["path"]), [])
        if not hits:
            stale.append((d, "the resource no longer has this row"))
        elif all(h["verdict"] == "parity" for h in hits):
            stale.append((d, "the port matches it now — the difference is gone"))
    return stale


def cmd_checklist():
    target = sys.argv[2] if len(sys.argv) > 2 else os.path.join(GOLDEN, "checklist.tsv")
    n = write_checklist(target)
    committed = os.path.join(GOLDEN, "checklist.tsv")
    print(f"--- golden/checklist.tsv: the derived table, {n} rows")
    print(f"  wrote   \t{target}")
    if os.path.abspath(target) == os.path.abspath(committed):
        print("  note    \twritten in place (the committed golden); `checklist <scratch>` is what "
              "the harness uses to compare")
        return 0
    if not os.path.exists(committed):
        print(f"  FAIL\t{committed} does not exist — nothing to compare against")
        return 1
    a, b = read(committed), read(target)
    if a == b:
        print("  OK    \tbyte-identical to the committed golden — no row moved, appeared or vanished")
        return 0
    import difflib
    diff = [l for l in difflib.unified_diff(a.split("\n"), b.split("\n"), "committed", "derived",
                                            lineterm="", n=0)][:24]
    print(f"  FAIL\tthe table drifted ({len(diff)} diff lines shown):")
    for l in diff:
        print(f"        {l}")
    return 1


def cmd_stale():
    print("--- the decisions table: does every entry still explain a difference?")
    stale = stale_decisions()
    decisions = load_decisions()
    print(f"  {'OK  ' if not stale else 'FAIL'}\t{len(decisions) - len(stale)} of {len(decisions)} "
          f"entries still buy something")
    for d, why in stale:
        print(f"        STALE {d['id'] or d['path']}: {why}")
    return 1 if stale else 0


def cmd_report():
    """docs/FEATURE_CHECKLIST.md, generated — never hand-written."""
    rows, dump_rows, header, compact = checklist_rows()
    counts = {}
    for r in rows:
        counts[r["verdict"]] = counts.get(r["verdict"], 0) + 1
    items = [r for r in rows if r["kind"] == "item"]
    ids = sorted({r["id"] for r in items if r["id"]})
    ref_rows, _ = parse_reference_menu()
    tops = [r for r in ref_rows if r["depth"] == 0]
    regions = runtime_regions()
    listed_by_menu = static_ids(ref_rows, compact)
    decided = decided_keys()
    _, unaccounted = dynamic_rows(rows, dump_rows, compact)
    empties = [name for name, _, _ in regions
               if not [p for p in dump_rows if p["kind"] != "sep"
                       and p["value"] not in listed_by_menu.get(p["menu"], set())
                       and region_of(p, regions)[0] == name]]

    L = []
    add = L.append
    add("# Feature checklist — the Windows surface, item by item")
    add("")
    add("<!-- GENERATED by qa/phase78/checklist.py report. Do not edit: the harness")
    add("     regenerates this file and fails if it differs. Every number below is derived")
    add("     from PowerEditor/src/Notepad_plus.rc and the port's own menu dump. -->")
    add("")
    add("Phase 78's question is not \"does the port work\" but \"is everything the Windows")
    add("version offers either offered here, or decided against in writing\". The spine is the")
    add("menu resource the application loads — `IDR_M30_MENU`, plus the tray popup's")
    add(f"`{TRAY_RESOURCE}` — because that resource *is* the feature surface as Notepad++")
    add("ships it, and it is machine-readable, so nothing a person forgot can be missing from")
    add("the checklist.")
    add("")
    add("## The numbers")
    add("")
    add(f"| | |")
    add(f"|---|---|")
    add(f"| menu rows in the resource | {len(ref_rows) - len(tops)} below the menu bar |")
    add(f"| of them commands | {len(items)} |")
    add(f"| distinct command numbers | {len(ids)} |")
    add(f"| rows the port's launch reports | {len(dump_rows)} |")
    add(f"| **parity** (same command, same place, same label, same access key) | "
        f"**{counts.get('parity', 0)}** |")
    add(f"| delta (answered differently, reason on record) | {counts.get('delta', 0)} |")
    add(f"| refused (not offered, reason on record) | {counts.get('refused', 0)} |")
    add(f"| **gap (nobody decided)** | **{counts.get('gap', 0)}** |")
    add(f"| the &Language popup the boot removes | {counts.get('variant-inactive', 0)} |")
    add(f"| separators (compared as shape, per menu) | {counts.get('structural', 0)} |")
    add("")
    add("The command numbers themselves are the contract, and they are identical in both")
    add("products: `menuCmdID.h` agrees on every `IDM_*` value, including the `IDCMD` block")
    add("the port moved out of the reference's `resource.h`. That is what lets the reference's")
    add("resource serve as the port's checklist at all.")
    add("")
    add("## The rows that are not plain parity")
    add("")
    add("Everything else in the two products agrees item for item. These are the rows that")
    add("differ, and why — the full text of each reason lives in")
    add("`qa/phase78/golden/decisions.tsv`, which is also the file the harness fails on when a")
    add("row needs an entry and has none.")
    add("")
    add("| row | verdict | why |")
    add("|---|---|---|")
    for r in rows:
        if r["verdict"] in ("delta", "refused"):
            reason = r.get("note", "").replace("|", "/")
            add(f"| `{r['path']}` ({r['id'] or 'no id'}) | {r['verdict']} | {reason} |")
    add("")
    add(f"The {counts.get('variant-inactive', 0)} `variant-inactive` rows are the other")
    add("`&Language` popup. The resource carries **two** — the flat list and the A–Z compact")
    add("one — and `Notepad_plus.cpp:280-287` deletes one at boot, so neither product ever")
    add("shows both. This launch reports the layout the reference's own default")
    add(f"(`_isLangMenuCompact = true`) keeps: **{header.get('langMenuCompact')}**.")
    add("")
    add("## Each menu, in the resource's order")
    add("")
    add("| menu | resource rows | port rows | runtime rows | decided rows | in order? |")
    add("|---|---|---|---|---|---|")
    for top in tops:
        pm = rc_menu_to_port(top["menu"], compact)
        if pm is None:
            add(f"| {top['label']} | — | — | — | — | the other &Language popup |")
            continue
        ref_rows_m = [r for r in ref_rows if r["menu"] == top["menu"] and 0 < r["depth"] <= 3]
        port_rows_m = [p for p in dump_rows if p["menu"] == pm and p["depth"] > 0]
        listed = listed_by_menu.get(pm, set())
        n_dyn = len([p for p in port_rows_m if p["kind"] != "sep" and p["value"] not in listed
                     and region_of(p, regions)[0]])
        n_dec = len([r for r in ref_rows_m if is_decided(r, decided)])
        drift = align(ref_rows_m, port_rows_m, regions, decided, listed)
        add(f"| {top['label']} | {len(ref_rows_m)} | {len(port_rows_m)} | {n_dyn} | {n_dec} | "
            + ("yes" if drift is None else "**no**") + " |")
    add("")
    add("`in order?` is the strongest check in the phase: the two sequences are walked together")
    add("and must match element for element — same kind, same label, same command, same access")
    add("key — with only two exceptions: a port row that belongs to a runtime region the")
    add("reference itself fills, and a resource row a decision accounts for (plus a separator")
    add("either of them took with it, which is what the reference's own `DeleteMenu` calls do).")
    add("")
    add("## The runtime regions")
    add("")
    add("The resource is the static spine. Both products add rows at runtime, and each region")
    add("is named from the reference's own code so the harness can tell \"the reference adds")
    add("this\" from \"the port invented this\".")
    add("")
    add("| region | the reference's code | exercised in this launch? |")
    add("|---|---|---|")
    for name, _, cite in regions:
        add(f"| {name} | {cite} | {'no' if name in empties else 'yes'} |")
    add("")
    if unaccounted:
        add(f"**{len(unaccounted)} port rows belong to no region** — those are real")
        add("divergences and the harness fails on them.")
    add("")
    add("## The access keys")
    add("")
    add("Windows keeps the mnemonic inside the label (`GetMenuString` hands back `\"Cu&t\"`,")
    add("which is why the reference needs `purgeMenuItemString`); the port displays the label")
    add("the way Windows displays it and carries the underline position out-of-band in")
    add("`NppMenuMnemonics.h`, generated from the same resource. The dump reports the position")
    add("each product *draws*, and the join compares it — so the access key is part of what")
    add(f"`parity` means: the {counts.get('parity', 0)} rows that reached parity each matched")
    add("its underlined letter, the live menu-bar titles and the `＋` / `✕` glyphs among them.")
    add("")
    add("## The default keys")
    add("")
    add("The menu is only half of the surface: the other half is what a person can press.")
    add("`Parameters.cpp`'s two hard-coded tables are the shipped defaults, and the port")
    add("copies both verbatim — `winKeyDefs` (one row per built-in menu command, the")
    add("accelerator table and the Shortcut Editor's *Main menu* tab) and `scintKeyDefs`")
    add("(the default map handed to Scintilla, that tab's twin). The copy is load-bearing in")
    add("a way a menu label is not: `shortcuts.xml` stores only the rows the user changed,")
    add("so the shipped defaults are part of the file format, and the editor's grid shows")
    add("the tables' own row order.")
    add("")
    k = key_stats()
    add("| table | rows | with a default key | rows the reference has disabled | agrees |")
    add("|---|---|---|---|---|")
    add(f"| `winKeyDefs` | {k['win_rows']} | {k['win_keyed']} | {k['win_disabled']} | "
        + ("yes" if k["win_same"] else "**no**") + " |")
    add(f"| `scintKeyDefs` | {k['sci_rows']} | {k['sci_keyed']} | {k['sci_disabled']} | "
        + ("yes" if k["sci_same"] else "**no**") + " |")
    add("")
    add("Row for row: same key, same command, same Ctrl/Alt/Shift triple, same display")
    add("name, same order" + (f", with {len(k['renamed'])} exception"
        + ("" if len(k["renamed"]) == 1 else "s") + ": "
        + "; ".join(r.split(": ", 1)[1].replace(" -> ", " becomes ")
                    for r in k["renamed"])
        + " — the display name is the one column that names the application, and the"
          " application is Textoryx (NppCore/include/NppProductName.h)"
        if k["renamed"] else "")
    + ". Every command id in them resolves to the same number in both")
    add(f"products ({k['n_ids']} distinct), and the {k['n_vk']} `VK_*` tokens the tables use")
    add("are Microsoft's `winuser.h` numbers in the port's transcription")
    add("(`WindowsVKCodes.h` + `keys.h`) — which is what lets a `shortcuts.xml` written by")
    add("either product mean the same keys in the other. The")
    add(f"{len(k['orphan'])} rows whose command the menu resource does not list all carry the")
    add("`specialName` column the struct's own comment prescribes for exactly that case")
    add("(`Parameters.cpp:93`): *Open containing folder in Explorer*, *Switch to previous")
    add("document*, the three project-panel switches. The")
    add(f"{k['win_disabled'] + k['sci_disabled']} commented rows inside the two tables are")
    add("disabled in both products and counted as a number, so a port that quietly")
    add("re-enabled one would fail the harness. The menu table's 13 are rows that carried no")
    add("key anyway — Undo, Redo, Delete, Select All, the three zoom rows, two tips and the")
    add("ISO-8859-10/11/16 encodings — which is why the port's Undo and Redo have no")
    add("accelerator of their own either. The Scintilla table's 6 are Ctrl+X, Ctrl+C and")
    add("Ctrl+V plus their Shift variants: the standard edit keys, which the reference")
    add("leaves to the system rather than intercepting.")
    add("")
    add("## Re-deriving")
    add("")
    add("```")
    add("./qa/phase78/run.sh                    # the whole sweep, sandboxed")
    add("```")
    add("")
    add("or by hand:")
    add("")
    add("```")
    add("NPP_QA_P78_MENU_DUMP=/tmp/p78/menu-tree.tsv NPP_QA_NO_DOCK=1 \\")
    add("  'build/Products/.../Textoryx' -settingsDir=/tmp/p78/cfg -nosession")
    add("python3 qa/phase78/checklist.py idmap      # the two id spaces are the same numbers")
    add("python3 qa/phase78/checklist.py ref        # the resource, parsed and resolved")
    add("python3 qa/phase78/checklist.py join       # every row, with its verdict")
    add("python3 qa/phase78/checklist.py shape      # every menu, in order")
    add("python3 qa/phase78/checklist.py tray       # the tray popup, its own spine")
    add("python3 qa/phase78/checklist.py keys       # the two default key tables, row for row")
    add("python3 qa/phase78/checklist.py report     # regenerates this file")
    add("```")
    add("")

    text = "\n".join(L) + ""
    path = os.path.join(PORT, "docs", "FEATURE_CHECKLIST.md")
    if os.environ.get("NPP_QA_P78_OUT"):
        path = os.path.join(os.environ["NPP_QA_P78_OUT"], "FEATURE_CHECKLIST.md")
        os.makedirs(os.environ["NPP_QA_P78_OUT"], exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(text)
    print(f"--- docs/FEATURE_CHECKLIST.md: {len(text.splitlines())} lines -> {path}")
    if os.environ.get("NPP_QA_P78_OUT"):
        committed = os.path.join(PORT, "docs", "FEATURE_CHECKLIST.md")
        if read(committed) != text:
            print("  FAIL\tthe committed document differs from what the data says — regenerate it")
            return 1
        print("  OK    \tthe committed document is exactly what the data says")
    return 0


# --------------------------------------------------------------------------
# the other half of the surface: the two hard-coded default key tables
# --------------------------------------------------------------------------

# The menu says what a person can click. Parameters.cpp's two tables say what they
# can press: winKeyDefs (one row per built-in menu command, the accelerator table
# and the Shortcut Editor's "Main menu" tab) and scintKeyDefs (the default map
# handed to Scintilla, that tab's twin). The port copies both verbatim, and the
# copy is load-bearing in a way a menu label is not: shortcuts.xml stores only the
# rows the user changed, so the shipped defaults are part of the file format, and
# the editor's grid displays the tables' own row order.
#
# This one is source-to-source on purpose. The port's own suite pins the row
# counts, the model initMenuKeys builds from them, and the live key handling; what
# only a comparison against the reference can show is whether each row's *contents*
# are still the reference's — which is what a shortcuts.xml written by either
# product needs.
REF_PARAMS = os.path.join(REF, "PowerEditor", "src", "Parameters.cpp")
PORT_KEYDEFS = os.path.join(PORT, "NppCore", "include", "NppShortcutDefs.h")
REF_KEYS = os.path.join(REF, "PowerEditor", "src", "keys.h")
PORT_KEYS = os.path.join(PORT, "NppCore", "include", "keys.h")
PORT_VKCODES = os.path.join(PORT, "NppCore", "include", "WindowsVKCodes.h")
REF_SCINTILLA_H = os.path.join(REF, "scintilla", "include", "Scintilla.h")
PORT_SCINTILLA_H = os.path.join(PORT, "Vendor", "scintilla", "include", "Scintilla.h")

# The reference's own disabled defaults: rows written as "//{...}" inside the
# tables. Neither product has them as rows, so they are compared as a count and not
# as content — a port that uncommented one would add an accelerator that is in no
# resource and in no document, and the count is where that would show up. The six
# Scintilla ones are Ctrl+X / Shift+Del, Ctrl+C / Ins and Ctrl+V / Shift+Ins
# (Parameters.cpp:540-545): the standard edit keys, which the reference leaves to
# the system rather than intercepting, and the port leaves to the system too.
KEYS_DISABLED = {"winKeyDefs": 13, "scintKeyDefs": 6}

# Microsoft's winuser.h values. The reference takes its VK_* codes from the SDK
# header, which is not in its tree, so the reference side of this cannot be parsed
# from source: these are the published numbers, and the port's transcription has to
# agree with them for every token the two tables actually use.
_WINUSER = {
    "VK_LBUTTON": 0x01, "VK_RBUTTON": 0x02, "VK_CANCEL": 0x03, "VK_MBUTTON": 0x04,
    "VK_XBUTTON1": 0x05, "VK_XBUTTON2": 0x06, "VK_BACK": 0x08, "VK_TAB": 0x09,
    "VK_CLEAR": 0x0C, "VK_RETURN": 0x0D, "VK_SHIFT": 0x10, "VK_CONTROL": 0x11,
    "VK_MENU": 0x12, "VK_PAUSE": 0x13, "VK_CAPITAL": 0x14, "VK_KANA": 0x15,
    "VK_JUNJA": 0x17, "VK_FINAL": 0x18, "VK_KANJI": 0x19, "VK_ESCAPE": 0x1B,
    "VK_CONVERT": 0x1C, "VK_NONCONVERT": 0x1D, "VK_ACCEPT": 0x1E, "VK_MODECHANGE": 0x1F,
    "VK_SPACE": 0x20, "VK_PRIOR": 0x21, "VK_NEXT": 0x22, "VK_END": 0x23, "VK_HOME": 0x24,
    "VK_LEFT": 0x25, "VK_UP": 0x26, "VK_RIGHT": 0x27, "VK_DOWN": 0x28,
    "VK_SELECT": 0x29, "VK_PRINT": 0x2A, "VK_EXECUTE": 0x2B, "VK_SNAPSHOT": 0x2C,
    "VK_INSERT": 0x2D, "VK_DELETE": 0x2E, "VK_HELP": 0x2F,
    "VK_LWIN": 0x5B, "VK_RWIN": 0x5C, "VK_APPS": 0x5D, "VK_SLEEP": 0x5F,
    "VK_MULTIPLY": 0x6A, "VK_ADD": 0x6B, "VK_SEPARATOR": 0x6C, "VK_SUBTRACT": 0x6D,
    "VK_DECIMAL": 0x6E, "VK_DIVIDE": 0x6F, "VK_NUMLOCK": 0x90, "VK_SCROLL": 0x91,
    "VK_LSHIFT": 0xA0, "VK_RSHIFT": 0xA1, "VK_LCONTROL": 0xA2, "VK_RCONTROL": 0xA3,
    "VK_LMENU": 0xA4, "VK_RMENU": 0xA5, "VK_BROWSER_BACK": 0xA6,
    "VK_BROWSER_FORWARD": 0xA7,
    "VK_OEM_1": 0xBA, "VK_OEM_PLUS": 0xBB, "VK_OEM_COMMA": 0xBC, "VK_OEM_MINUS": 0xBD,
    "VK_OEM_PERIOD": 0xBE, "VK_OEM_2": 0xBF, "VK_OEM_3": 0xC0, "VK_OEM_4": 0xDB,
    "VK_OEM_5": 0xDC, "VK_OEM_6": 0xDD, "VK_OEM_7": 0xDE, "VK_OEM_8": 0xDF,
}


def winuser_vk(token):
    """Microsoft's virtual-key code for a token, or None for a non-SDK one.

    VK_A..VK_Z and VK_0..VK_9 are ASCII-aligned in winuser.h, VK_F1..F24 run up from
    0x70 and VK_NUMPAD0..9 from 0x60; the rest are the table above. VK_NULL is
    Notepad++'s own (keys.h:24, 0x00, "this row has no key"), not a Windows code.
    """
    t = token.strip()
    if t in ("VK_NULL", "0"):
        return None
    if len(t) == 4 and t[3].isalpha():
        return ord(t[3])
    if len(t) == 4 and t[3].isdigit():
        return ord(t[3])
    if t.startswith("VK_F") and t[4:].isdigit():
        return 0x6F + int(t[4:])
    if t.startswith("VK_NUMPAD") and len(t) == 10 and t[9:].isdigit():
        return 0x60 + int(t[9:])
    return _WINUSER.get(t)


def split_fields(text):
    """A table row's inside, split on commas that are not inside a string literal.

    The names are quoted and hold spaces and punctuation ("Open containing folder in
    Command Prompt"), so a plain split on "," would read a comma inside a name as a
    field boundary and shift every field after it.
    """
    out, cur, quote = [], "", None
    for ch in text:
        if quote:
            cur += ch
            if ch == quote:
                quote = None
        elif ch in "\"'":
            quote = ch
            cur += ch
        elif ch == ",":
            out.append(cur.strip())
            cur = ""
        else:
            cur += ch
    if cur.strip():
        out.append(cur.strip())
    return out


def parse_key_table(path, decl):
    """One hard-coded key table as (rows, disabled rows), in source order.

    A row is a line that opens with "{" and closes on the same line; a line that
    opens with "//{" is one of the reference's disabled defaults, and a line that is
    only "{" is the array's own opening brace. The table ends at the first "};".
    Both products write their rows the same way, so one parser reads both sides —
    which is the point: the comparison is between two tables, not two styles.
    """
    lines = read(path).split("\n")
    start = next(i for i, l in enumerate(lines) if decl in l)
    rows, disabled = [], 0
    for line in lines[start + 1:]:
        s = line.strip()
        if s.startswith("};"):
            break
        if s.startswith("//"):
            if "{" in s:
                disabled += 1
            continue
        if not s.startswith("{") or not s.endswith(("}", "},")):
            continue
        rows.append(split_fields(s[1:s.rindex("}")]))
    return rows, disabled


def key_text(token):
    """The name columns: L"Switch to next document" / nullptr -> the text.

    The reference writes L"", the port "" (Tier-2: the port's Shortcut model stores
    UTF-8 char names, shortcut.h:179-180). The L is a difference in the source, not
    in the value.
    """
    t = token.strip()
    if t in ("nullptr", "NULL", ""):
        return ""
    if t.startswith("L\""):
        return t[2:-1]
    if t.startswith("\""):
        return t[1:-1]
    return t


def sci_ids():
    """SCI_* numbers from each tree's own Scintilla.h — the two vendored copies."""
    ref, _ = resolve(parse_defines(REF_SCINTILLA_H))
    port, _ = resolve(parse_defines(PORT_SCINTILLA_H))
    return ref, port


def vk_codes():
    """The port's VK_* table: keys.h (its port of the reference's keys.h) plus
    WindowsVKCodes.h (its port of winuser.h, which the reference gets from the SDK).

    Plain literals, so they are read as literals: `resolve()` above is built for the
    command-id space and its `(IDM_LANG + 42)` arithmetic, and its identifier scan
    reads the `x` of `0x08` as a name. Windows' own codes are never arithmetic.
    """
    codes = {}
    for path in (PORT_KEYS, PORT_VKCODES):
        for name, expr in parse_defines(path).items():
            if name.startswith("VK_"):
                try:
                    codes[name] = int(expr.strip(), 0)
                except ValueError:
                    pass
    return codes


def key_stats():
    """Both key tables, both products, compared once.

    The single implementation behind the `keys` mode and behind the generated
    document, so a number cannot be true in one and false in the other.
    """
    ref_win, ref_win_dis = parse_key_table(REF_PARAMS, "WinMenuKeyDefinition winKeyDefs[]")
    port_win, port_win_dis = parse_key_table(PORT_KEYDEFS, "WinMenuKeyDefinition winKeyDefs[]")
    ref_sci, ref_sci_dis = parse_key_table(REF_PARAMS, "ScintillaKeyDefinition scintKeyDefs[]")
    port_sci, port_sci_dis = parse_key_table(PORT_KEYDEFS, "ScintillaKeyDefinition scintKeyDefs[]")

    ref_idm, ref_bad, port_idm, port_bad, idcmd, _ = id_space()
    # The reference keeps three of these commands' ids in resource.h's IDCMD block,
    # not in menuCmdID.h (IDC_PREV_DOC, IDC_NEXT_DOC, IDC_EDIT_TOGGLEMACRORECORDING);
    # the port has no resource.h and moved that whole block into its menuCmdID.h,
    # which `idmap` proves agrees. So the reference's space is the two files joined.
    ref_cmds = dict(ref_idm)
    ref_cmds.update(idcmd)
    sci_ref, sci_port = sci_ids()
    codes = vk_codes()

    unresolved, differ = [], []

    def cmd_num(token):
        t = token.strip()
        if t in ("0", ""):
            return 0
        if t.startswith("SCI_"):
            return sci_ref.get(t, sci_port.get(t))
        v, w = ref_cmds.get(t), port_idm.get(t)
        if v is None or w is None:
            unresolved.append(t)
            return None
        if v != w:
            differ.append(t)
            return None
        return v

    mism = []
    renamed = []

    def compare(rows_ref, rows_port, kinds, label):
        if len(rows_ref) != len(rows_port):
            mism.append(f"{label}: {len(rows_ref)} rows in the reference, "
                        f"{len(rows_port)} in the port")
            return False
        n = len(mism)
        for i, (a, b) in enumerate(zip(rows_ref, rows_port)):
            if len(a) != len(b) or len(a) != len(kinds):
                mism.append(f"{label} row {i}: {len(a)} fields against {len(b)}")
                continue
            for j, kind in enumerate(kinds):
                if kind == "cmd":
                    if cmd_num(a[j]) != cmd_num(b[j]):
                        mism.append(f"{label} row {i}: {a[j]} vs {b[j]} are not the same command")
                elif kind == "text":
                    ra, rb = key_text(a[j]), key_text(b[j])
                    if ra != rb:
                        # The display name column is what the editor's Modify
                        # Shortcut grid shows for a row whose command has no menu
                        # item, so the one row here that names this application
                        # names Textoryx (NppShortcutDefs.h). Recorded rather than
                        # waved through — and only this column is allowed to move:
                        # the key, the command and the three modifiers still match.
                        if is_product_rename(ra, rb):
                            renamed.append(f"{label} row {i}: '{ra}' -> '{rb}'")
                        else:
                            mism.append(f"{label} row {i}: name '{ra}' vs '{rb}'")
                elif a[j].strip() != b[j].strip():
                    mism.append(f"{label} row {i} field {j + 1}: '{a[j].strip()}' vs "
                                f"'{b[j].strip()}'")
        return len(mism) == n

    # winKeyDefs: vKey, functionId, isCtrl, isAlt, isShift, specialName
    win_same = compare(ref_win, port_win, ["vk", "cmd", "flag", "flag", "flag", "text"],
                       "winKeyDefs") and ref_win_dis == KEYS_DISABLED["winKeyDefs"]
    # scintKeyDefs: name, sciCmd, isCtrl, isAlt, isShift, vKey, nppCmd
    sci_same = compare(ref_sci, port_sci, ["text", "cmd", "flag", "flag", "flag", "vk", "cmd"],
                       "scintKeyDefs") and ref_sci_dis == KEYS_DISABLED["scintKeyDefs"]

    tokens = sorted({r[0].strip() for r in ref_win} | {r[5].strip() for r in ref_sci})
    tokens = [t for t in tokens if t not in ("VK_NULL", "0")]
    vk_wrong = []
    for t in tokens:
        want, got = winuser_vk(t), codes.get(t)
        if want is None:
            vk_wrong.append(f"{t}: not a winuser.h code")
        elif got is None:
            vk_wrong.append(f"{t}: the port defines no such code")
        elif got != want:
            vk_wrong.append(f"{t}: port 0x{got:02X}, Microsoft 0x{want:02X}")

    # The two halves against each other: a key row whose command the menu resource
    # does not list. That is legal and the reference does it on purpose — the
    # specialName column exists exactly for it ("Used when no real menu name exists",
    # Parameters.cpp:93) — but it has to stay a small named set, because the ordinary
    # way for a command to lose its menu row is to be dropped by accident.
    menu_cmds = {r["id"] for r in parse_reference_menu()[0] if r["id"]}
    orphan = [(r[1].strip(), key_text(r[5])) for r in ref_win if r[1].strip() not in menu_cmds]

    return dict(
        ref_bad=ref_bad or port_bad,
        win_rows=len(ref_win), win_rows_port=len(port_win), win_same=win_same,
        win_disabled=ref_win_dis, win_disabled_port=port_win_dis,
        sci_rows=len(ref_sci), sci_rows_port=len(port_sci), sci_same=sci_same,
        sci_disabled=ref_sci_dis, sci_disabled_port=port_sci_dis,
        win_keyed=len([r for r in ref_win if r[0].strip() not in ("VK_NULL", "0")]),
        sci_keyed=len([r for r in ref_sci if r[5].strip() not in ("VK_NULL", "0")]),
        mismatches=mism, renamed=renamed,
        unresolved=sorted(set(unresolved)), differ=sorted(set(differ)),
        n_ids=len({t for r in ref_win + ref_sci for t in r
                   if t.startswith(("IDM_", "IDC_", "SCI_"))}),
        n_vk=len(tokens), vk_wrong=vk_wrong,
        orphan=[o for o in orphan], orphan_unnamed=[o for o in orphan if not o[1]],
    )


def cmd_keys():
    print("--- the default key tables: the shipped defaults are part of the file format")
    k = key_stats()
    bad = 0
    if k["ref_bad"]:
        print("  FAIL\tthe command-id space did not resolve")
        return 1
    for name, rows, port_rows, same, dis, dis_port, want in (
            ("winKeyDefs", k["win_rows"], k["win_rows_port"], k["win_same"],
             k["win_disabled"], k["win_disabled_port"], KEYS_DISABLED["winKeyDefs"]),
            ("scintKeyDefs", k["sci_rows"], k["sci_rows_port"], k["sci_same"],
             k["sci_disabled"], k["sci_disabled_port"], KEYS_DISABLED["scintKeyDefs"])):
        if dis != want or dis_port != want:
            print(f"  FAIL\t{name}: {dis} disabled rows in the reference, {dis_port} in the "
                  f"port, expected {want} in both — a row that is commented out in the "
                  f"reference is not an accelerator in either product")
            bad += 1
        if rows != port_rows:
            print(f"  FAIL\t{name}: {rows} rows in the reference, {port_rows} in the port")
            bad += 1
    if k["mismatches"]:
        print(f"  FAIL\t{len(k['mismatches'])} row(s) differ between the two products' tables")
        for m in k["mismatches"][:10]:
            print(f"        {m}")
        bad += 1
    else:
        print(f"  OK   \twinKeyDefs: all {k['win_rows']} rows agree — same key, same command, "
              f"same Ctrl/Alt/Shift, same display name, in the same order")
        print(f"  OK   \tscintKeyDefs: all {k['sci_rows']} rows agree — same Scintilla "
              f"function, same key, same modifiers, same Notepad++ command")
    for r in k["renamed"]:
        print(f"  note \t{r} — the display name names the application, and this "
              f"application is {PORT_PRODUCT} (NppProductName.h)")
    if k["unresolved"] or k["differ"]:
        print(f"  FAIL\t{len(k['unresolved'])} id(s) the other product does not have, "
              f"{len(k['differ'])} with different numbers: "
              f"{k['unresolved'][:6]} {k['differ'][:6]}")
        bad += 1
    else:
        print(f"  ids  \tevery command id in both tables resolves in both products to the "
              f"same number ({k['n_ids']} distinct)")
    print(f"  keys  \t{k['win_keyed']} of {k['win_rows']} menu rows carry a default key; "
          f"{k['sci_keyed']} of {k['sci_rows']} Scintilla rows")
    if k["vk_wrong"]:
        print(f"  FAIL\tVK_*: {k['vk_wrong'][:4]}")
        bad += 1
    else:
        print(f"  vk   \t{k['n_vk']} distinct VK_* tokens used; the port's WindowsVKCodes.h "
              f"+ keys.h give Microsoft's winuser.h numbers for every one")
    if k["orphan_unnamed"]:
        print(f"  FAIL\t{len(k['orphan_unnamed'])} key row(s) name a command the menu resource "
              f"does not list and carry no specialName to explain it: "
              f"{[o[0] for o in k['orphan_unnamed']][:4]}")
        bad += 1
    if k["orphan"]:
        print(f"  spine \t{len(k['orphan'])} of {k['win_rows']} key rows name a command the "
              f"menu resource does not list; all carry the specialName the struct's own "
              f"comment prescribes (Parameters.cpp:93): "
              + ", ".join(o[0] for o in k["orphan"][:7])
              + (" ..." if len(k["orphan"]) > 7 else ""))
    return 1 if bad else 0


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "ref"
    return {"idmap": cmd_idmap, "ref": cmd_ref, "join": cmd_join, "needs": cmd_needs,
            "tray": cmd_tray, "shape": cmd_shape, "keys": cmd_keys,
            "checklist": cmd_checklist,
            "stale": cmd_stale, "report": cmd_report}.get(mode, cmd_ref)()


if __name__ == "__main__":
    sys.exit(main())
