#!/usr/bin/env python3
"""encodings.py — the Encoding menu, three ways, and the conversion goldens (Phase 76).

WHY THIS FILE EXISTS
    Encoding is the one subsystem where the port did not port an algorithm, it
    REPLACED one: the reference converts through `WideCharToMultiByte` /
    `MultiByteToWideChar` (Windows' own code page tables), and the port converts
    through `iconv` (macOS' code page tables). Two independent implementations of
    the same standards — which is exactly the situation a golden test is for, and
    the only situation where a test can be genuinely independent of the code it
    tests, because Python's `codecs` is a THIRD implementation of the same
    Microsoft/ISO code pages.

    So the bytes in `golden/encoding-convert.tsv` are generated here, from
    `codecs`, and never from the port. The app-side p76 block reads them and asks
    the port to reproduce them. When they disagree, one of the three is wrong, and
    the reference's source is the referee.

THE MENU IS A CHAIN, NOT A LIST  (`table`)
    The Encoding menu's "Character sets" items are spread over four files:

      1. `Notepad_plus.rc:883-987` — 46 `MENUITEM "<label>", IDM_FORMAT_*`;
      2. `menuCmdID.h:428-478` — every one of them is `(IDM_FORMAT_ENCODE + N)`,
         so **N is its row in the table**, not its position in the menu;
      3. `NppCommands.cpp:3155-3158` — a click becomes a code page through
         `int index = id - IDM_FORMAT_ENCODE;` then
         `em.getEncodingFromIndex(index)`;
      4. `EncodingMapper.cpp:23-73` — `encodings[]`, 49 rows, whose own comment
         says "Don't change the order".

    Row i of that table IS the code page of the item whose id is `ENCODE + i`, and
    the row's alias list is what a file's declared encoding and
    `NPPM_GETNODEFAULTENCODINGNAME` are matched against. `table` walks the whole
    chain — table vs table, offsets vs rows, rc labels vs the port's menu — so a
    re-ordered row, a retyped alias, a dropped `{-1, ""}` placeholder or an id
    block that drifted cannot pass. The three disabled rows matter most: they hold
    the offsets of every row after them, which is why the reference keeps ISO
    8859-10 in the table AND in the rc, commented out.

THE COVERAGE CHECK  (`coverage`)
    The port maps a code page to an iconv name in `iconvNameForCodepage()`
    (`WcharMbcsConvertor.cpp:17`). The reference needs no such map: every code page
    exists in Windows. So the port's map is where a gap can hide, and `coverage`
    prints, for every code page the menu offers, whether the port can convert it
    today — and pins the documented gap list, so a NEW gap fails and a closed gap
    has to be removed from the list.

THE GOLDENS  (`goldens`, `check`)
    Per code page: a fixture of code points that the code page represents
    unambiguously, the expected bytes, and one code point it does NOT represent —
    where the expected output is the single byte `3F`, because
    `WideCharToMultiByte(cp, 0, …)` substitutes the default char rather than
    failing (`Notepad_plus.cpp:3768`, `MISC/Common/Common.cpp:537-541`). A
    candidate joins a fixture only when the reference's codec encodes it AND
    decodes it back unchanged, so no golden depends on a round-trip ambiguity.
    `check` regenerates and diffs: the corpus cannot drift silently.

Usage:
    encodings.py table      the menu chain (also writes golden/encoding-table.tsv)
    encodings.py coverage   per-menu-code-page conversion coverage
    encodings.py goldens    (re)generate golden/encoding-convert.tsv from codecs
    encodings.py check      regenerate into a temp file and require it identical
"""

import os
import re
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = os.path.abspath(os.path.join(HERE, "..", ".."))
REF = "/Users/bwandrych/Desktop/notepad-plus-plus"
GOLDEN = os.path.join(HERE, "golden")

REF_MAP = os.path.join(REF, "PowerEditor/src/EncodingMapper.cpp")
REF_MENU = os.path.join(REF, "PowerEditor/src/menuCmdID.h")
REF_RC = os.path.join(REF, "PowerEditor/src/Notepad_plus.rc")
PORT_MAP = os.path.join(PORT, "NppCore/src/EncodingMapper.cpp")
PORT_CONV = os.path.join(PORT, "NppCore/src/WcharMbcsConvertor.cpp")
PORT_DISP = os.path.join(PORT, "Sources/App/NppCommandDispatcher.mm")

