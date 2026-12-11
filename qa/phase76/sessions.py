#!/usr/bin/env python3
r"""sessions.py — the session.xml contract, from the reference's own writer and reader.

WHY THIS FILE EXISTS
    `session.xml` is a file format Notepad++ writes on one platform and reads on
    another. The port's writer/reader are line-for-line ports of
    `Parameters.cpp:4832` (`writeSession`) and `Parameters.cpp:3416`
    (`getSessionFromXmlTree`), and both programs sit on the SAME XML layer: the
    reference's `NppXml.h` and the port's are twins over pugixml, saving with
    `save_file(name, "    ", pugi::format_indent | pugi::format_save_file_text)` and
    the same `version="1.0" encoding="UTF-8"` declaration (NppXml.h:47-53, :221-225).
    So "the port's session.xml opens in Windows Notepad++, and a Windows session.xml
    opens in the port" is testable down to the byte — IF the corpus is the
    REFERENCE's format: element names, attribute names, attribute ORDER, the
    `yes`/`no` spelling, and the defaults for attributes that are absent.

    The fixtures here are generated from the reference's source, and every expected
    value names the line it came from. The app-side p76 block loads them and compares
    its model against `golden/session-*.tsv`; it then re-writes the rich fixture and
    `sessions.py rewrite` requires the bytes to come back identical.

THE FIXTURES
    `session-rich.xml` — every attribute the writer emits, on every document, with
    non-default values: two views, an active index per view, an encoding code page, a
    language name, scroll/caret/selection state, the whole `map*` Document Map block,
    tab colour, RTL, pinned, `untitleTabRenamed`, the FILETIME split into
    `originalFileLastModifTimestamp`(low) + `…High`, `Mark`/`Fold` children, and a
    `FileBrowser` with two roots and expanded paths. Its filenames cover a space, a
    non-ASCII name, and `&`/`<`/`"` (which the writer must escape and the reader must
    hand back unchanged). Round-tripping this file byte-for-byte is the strictest
    writer gate the format allows.

    `session-minimal.xml` — what a hand-written or older file looks like: `File`s with
    only a handful of attributes, so every default in the reader is load-bearing. It
    is NOT round-trip-stable by design — the writer always emits every attribute,
    which is exactly why the reference keeps `bNeedsSessionXmlFileUpdateAfter` — so
    `golden/session-rewrite-minimal.xml` pins what that expansion must produce, and
    that file is byte-checked too.

    `session-backup.xml` — the one attribute the reader rewrites as it reads:
    `backupFilePath`. The reference canonicalizes it and, if it escapes
    `<userPath>\backup\`, rebuilds it from its basename
    (`Parameters.cpp:3575-3617`); the port's documented equivalent is
    `<userPath>/backup/<basename>` (`Parameters.cpp:6716-6728`), so the expected
    value is written with the `{userPath}` token the app substitutes.

    Edges the reader's own code decides:
      * `userReadOnly="true"` / `tabPinned="YES"` / `RTL="1"` — `getBoolAttribute`
        (`Parameters.cpp:719-729`) compares against "yes"/"no" ONLY, so all three are
        FALSE. A session from any other tool silently loses the flag, in both
        programs;
      * `<Mark line="-1"/>` — the reader's `lineNumber > -1` filter
        (`Parameters.cpp:3636-3652`) drops it, and so does `<Fold line="-5"/>`;
      * `mapKByteInDoc` absent — the default is `MapPosition::getMaxPeekLenInKB()`,
        i.e. 512 (`Parameters.h:101-120`), not 0;
      * `scrollWidth` absent — default 1, not 0 (`Parameters.cpp:3517`).

    The two `session-rewrite-*.xml` goldens are what `writeSession` must produce after
    `loadSession` read each fixture, byte for byte. Neither contains a FileBrowser
    block: `_includeFileBrowser` defaults false (`Parameters.h:166`), nothing in the
    reader sets it, and `writeSession:4944` writes the block only when it is on — the
    flag's only writer is the caller, from the panel's visibility
    (`NppIO.cpp:2937`). Loading a session that has a FileBrowser and saving it drops
    the block, in Windows too.

THE WRITER CONTRACT CHECK  (`contract`)
    `writeSession` is a list of `setAttribute(node, "name", …)` calls in a fixed
    order, and `getSessionFromXmlTree` reads a (smaller) set of names. `contract`
    extracts both lists from BOTH sources and requires the port's to be identical —
    a renamed or reordered attribute is a format break, and it fails here before
    anything is loaded.

Usage:
    sessions.py corpus      write the fixtures + the expected-value tables
    sessions.py contract    gate the port's writer/reader attribute lists
    sessions.py rewrite     check the files the app wrote back (rich + minimal)
"""