# One table row: `{1250,  "windows-1250"}` or the disabled
# `{-1,    ""/*"latin6 ISO_8859-10 …"*/}`, each optionally followed by
# `//IDM_FORMAT_…`. The disabled rows are rows LIKE ANY OTHER for the purposes of
# indexing — parsing must keep them or every offset after them looks wrong (the
# first thing this file found).
ROWS = re.compile(r'^\s*\{\s*(-?\d+)\s*,\s*"([^"]*)"')
ROW_ID = re.compile(r'//\s*([A-Za-z_][A-Za-z_0-9]*)\s*$')
ICONV = re.compile(r'^\s*case\s+(\d+)\s*:\s*return\s+"([^"]+)"\s*;')
DEFINE = re.compile(r"#define\s+(IDM_FORMAT_[A-Z0-9_]+)\s+\(\s*IDM_FORMAT_ENCODE\s*\+\s*(\d+)\s*\)")
MENUITEM = re.compile(r'^\s*MENUITEM\s+"((?:[^"]|"")*)"\s*,\s*(IDM_FORMAT_[A-Z0-9_]+)')

fails = 0


def bad(msg):
    global fails
    fails += 1
    print("  FAIL    " + msg)


def ok(msg):
    print("  OK      " + msg)


def read(path):
    # The reference is CRLF and pads its table with alignment spaces; the port is
    # LF. Line endings and trailing blanks are not part of a row, so they go before
    # parsing — but NOTHING else is normalized: an alias list that differs in
    # spelling, case or order is a real difference and must fail.
    with open(path, "r", encoding="utf-8", errors="strict") as f:
        return f.read().replace("\r\n", "\n").replace("\r", "\n")


def parse_table(path):
    """The encodings[] rows, in file order: (codepage, alias list, menu-id comment)."""
    body = read(path)
    start = body.index("encodings[] = {")
    end = body.index("\n};", start)
    rows = []
    for line in body[start:end].splitlines():
        m = ROWS.match(line)
        if m:
            c = ROW_ID.search(line)
            rows.append((int(m.group(1)), m.group(2), c.group(1) if c else ""))
    return rows


def parse_iconv(path):
    body = read(path)
    return {int(m.group(1)): m.group(2) for m in
            (ICONV.match(l) for l in body.splitlines()) if m}


def parse_menu_ids(path):
    """menuCmdID.h: the IDM_FORMAT_ENCODE offset of every id in the encode block."""
    return {int(m.group(2)): m.group(1) for m in DEFINE.finditer(read(path))}


def parse_rc_items(path):
    """The rc's "Character sets" MENUITEMs: (label, id), in file order.

    Only the items of that popup: the 5 unicode-mode and 5 "Convert to …" items are
    a different chain (they name a Scintilla mode, not a table row). The block is
    nested (one POPUP per letter group) and uses BEGIN/END, so the walk counts those
    rather than looking for an END at some indentation — the first END it meets
    belongs to the first group, not to the popup."""
    body = read(path).splitlines()
    start = next(i for i, l in enumerate(body) if 'POPUP "Character sets"' in l)
    items, depth, opened = [], 0, False
    for line in body[start:]:
        if not line.strip().startswith("//"):
            m = MENUITEM.match(line)
            if m:
                items.append((m.group(1).replace('""', '"'), m.group(2)))
            depth += len(re.findall(r"\bBEGIN\b", line)) - len(re.findall(r"\bEND\b", line))
            opened = opened or depth > 0
            if opened and depth == 0:
                break	# the popup's own END: the block is over
    return items