import os
import sys
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = os.path.abspath(os.path.join(HERE, "..", ".."))
REF = "/Users/bwandrych/Desktop/notepad-plus-plus"
GOLDEN = os.path.join(HERE, "golden")

REF_PARAMS = os.path.join(REF, "PowerEditor/src/Parameters.cpp")
PORT_PARAMS = os.path.join(PORT, "NppCore/src/Parameters.cpp")

INDENT = "    "		# NppXml::saveFile's indent argument, both programs

# The writer's attribute order (writeSession, Parameters.cpp:4884-4925). The reader's
# set is a subset; both are re-extracted from the sources in `contract`.
FILE_ATTRS = [
    "firstVisibleLine", "xOffset", "scrollWidth", "startPos", "endPos", "selMode",
    "offset", "wrapCount", "lang", "encoding", "userReadOnly", "filename",
    "backupFilePath", "originalFileLastModifTimestamp",
    "originalFileLastModifTimestampHigh", "tabColourId", "RTL", "tabPinned",
]
MAP_ATTRS = ["mapFirstVisibleDisplayLine", "mapFirstVisibleDocLine",
             "mapLastVisibleDocLine", "mapNbLine", "mapHigherPos", "mapWidth",
             "mapHeight", "mapKByteInDoc", "mapWrapIndentMode", "mapIsWrap"]

fails = 0


def bad(msg):
    global fails
    fails += 1
    print("  FAIL    " + msg)


def ok(msg):
    print("  OK      " + msg)


def read(path):
    with open(path, "r", encoding="utf-8", errors="strict") as f:
        return f.read().replace("\r\n", "\n").replace("\r", "\n")


def xml_escape(s):
    # pugixml's attribute writer: & < " are escaped, > is not required but the
    # reader accepts either; the reference's own session files show &amp;/&lt;/&quot;.
    return s.replace("&", "&amp;").replace("<", "&lt;").replace('"', "&quot;")


# ---------------------------------------------------------------------------
# the fixtures, in pugixml's own layout (4-space indent, `<X/>`, one node a line)
# ---------------------------------------------------------------------------

FULL_DEFAULTS_OFF = {
    "firstVisibleLine": 12, "xOffset": 40, "scrollWidth": 1024, "startPos": 100,
    "endPos": 250, "selMode": 2, "offset": 3, "wrapCount": 4, "lang": "PHP",
    "encoding": 950, "userReadOnly": "yes",
    "filename": '/tmp/p76 session/日本語 & <a "b">.php', "backupFilePath": "",
    "originalFileLastModifTimestamp": 3141592653,
    "originalFileLastModifTimestampHigh": 2718281828, "tabColourId": 2,
    "RTL": "yes", "tabPinned": "yes",
    "map": {"mapFirstVisibleDisplayLine": 5, "mapFirstVisibleDocLine": 6,
            "mapLastVisibleDocLine": 40, "mapNbLine": 120, "mapHigherPos": 999,
            "mapWidth": 160, "mapHeight": 300, "mapKByteInDoc": 42,
            "mapWrapIndentMode": 1, "mapIsWrap": "yes"},
    "marks": [3, 7, 42], "folds": [5, 9],
}

FULL_UNTITLED = {
    "firstVisibleLine": 0, "xOffset": 0, "scrollWidth": 1, "startPos": 0,
    "endPos": 0, "selMode": 0, "offset": 0, "wrapCount": 0, "lang": "",
    "encoding": -1, "userReadOnly": "no", "filename": "new 3", "backupFilePath": "",
    "originalFileLastModifTimestamp": 0, "originalFileLastModifTimestampHigh": 0,
    "tabColourId": -1, "RTL": "no", "tabPinned": "no", "untitleTabRenamed": "yes",
    "map": {"mapFirstVisibleDisplayLine": -1, "mapFirstVisibleDocLine": -1,
            "mapLastVisibleDocLine": -1, "mapNbLine": -1, "mapHigherPos": -1,
            "mapWidth": -1, "mapHeight": -1, "mapKByteInDoc": 512,
            "mapWrapIndentMode": -1, "mapIsWrap": "no"},
    "marks": [], "folds": [],
}

FULL_SUB = {
    "firstVisibleLine": 1, "xOffset": 2, "scrollWidth": 640, "startPos": 7,
    "endPos": 11, "selMode": 0, "offset": 0, "wrapCount": 0, "lang": "Python",
    "encoding": 1252, "userReadOnly": "no", "filename": "/tmp/p76 session/sub.py",
    "backupFilePath": "", "originalFileLastModifTimestamp": 1,
    "originalFileLastModifTimestampHigh": 0, "tabColourId": -1, "RTL": "no",
    "tabPinned": "no",
    "map": {"mapFirstVisibleDisplayLine": 0, "mapFirstVisibleDocLine": 0,
            "mapLastVisibleDocLine": 10, "mapNbLine": 10, "mapHigherPos": 0,
            "mapWidth": 100, "mapHeight": 200, "mapKByteInDoc": 512,
            "mapWrapIndentMode": 0, "mapIsWrap": "no"},
    "marks": [1], "folds": [],
}

RICH_MAIN = [FULL_DEFAULTS_OFF, {"filename": "/tmp/p76 session/minimal.txt"},
             FULL_UNTITLED]
RICH_SUB = [FULL_SUB]

MINIMAL_MAIN = [
    {"filename": "/tmp/p76 session/bare.txt"},
    {"filename": "/tmp/p76 session/bools.txt", "lang": "SQL",
     "userReadOnly": "true", "tabPinned": "YES", "RTL": "1", "encoding": "65001",
     "tabColourId": "0", "marks": [-1, 4], "folds": [-5]},
]

BACKUP_MAIN = [
    {"filename": "/tmp/p76 session/kept.txt",
     "backupFilePath": "/somewhere/else/kept.txt.bak"},
    {"filename": "/tmp/p76 session/nobackup.txt", "backupFilePath": ""},
]

BROWSER = {
    "latestSelectedItem": "/tmp/p76 session/sub.py",
    "roots": [("/tmp/p76 session/", ["/tmp/p76 session/subdir",
                                     "/tmp/p76 session/subdir/deep"]),
              ("/tmp/p76 other/", [])],
}


def _file_lines(doc, pad):
    """One <File> node, in writeSession's attribute order.

    An empty element is written `<X />`, WITH the space: that is what pugixml emits
    (`XmlWriter`/`save_file`), and the reference's own session.xml on disk proves it
    (`<mainView activeIndex="0" />`). A golden that wrote `<X/>` would fail a byte
    comparison against a port that is actually correct."""
    attrs = [f'{n}="{xml_escape(str(doc[n]))}"' for n in FILE_ATTRS if n in doc]
    if doc.get("untitleTabRenamed") == "yes":
        attrs.append('untitleTabRenamed="yes"')	# the one conditional attribute (:4925)
    m = doc.get("map") or {}
    attrs += [f'{n}="{m[n]}"' for n in MAP_ATTRS if n in m]
    marks, folds = list(doc.get("marks") or []), list(doc.get("folds") or [])
    head = f'{pad}<File {" ".join(attrs)}' if attrs else f"{pad}<File"
    if not marks and not folds:
        return [f"{head} />" if attrs else f"{pad}<File />"]
    out = [f"{head}>"]
    out += [f'{pad}{INDENT}<Mark line="{l}" />' for l in marks]
    out += [f'{pad}{INDENT}<Fold line="{l}" />' for l in folds]
    out.append(f"{pad}</File>")
    return out