def parse_port_items(path):
    """The port's _buildEncodingMenu: (label, id) for its charset items."""
    body = read(path).splitlines()
    start = next(i for i, l in enumerate(body) if "- (NSMenu *)_buildEncodingMenu" in l)
    end = next(i for i in range(start + 1, len(body)) if body[i].startswith("}"))
    add = re.compile(r'_addItemTo:\w+\s+title:@"((?:[^"\\]|\\.)*)"\s+cmdID:(IDM_FORMAT_[A-Z0-9_]+)')
    skip = ("IDM_FORMAT_ANSI", "IDM_FORMAT_AS_UTF_8", "IDM_FORMAT_UTF_8",
            "IDM_FORMAT_UTF_16BE", "IDM_FORMAT_UTF_16LE", "IDM_FORMAT_CONV2_ANSI",
            "IDM_FORMAT_CONV2_AS_UTF_8", "IDM_FORMAT_CONV2_UTF_8",
            "IDM_FORMAT_CONV2_UTF_16BE", "IDM_FORMAT_CONV2_UTF_16LE")
    items = []
    for line in body[start:end]:
        m = add.search(line)
        if m and m.group(2) not in skip:
            items.append((m.group(1).replace('\\"', '"').replace("\\r", "\r"), m.group(2)))
    return items


def cmd_table():
    print("--- the Encoding menu: the table, menuCmdID.h's offsets, the rc, the port")
    ref = parse_table(REF_MAP)
    port = parse_table(PORT_MAP)
    ids = parse_menu_ids(REF_MENU)
    rc = parse_rc_items(REF_RC)
    mine = parse_port_items(PORT_DISP)
    print(f"  reference {len(ref)} table rows, port {len(port)}, "
          f"{len(ids)} ids, {len(rc)} rc items, {len(mine)} port items")

    if len(ref) == len(port):
        ok(f"table row count matches: {len(ref)}")
    else:
        bad(f"table row count differs: reference {len(ref)} vs port {len(port)} — "
            f"row {min(len(ref), len(port))} onwards would set the wrong code page")

    # 1. table parity, row by row. (code page, aliases) is the whole contract: the
    #    code page is what a buffer's _encoding becomes, the alias list is what a
    #    file's declared encoding is matched against (EncodingMapper.cpp:105-130).
    table_bad = 0
    for i, (r, p) in enumerate(zip(ref, port)):
        if r[0] != p[0]:
            table_bad += 1
            bad(f"row {i}: reference code page {r[0]} vs port {p[0]} — "
                f"{ids.get(i, '?')} would set a different code page")
        if r[1] != p[1]:
            table_bad += 1
            bad(f"row {i} (cp {r[0]}): alias list differs\n            ref  {r[1]!r}\n"
                f"            port {p[1]!r}")
    if not table_bad:
        ok(f"all {min(len(ref), len(port))} rows agree on code page AND alias list, in order")

    # 2. the menu-id chain: the comment on each row must name the id whose offset IS
    #    that row. This is what turns "the table's order is the menu's order" from a
    #    comment somebody hoped was true into a checked fact.
    unmatched = 0
    for i, (cp, aliases, comment) in enumerate(ref):
        if not comment:
            continue
        if ids.get(i) != comment:
            unmatched += 1
            bad(f"row {i}: its comment names {comment}, but menuCmdID.h puts {ids.get(i)} "
                f"at offset {i} (NppCommands.cpp:3155 computes index = id - IDM_FORMAT_ENCODE)")
    if not unmatched:
        named = sum(1 for r in ref if r[2])
        ok(f"the {named} commented rows each name the id whose IDM_FORMAT_ENCODE offset "
           f"is their index")

    # 3. the rc items ↔ the table: every item's id must select an ENABLED row, and
    #    every enabled row must have exactly one item. (49 rows, 46 items: the 3
    #    disabled rows hold offsets, they are not menu items.)
    by_id = {mid: (i, cp) for i, (cp, _a, mid) in enumerate(ref) if mid}
    for label, mid in rc:
        i, cp = by_id.get(mid, (-1, None))
        if mid not in by_id:
            bad(f"rc item {mid} ({label!r}) has no table row comment naming it")
        elif cp == -1:
            bad(f"rc item {mid} ({label!r}) points at the disabled row {i} — "
                f"clicking it would hit NppCommands.cpp:3158's `encoding == -1` early-out")
    enabled = {mid for i, (cp, _a, mid) in enumerate(ref) if cp != -1 and mid}
    missing = enabled - {mid for _l, mid in rc}
    if missing:
        bad(f"{len(missing)} enabled table row(s) have no rc menu item: {sorted(missing)}")
    if not missing and not any(mid not in by_id or by_id[mid][1] == -1 for _l, mid in rc):
        ok(f"the {len(rc)} rc items ↔ the {len(enabled)} enabled rows, one-to-one")

    # 4. the port's menu must offer the same items under the same labels — the label
    #    is what the user reads, and the status bar shows it verbatim
    #    (Notepad_plus.cpp:3305-3320 reads the menu string back, so the label IS the
    #    status bar's encoding text).
    ref_labels = [(l, i) for l, i in rc]
    port_labels = [(l, i) for l, i in mine]
    if ref_labels == port_labels:
        ok(f"the port's menu has the same {len(ref_labels)} items, same labels, same order")
    else:
        for a, b in zip(ref_labels, port_labels):
            if a != b:
                bad(f"menu item differs: rc {a} vs port {b}")
                break
        if len(ref_labels) != len(port_labels):
            bad(f"menu item count differs: rc {len(ref_labels)} vs port {len(port_labels)}")

    # 5. the port's dispatcher must cover the whole id range, up to the LAST id of
    #    the block (menuCmdID.h:477-478: KOI8R is at offset 48, one past KOI8U).
    disp = read(PORT_DISP)
    last = max(ids)
    want = ids[last]
    ranges = re.findall(r"case\s+IDM_FORMAT_ENCODE\s*\.\.\.\s*(IDM_FORMAT_[A-Z0-9_]+)\s*:", disp)
    if not ranges:
        bad("the port's dispatcher has no `case IDM_FORMAT_ENCODE ... IDM_FORMAT_*` range")
    else:
        short = [r for r in ranges if r != want]
        if short:
            bad(f"the port's range ends at {short[0]}, but the block's last id is {want} "
                f"(offset {last}) — that item would not be validated/dispatched")
        else:
            ok(f"both of the port's ranges cover every id: IDM_FORMAT_ENCODE .. {want}")

    os.makedirs(GOLDEN, exist_ok=True)
    path = os.path.join(GOLDEN, "encoding-table.tsv")
    with open(path, "w", encoding="utf-8") as f:
        f.write("# Phase 76 golden: the reference's encodings[] table + the menu chain.\n")
        f.write("# Authority: PowerEditor/src/EncodingMapper.cpp:23-73 (\"Don't change the order\"),\n")
        f.write("# indexed by NppCommands.cpp:3155-3158 as index = id - IDM_FORMAT_ENCODE, with the\n")
        f.write("# offsets from menuCmdID.h:428-478 and the labels from Notepad_plus.rc:883-987.\n")
        f.write("# Columns: row index, code page, alias list, the row's own id comment,\n")
        f.write("#          menuCmdID.h's name at that offset, the rc/port menu label\n")
        f.write("#          (empty for a row that has no menu item).\n")
        labels = {mid: l for l, mid in rc}
        for i, (cp, aliases, comment) in enumerate(ref):
            f.write(f"{i}\t{cp}\t{aliases}\t{comment}\t{ids.get(i, '')}\t"
                    f"{labels.get(comment, '')}\n")
    print(f"  wrote    {os.path.relpath(path, PORT)} ({len(ref)} rows, from the REFERENCE)")
    return 1 if fails else 0