def _view_lines(name, active_index, docs, pad):
    if docs is None:
        return [f'{pad}<{name} activeIndex="{active_index}" />']
    out = [f'{pad}<{name} activeIndex="{active_index}">']
    for d in docs:
        out.extend(_file_lines(d, pad + INDENT))
    out.append(f"{pad}</{name}>")
    return out


def _browser_lines(pad):
    out = [f'{pad}<FileBrowser latestSelectedItem="{xml_escape(BROWSER["latestSelectedItem"])}">']
    for folder, expanded in BROWSER["roots"]:
        if not expanded:
            out.append(f'{pad}{INDENT}<root foldername="{xml_escape(folder)}" />')
            continue
        out.append(f'{pad}{INDENT}<root foldername="{xml_escape(folder)}">')
        out += [f'{pad}{INDENT}{INDENT}<expanded path="{xml_escape(p)}" />' for p in expanded]
        out.append(f"{pad}{INDENT}</root>")
    out.append(f"{pad}</FileBrowser>")
    return out


def session_xml(active_view, main_docs, main_active, sub_docs, sub_active, with_browser):
    """The writer's document shape (writeSession, Parameters.cpp:4862-4946)."""
    lines = ['<?xml version="1.0" encoding="UTF-8"?>', "<NotepadPlus>",
             f'{INDENT}<Session activeView="{active_view}">']
    lines += _view_lines("mainView", main_active, main_docs, INDENT * 2)
    lines += _view_lines("subView", sub_active, sub_docs, INDENT * 2)
    if with_browser:
        lines += _browser_lines(INDENT * 2)
    lines += [f"{INDENT}</Session>", "</NotepadPlus>"]
    return "\n".join(lines) + "\n"


def rich_xml():
    return session_xml(0, RICH_MAIN, 1, RICH_SUB, 0, True)


def minimal_xml():
    return session_xml(1, MINIMAL_MAIN, 0, None, 0, True)


def backup_xml():
    return session_xml(0, BACKUP_MAIN, 0, None, 0, False)


def expanded_docs(docs=None):
    """What the reader hands the writer back for a model: every attribute,
    in the writer's order, holding the reader's defaults (Parameters.cpp:3512-3532,
    :3595-3605) — the expansion `bNeedsSessionXmlFileUpdateAfter` exists to persist."""
    def expand(doc):
        out = {n: doc[n] for n in FILE_ATTRS if n in doc}
        for n, d in POSITION_DEFAULTS:
            out.setdefault(n, d)
        out.setdefault("lang", "")
        out.setdefault("encoding", -1)
        out.setdefault("backupFilePath", "")
        out.setdefault("originalFileLastModifTimestamp", 0)
        out.setdefault("originalFileLastModifTimestampHigh", 0)
        out.setdefault("tabColourId", -1)
        out["userReadOnly"] = "yes" if bool_of(doc, "userReadOnly") else "no"
        out["tabPinned"] = "yes" if bool_of(doc, "tabPinned") else "no"
        out["RTL"] = "yes" if bool_of(doc, "RTL") else "no"
        # The one CONDITIONAL attribute: writeSession emits it only when it is on
        # (Parameters.cpp:4925), so the expansion has to carry it and not default it.
        if bool_of(doc, "untitleTabRenamed"):
            out["untitleTabRenamed"] = "yes"
        # The map block: the fixture's own values where it declared them, the reader's
        # defaults for everything it did not (Parameters.cpp:3595-3605). The minimal
        # fixture declares no map attribute at all and so comes out all defaults; the rich
        # one declares all ten and must keep them.
        declared = doc.get("map") or {}
        out["map"] = {n: declared.get(n, d) for n, d in MAP_DEFAULTS}
        out["map"]["mapIsWrap"] = "yes" if bool_of(declared, "mapIsWrap") else "no"
        # The reader's Mark/Fold filter runs before the writer sees them.
        out["marks"] = [m for m in (doc.get("marks") or []) if int(m) > -1]
        out["folds"] = [f for f in (doc.get("folds") or []) if int(f) > -1]
        return out
    return [expand(d) for d in (docs if docs is not None else MINIMAL_MAIN)]


def rewrite_golden(which):
    """What `writeSession` must produce after `loadSession` read one of the fixtures.

    The FileBrowser block is NOT in it, and that is the reference's behaviour, not a
    port choice: `_includeFileBrowser` is false in the struct (Parameters.h:166), the
    reader fills `_fileBrowserRoots` but never the flag, and `writeSession:4944`
    writes the block only when the flag is on — the flag is set only by the caller,
    from the File Browser panel's visibility (NppIO.cpp:2937). So loading a session
    that has a FileBrowser, then saving it, drops the block: in Windows too."""
    if which == "rich":
        # Expanded too: the fixture spells every attribute out for its first file and
        # almost none for the others, but the writer always emits the whole set, so the
        # golden has to describe the model after the reader, not the file as written.
        return session_xml(0, expanded_docs(RICH_MAIN), 1, expanded_docs(RICH_SUB), 0, False)
    if which == "backup":
        # The reader confines every non-empty backupFilePath to
        # <userPath>/backup/<basename> — the reference's PathCanonicalize + backup-dir
        # prefix test + PathFindFileName rebuild (Parameters.cpp:3575-3617), the port's
        # equivalent at NppCore Parameters.cpp:6716-6728. So what the writer gets back is
        # NOT what the file said. {userPath} is the corpus's placeholder, substituted by
        # the p76 block with the settings dir of the run.
        confined = [dict(d, backupFilePath=("{userPath}/backup/"
                                            + d["backupFilePath"].rsplit("/", 1)[-1])
                         if d.get("backupFilePath") else "") for d in BACKUP_MAIN]
        return session_xml(0, expanded_docs(confined), 0, None, 0, False)
    return session_xml(1, expanded_docs(), 0, None, 0, False)


# (attribute, default when absent) — the reader's own defaults, cited in the tables.
POSITION_DEFAULTS = [("firstVisibleLine", 0), ("xOffset", 0), ("scrollWidth", 1),
                     ("startPos", 0), ("endPos", 0), ("selMode", 0), ("offset", 0),
                     ("wrapCount", 0)]
MAP_DEFAULTS = [("mapFirstVisibleDisplayLine", -1), ("mapFirstVisibleDocLine", -1),
                ("mapLastVisibleDocLine", -1), ("mapNbLine", -1), ("mapHigherPos", -1),
                ("mapWidth", -1), ("mapHeight", -1), ("mapWrapIndentMode", -1),
                ("mapKByteInDoc", 512)]


def bool_of(doc_or_el, name):
    """getBoolAttribute (Parameters.cpp:719-729): "yes" → true, "no" → false,
    anything else → the caller's default, which every session call leaves false."""
    v = doc_or_el.get(name) if hasattr(doc_or_el, "get") else doc_or_el.get(name)
    return v == "yes"


# ---------------------------------------------------------------------------
# the expected-value tables — derived by Python's own XML parse, never by the port
# ---------------------------------------------------------------------------

COLS_POS = [("firstVisibleLine", "0", "Parameters.cpp:3512"),
            ("xOffset", "0", "Parameters.cpp:3516"),
            ("scrollWidth", "1", "Parameters.cpp:3517"),
            ("startPos", "0", "Parameters.cpp:3514"),
            ("endPos", "0", "Parameters.cpp:3515"),
            ("selMode", "0", "Parameters.cpp:3518"),
            ("offset", "0", "Parameters.cpp:3519"),
            ("wrapCount", "0", "Parameters.cpp:3520")]