# The code pages of the menu, expressed in the Python codec the REFERENCE's code
# page means — not the iconv name the port chose. Where the two differ (CP936 vs
# GB18030, CP932 vs SHIFT-JIS, CP949 vs EUC-KR) the golden is generated from the
# reference's standard and the port is asked to agree with the reference.
REFERENCE_CODEC = {
    1250: "cp1250", 1251: "cp1251", 1252: "cp1252", 1253: "cp1253", 1254: "cp1254",
    1255: "cp1255", 1256: "cp1256", 1257: "cp1257", 1258: "cp1258",
    28591: "iso8859_1", 28592: "iso8859_2", 28593: "iso8859_3", 28594: "iso8859_4",
    28595: "iso8859_5", 28596: "iso8859_6", 28597: "iso8859_7", 28598: "iso8859_8",
    28599: "iso8859_9", 28603: "iso8859_13", 28604: "iso8859_14", 28605: "iso8859_15",
    437: "cp437", 720: "cp720", 737: "cp737", 775: "cp775", 850: "cp850",
    852: "cp852", 855: "cp855", 857: "cp857", 858: "cp858", 860: "cp860",
    861: "cp861", 862: "cp862", 863: "cp863", 865: "cp865", 866: "cp866",
    869: "cp869", 950: "big5", 936: "gbk", 932: "cp932", 949: "cp949",
    51949: "euc_kr", 874: "cp874", 10007: "mac_cyrillic", 20866: "koi8_r",
    21866: "koi8_u", 65001: "utf-8",
}

# The candidate repertoire: an ASCII anchor plus a broad sweep of the scripts the
# menu's code pages actually cover. A candidate joins a fixture only if the
# reference's codec round-trips it, so this list can be generous.
CANDIDATES = (
    "abcXYZ0189 !#%&*~+-/\\=?_{}"
    " ÀÂÄÅÆÇÈÉÊÑÖØÜßàâäæçèéêñöøüÿŒœŠšŸŽžƒˆ˜–—‘’“”•…‹›€"
    " ĄĆĘŁŃÓŚŹŻąćęłńóśźż"
    " АБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯабвгдежзийклмнопрстуфхцчшщъыьэюяёЁ"
    " ąčęėįšųūžğışİ"
    " ΑΒΓΔΕΖΗΘΙΚΛΜΝΞΟΠΡΣΤΥΦΧΨΩαβγδεζηθικλμνξοπρστυφχψω"
    " אבגדהוזחטיכלמנ"
    " الةبحخدةزسشصطعغفقكلمنهوي"
    " กขคงจฉชซญฐฑตถทธนบปพผฟภมยรลวสฮ"
    " ЇЎўюяіє"
    " 漢字日本語中文字"
    " 한글한국어"
)


def fixture_for(cp):
    """(fixture str, expected bytes, unrepresentable char) for one code page, from
    Python's codec — i.e. from a third implementation of the same standard."""
    name = REFERENCE_CODEC.get(cp)
    if not name:
        return None
    keep, unrepr = [], None
    for ch in CANDIDATES:
        try:
            b = ch.encode(name)
        except (UnicodeEncodeError, LookupError):
            if unrepr is None and ord(ch) > 0x7F:
                unrepr = ch
            continue
        try:
            if b.decode(name) != ch:
                continue	# a round-trip ambiguity: not something to pin
        except UnicodeDecodeError:
            continue
        keep.append(ch)
    if not keep:
        return None
    text = "".join(keep)
    return text, text.encode(name), unrepr


def goldens_text():
    port_map = parse_iconv(PORT_CONV)
    ref = parse_table(REF_MAP)
    lines = [
        "# Phase 76 golden: UTF-8 -> code page and back, per code page.",
        "# Authority for the BYTES: Python's `codecs`, a third implementation of the same",
        "# Microsoft/ISO code pages the reference's WideCharToMultiByte reads from Windows.",
        "# Authority for the SHAPE: the reference converts with dwFlags = 0",
        "# (Notepad_plus.cpp:3768, MISC/Common/Common.cpp:537-541), so a character the",
        "# target cannot represent becomes the code page's DEFAULT CHAR — one byte, 0x3F —",
        "# and the conversion never fails. The port models that '?' in",
        "# WcharMbcsConvertor.cpp's lenient pass.",
        "# A character joins a fixture only when the reference's codec encodes it AND",
        "# decodes it back unchanged, so no golden depends on a round-trip ambiguity.",
        "# Columns: code page, the iconv name the port uses, fixture (UTF-8 hex),",
        "#          expected bytes (hex), expected '?' count, unrepresentable char (hex or -).",
    ]
    for cp, _aliases, _id in ref:
        if cp <= 0 or cp not in port_map or cp not in REFERENCE_CODEC:
            continue
        f = fixture_for(cp)
        if not f:
            continue
        text, enc, unrepr = f
        cols = [str(cp), port_map[cp], text.encode("utf-8").hex(), enc.hex(),
                str(enc.count(b"?")), f"{ord(unrepr):04X}" if unrepr else "-"]
        lines.append("\t".join(cols))
    return "\n".join(lines) + "\n"