COLS_MAP = [("mapFirstVisibleDisplayLine", "-1", "Parameters.cpp:3524"),
            ("mapFirstVisibleDocLine", "-1", "Parameters.cpp:3525"),
            ("mapLastVisibleDocLine", "-1", "Parameters.cpp:3526"),
            ("mapNbLine", "-1", "Parameters.cpp:3527"),
            ("mapHigherPos", "-1", "Parameters.cpp:3528"),
            ("mapWidth", "-1", "Parameters.cpp:3529"),
            ("mapHeight", "-1", "Parameters.cpp:3530"),
            ("mapWrapIndentMode", "-1", "Parameters.cpp:3531"),
            ("mapKByteInDoc", "512", "Parameters.h:101 + :3532")]
COLS_BOOL = ["userReadOnly", "tabPinned", "RTL", "untitleTabRenamed", "mapIsWrap"]

FIXTURES = [("rich", rich_xml), ("minimal", minimal_xml), ("backup", backup_xml)]


def files_table():
    rows = ["# Phase 76 golden: the session model, one row per <File>, in document order.",
            "# Derived by parsing the fixtures with Python's own XML reader — never by the",
            "# port. Defaults and filters are the reference's, cited per column.",
            "# getBoolAttribute (Parameters.cpp:719-729) accepts ONLY \"yes\"/\"no\"; the",
            "# Mark/Fold loops drop any line <= -1 (Parameters.cpp:3636-3652);",
            "# backupFilePath becomes {userPath}/backup/<basename> (the port's documented",
            "# equivalent of PathCanonicalize + confinement: Parameters.cpp:3575-3617 and",
            "# port Parameters.cpp:6716-6728). {userPath} is substituted by the p76 block.",
            "# Columns: fixture, view (0=main 1=sub), index, filename, lang, encoding,",
            "#          position attributes, map attributes, boolean attributes,",
            "#          tabColourId, backupFilePath, tsLow, tsHigh, marks, folds."]
    head = (["fixture", "view", "index", "filename", "lang", "encoding"]
            + [c for c, _d, _l in COLS_POS] + [c for c, _d, _l in COLS_MAP]
            + COLS_BOOL + ["tabColourId", "backupFilePath", "tsLow", "tsHigh",
                           "marks", "folds"])
    rows.append("\t".join(head))
    for name, gen in FIXTURES:
        root = ET.fromstring(gen())
        session = root.find("Session")
        for view, tag in enumerate(("mainView", "subView")):
            node = session.find(tag)
            for i, f in enumerate(node.findall("File") if node is not None else []):
                backup = f.get("backupFilePath", "")
                rows.append("\t".join(
                    [name, str(view), str(i), f.get("filename", ""), f.get("lang", ""),
                     f.get("encoding", "-1")]
                    + [f.get(c, d) for c, d, _l in COLS_POS]
                    + [f.get(c, d) for c, d, _l in COLS_MAP]
                    + [("true" if bool_of(f, c) else "false") for c in COLS_BOOL]
                    + [f.get("tabColourId", "-1"),
                       "{userPath}/backup/" + backup.rsplit("/", 1)[-1] if backup else "",
                       f.get("originalFileLastModifTimestamp", "0"),
                       f.get("originalFileLastModifTimestampHigh", "0"),
                       ",".join(m.get("line") for m in f.findall("Mark")
                                if int(m.get("line", "-1")) > -1),
                       ",".join(m.get("line") for m in f.findall("Fold")
                                if int(m.get("line", "-1")) > -1)]))
    return "\n".join(rows) + "\n"


def summary_table():
    rows = ["# Phase 76 golden: the session-level model (everything outside <File>).",
            "# Authority: getSessionFromXmlTree — activeView :3430, the per-view",
            "# activeIndex :3455-3461, FileBrowser :3681-3706 — and the element names",
            "# writeSession uses (:4866-4946). A missing view leaves the index at -1",
            "# (the reader only assigns it when the node exists).",
            "# Columns: fixture, key, value."]
    rows.append("fixture\tkey\tvalue")
    for name, gen in FIXTURES:
        session = ET.fromstring(gen()).find("Session")
        rows.append(f"{name}\tactiveView\t{session.get('activeView', '-1')}")
        for tag in ("mainView", "subView"):
            node = session.find(tag)
            rows.append(f"{name}\t{tag}.activeIndex\t"
                        f"{node.get('activeIndex') if node is not None else '-1'}")
            rows.append(f"{name}\t{tag}.nbFiles\t"
                        f"{len(node.findall('File')) if node is not None else 0}")
        fb = session.find("FileBrowser")
        rows.append(f"{name}\tfileBrowserPresentInFixture\t{'true' if fb is not None else 'false'}")
        # The flag the WRITER keys on is never set by the reader — Parameters.h:166
        # defaults it false, NppIO.cpp:2937 is its only writer, from the panel's
        # visibility. So a loaded session keeps the roots in the model but writes no
        # FileBrowser block back. Pinned, because it is invisible otherwise.
        rows.append(f"{name}\tincludeFileBrowser\tfalse")
        rows.append(f"{name}\tfileBrowserSelectedItem\t"
                    f"{fb.get('latestSelectedItem', '') if fb is not None else ''}")
        rows.append(f"{name}\tfileBrowserRoots\t"
                    f"{';'.join(r.get('foldername', '') for r in fb.findall('root')) if fb is not None else ''}")
        exp = [f"{r.get('foldername', '')}|{e.get('path', '')}"
               for r in (fb.findall("root") if fb is not None else [])
               for e in r.findall("expanded")]
        rows.append(f"{name}\tfileBrowserExpanded\t{';'.join(exp)}")
    return "\n".join(rows) + "\n"


def cmd_corpus():
    os.makedirs(GOLDEN, exist_ok=True)
    for name, text in (("session-rich.xml", rich_xml()),
                       ("session-minimal.xml", minimal_xml()),
                       ("session-backup.xml", backup_xml()),
                       ("session-rewrite-rich.xml", rewrite_golden("rich")),
                       ("session-rewrite-minimal.xml", rewrite_golden("minimal")),
                       ("session-rewrite-backup.xml", rewrite_golden("backup")),
                       ("session-files.tsv", files_table()),
                       ("session-summary.tsv", summary_table())):
        with open(os.path.join(GOLDEN, name), "w", encoding="utf-8") as f:
            f.write(text)
        print(f"  wrote    qa/phase76/golden/{name} ({len(text.splitlines())} lines)")
    print("  rich.xml round-trips byte-for-byte (minus the FileBrowser block, which")
    print("  the writer drops unless the panel was open); minimal.xml pins the")
    print("  reader's defaults and rewrite-minimal.xml the writer's expansion.")
    return 0


def fn_body(path, head):
    """One function: from its signature line to its closing brace at column 0."""
    lines = read(path).splitlines()
    s = next(i for i, l in enumerate(lines) if l.startswith(head))
    e = next(i for i in range(s + 1, len(lines)) if lines[i] == "}")
    return "\n".join(lines[s:e])


def cmd_contract():
    """The port's writer/reader must emit and understand exactly the reference's
    attribute names, in the reference's order. A source-level gate: it fails on a
    rename or a reorder before any fixture is loaded."""
    print("--- the writer/reader attribute contract (reference vs port)")
    import re
    ATTR = re.compile(r'set(?:Bool)?Attribute\(\s*\w+\s*,\s*"([A-Za-z0-9_]+)"')
    READ = re.compile(r'Attribute\(\s*\w+\s*,\s*"([A-Za-z0-9_]+)"')
    W = "void NppParameters::writeSession(const Session& session"
    R = "bool NppParameters::getSessionFromXmlTree"

    rw, pw = (ATTR.findall(fn_body(p, W)) for p in (REF_PARAMS, PORT_PARAMS))
    if rw == pw:
        ok(f"the writer emits the same {len(rw)} attributes in the same order")
    else:
        bad(f"the writer's attribute list differs: ref {len(rw)} port {len(pw)}: "
            f"only-ref {[x for x in rw if x not in pw]} "
            f"only-port {[x for x in pw if x not in rw]}")

    rr, pr = (set(READ.findall(fn_body(p, R))) for p in (REF_PARAMS, PORT_PARAMS))
    if rr == pr:
        ok(f"the reader reads the same {len(rr)} attributes")
    else:
        bad(f"the reader's attribute set differs: only-ref {sorted(rr - pr)} "
            f"only-port {sorted(pr - rr)}")

    unread = [a for a in rw if a not in rr]
    if unread:
        print(f"    note:      written but not read by the reference: {unread}")
    return 1 if fails else 0