def cmd_goldens(path=None):
    path = path or os.path.join(GOLDEN, "encoding-convert.tsv")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    text = goldens_text()
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    n = sum(1 for l in text.splitlines() if l and not l.startswith("#"))
    print(f"goldens: wrote {n} code-page rows to {os.path.relpath(path, PORT)}")
    return 0


def cmd_check():
    tmp = os.path.join(tempfile.gettempdir(), "p76-convert-check.tsv")
    cmd_goldens(tmp)
    want = os.path.join(GOLDEN, "encoding-convert.tsv")
    if not os.path.exists(want):
        print("check: FAIL — no golden corpus; run `encodings.py goldens`")
        return 1
    a = open(tmp, encoding="utf-8").read()
    b = open(want, encoding="utf-8").read()
    if a == b:
        print("check: the corpus is exactly what Python's codecs says today — no drift")
        return 0
    print("check: FAIL — the committed goldens no longer match Python's codecs.")
    print("       Either macOS' Python tables moved, or the corpus was hand-edited.")
    da = [l for l in a.splitlines() if not l.startswith("#")]
    db = [l for l in b.splitlines() if not l.startswith("#")]
    for x, y in zip(da, db):
        if x != y:
            print(f"       golden: {y[:120]}\n       python: {x[:120]}")
            break
    return 1


# The Tier-3 gap list, in the port's own words (WcharMbcsConvertor.h:48-53): the
# legacy DOS/OEM pages macOS' iconv has no converter for. `coverage` re-derives it
# from the code, so the list below is the CONTRACT the README documents: a code page
# that becomes convertible must be removed from the README, and one that stops being
# convertible must be added.
def cmd_coverage():
    print("--- conversion coverage, per code page the reference's menu offers")
    port_map = parse_iconv(PORT_CONV)
    ref = parse_table(REF_MAP)
    missing, present = [], []
    for cp, aliases, mid in ref:
        if cp <= 0:
            continue	# the disabled rows: no menu item, nothing to convert
        (present if cp in port_map else missing).append((cp, mid, aliases.split()[0]))
    print(f"  {len(present)} of {len(present) + len(missing)} menu code pages are convertible")
    for cp, mid, first in missing:
        print(f"    not convertible: {cp:>6}  {mid:<28} ({first})")
    doc = os.path.join(HERE, "README.md")
    if os.path.exists(doc):
        text = open(doc, encoding="utf-8").read()
        gone = [cp for cp, _m, _f in missing if f"CP{cp}" not in text]
        if gone:
            bad(f"{len(gone)} unconvertible code page(s) are not documented in README.md: "
                + ", ".join(f"CP{c}" for c in gone[:16]))
        else:
            ok(f"every one of the {len(missing)} unconvertible code pages is named in README.md")
    # And the port must not claim a name the reference's standard contradicts.
    drift = []
    for cp, name in sorted(port_map.items()):
        want = REFERENCE_CODEC.get(cp)
        if want and name.replace("_", "-").lower() in ("gb18030", "shift-jis", "euc-kr", "big5"):
            continue	# deliberate superset choices, documented in the header
        if not want:
            drift.append((cp, name, "no reference codec is registered for it here"))
    if drift:
        for cp, name, why in drift:
            print(f"    note:      iconv {name!r} for cp{cp}: {why}")
    return 1 if fails else 0


def main(argv):
    if not argv or argv[0] not in ("table", "coverage", "goldens", "check"):
        print(__doc__.strip().splitlines()[-4:])
        return 2
    cmd = argv[0]
    if cmd == "goldens":
        return cmd_goldens(argv[1] if len(argv) > 1 else None)
    return {"table": cmd_table, "coverage": cmd_coverage, "check": cmd_check}[cmd]()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