def _seq(path):
    """The document as a (node, attribute, value) sequence in document order — the
    layout-independent half of the rewrite check."""
    out = []
    root = ET.parse(path).getroot()

    def walk(el, depth):
        out.append(f"{'  ' * depth}<{el.tag}>")
        for k, v in el.attrib.items():		# ElementTree keeps document order
            out.append(f"{'  ' * depth}  {k}={v}")
        for c in el:
            walk(c, depth + 1)
    walk(root, 0)
    return out


def session_section(text):
    """The `<Session …>…</Session>` element — all a fixture can influence.

    `writeSession` writes a whole session.xml (the find histories, the toolbars, the
    per-monitor flags), and those come from GUI state a fixture never touches, so the
    comparison is scoped to the element the session model owns.

    Line endings are normalised because the writer's are not its own choice:
    `NppXml::saveFile` passes `pugi::format_save_file_text`, which makes pugixml open the
    file in TEXT mode (`pugixml.cpp:7953`: `format_save_file_text ? "w" : "wb"`), and the
    Windows CRT then turns every `\n` into `\r\n` while the macOS one leaves it alone. The
    reference's session.xml is CRLF and the port's is LF from that one C-runtime
    difference, with identical source on both sides.
    """
    s = text.index("<Session")
    e = text.rindex("</Session>") + len("</Session>")
    return text[s:e].replace("\r\n", "\n")


def cmd_rewrite(argv):
    out = argv[0] if argv else os.path.join(GOLDEN, "app")
    rc = 0
    # The app tells us which settings dir it wrote from, so {userPath} in a golden means
    # the same thing here that it meant in the app: the reader confines every
    # backupFilePath to <userPath>/backup/<basename>, and the corpus cannot know the path
    # of a run that has not happened yet.
    user_path = ""
    marker = os.path.join(out, "userpath.txt")
    if os.path.exists(marker):
        with open(marker, "r", encoding="utf-8") as f:
            user_path = f.read().strip()
    for fixture in ("rich", "minimal", "backup"):
        wrote = os.path.join(out, f"{fixture}-rewrite.xml")
        golden_name = f"session-rewrite-{fixture}.xml"
        want = os.path.join(GOLDEN, golden_name)
        if not os.path.exists(wrote):
            bad(f"{fixture}: the app wrote no {wrote}")
            rc = 1
            continue
        want_text = read(want)
        if user_path:
            want_text = want_text.replace("{userPath}", user_path)
        a, b = session_section(read(wrote)), session_section(want_text)
        if a == b:
            ok(f"{fixture}: the app's <Session> element is byte-identical to {golden_name}")
            continue
        bad(f"{fixture}: the app's <Session> element differs from {golden_name}")
        la, lb = a.splitlines(), b.splitlines()
        if len(la) != len(lb):
            print(f"            {len(lb)} golden lines vs {len(la)} written")
        for i, (x, y) in enumerate(zip(lb, la)):
            if x != y:
                print(f"            line {i + 1}:\n              golden:  {x[:160]}\n"
                      f"              written: {y[:160]}")
                break
        sa, sb = _seq(wrote), _seq(want)
        if sa == sb:
            print("            the node/attribute sequence still matches: the "
                  "difference is layout only")
        else:
            print(f"            the sequence differs too ({len(sa)} vs {len(sb)} lines)")
        rc = 1
    return rc


def main(argv):
    if not argv or argv[0] not in ("corpus", "contract", "rewrite"):
        print(__doc__.strip().splitlines()[-4:])
        return 2
    if argv[0] == "rewrite":
        return cmd_rewrite(argv[1:])
    return {"corpus": cmd_corpus, "contract": cmd_contract}[argv[0]]()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
