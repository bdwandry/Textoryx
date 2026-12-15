#!/usr/bin/env python3
"""bootdoc.py — what the window opens with (Phase 75).

    usage: bootdoc.py <png> <empty|demo>

Why this is a separate check and not just a line in mainwindow.py: the two modes
assert OPPOSITE things, and both have to hold.

  empty   a launch that asks for nothing opens the reference's own document —
          FileManager::newEmptyDocument()'s empty "new 1" in Normal text
          (Buffer.cpp:1882-1896; NewDocDefaultSettings::_lang = L_TEXT,
          Parameters.h:501), which is what the reference's status bar describes as
          "Normal text file · length: 0 · lines: 1". This is the phase's fix: the
          port used to open 11 lines of Phase-3 demo C++ on every launch.

  demo    a launch that NAMES the fixture (NPP_QA_DEMO_DOC=1, or the suite) still
          gets that same document, byte for byte. The demo has been the boot
          document since Phase 3 and the suite grew on top of it — it is the
          Phase-23 restore source and the text dozens of blocks compare against —
          so the fixture being intact is as much a requirement as the boot being
          empty. A change that quietly broke the fixture would keep this phase's
          headline check green and break 3460 checks somewhere else.

Both modes read the same thing the user reads: the status bar, in points, with
Vision. The strings are the ones the reference's own status-bar parts produce
(Notepad_plus.cpp's SetParts list), so passing means the port says what the
reference says, not that some internal counter was bumped.

The three parts are read through mainwindow.doc_status rather than by matching
literals here, and the demo's byte and line counts are DERIVED from the source that
installs the document instead of being typed here at all. Both of those were learned
the hard way on 2026-12-15: the product was renamed, the demo's first comment line
went from "// Notepad++ for macOS — Phase 3…" to "// Textoryx — Phase 3…", the byte
count moved 306 -> 295, and this file reported that the fixture was broken. The
fixture was intact; a hand-typed copy of one capture's reading had gone stale, in a
check whose entire job is to say whether a document is intact. A number that moves
when the document's text moves should be read from the document's text.
"""

import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools"))
from mainwindow import ROOT, doc_status, ocr_words  # noqa: E402

DEMO_SRC = os.path.join(ROOT, "Sources", "App", "AppDelegate.mm")

# doc_status()'s field names, spelled the way the status bar spells them.
BAR_WORD = {"doc_type": "{v} file", "length": "length: {v}", "lines": "lines: {v}"}


def demo_fixture():
    """The Phase-3 demo's byte and line count, measured from the source that installs
    it: installStartupDemoDocument()'s [self.editor setString:] literal.

    The extraction is deliberately strict — it fails rather than guessing, because a
    derived expectation that silently derives nothing is worse than a stale one: it
    would pass every capture. So the literal must be found, must be the demo, and the
    numbers are then the same two the port's own status bar computes: the document's
    byte length (DOC_SIZE reads getCurrentDocLen, AppDelegate.mm:19941-19946) and
    SCI_GETLINECOUNT, whose convention is one line per line-end plus a final line only
    when text follows the last one — which is also why the empty document reports 1.
    """
    src = open(DEMO_SRC, encoding="utf-8").read()
    i = src.find("[self.editor setString:")
    if i < 0:
        raise SystemExit("bootdoc: no [self.editor setString:] in "
                         f"{os.path.relpath(DEMO_SRC, ROOT)} — the demo moved, and this "
                         "check's oracle moved with it")
    lit = src[i:src.index("];", i)]
    text = "".join(re.findall(r'"((?:[^"\\]|\\.)*)"', lit))
    for a, b in (("\\n", "\n"), ("\\t", "\t"), ('\\"', '"'), ("\\\\", "\\")):
        text = text.replace(a, b)
    if "Phase 3 syntax highlighting demo" not in text:
        raise SystemExit("bootdoc: the setString: literal in AppDelegate.mm is not the "
                         "Phase-3 demo — this check no longer knows what the fixture is")
    nbytes = len(text.encode("utf-8"))
    nlines = text.count("\n") + (0 if text.endswith("\n") else 1)
    return {"doc_type": "c++ source", "length": str(nbytes), "lines": str(nlines)}


def expectations(mode):
    """What the bar must say, and the source that says it."""
    if mode == "empty":
        return (
            ({"doc_type": "normal text", "length": "0", "lines": "1"},
             "the doc-status part names the language (L_TEXT, Parameters.h:501), an "
             "empty document has no bytes (newEmptyDocument(), Buffer.cpp:1882) and one "
             "line (SCI_GETLINECOUNT on a 0-length buffer)"),
            ("new 1", "the untitled-document name, FileManager::newEmptyDocument()'s "
                      "title"),
        )
    return (
        (demo_fixture(),
         f"the fixture's own text, measured from {os.path.relpath(DEMO_SRC, ROOT)}: "
         "installStartupDemoDocument() sets L_CPP and that literal"),
        ("new 1", "the untitled-document name, FileManager::newEmptyDocument()'s "
                  "title"),
    )


def main(argv):
    if len(argv) < 2 or argv[1] not in ("empty", "demo"):
        print(__doc__.strip().splitlines()[0])
        return 2
    png, mode = argv[0], argv[1]
    words = ocr_words(png)
    low = " ".join(w["text"] for w in words).lower()
    d = doc_status(words)
    print(f"bootdoc: {os.path.basename(png)} as '{mode}' ({len(words)} text boxes read)")
    print(f"         read: doc type {d['doc_type']!r} · length {d['length']!r} · "
          f"lines {d['lines']!r}")
    for n in d["notes"]:
        print(f"         reader: {n}")
    bad = 0
    for want, why in expectations(mode):
        if isinstance(want, dict):
            got = all(want[k] == d[k] for k in want)
            # phrased the way the bar phrases it, so a failure reads as "the bar does
            # not say this", which is the claim being tested
            ask = "the bar says " + " · ".join(
                BAR_WORD[k].format(v=want[k]) for k in want)
        else:
            got = want in low
            ask = f"tab/title says {want!r}"
        print(f"  {'OK    ' if got else 'FAIL  '} {ask}")
        print(f"          {why}")
        bad += 0 if got else 1
    if bad:
        print(f"bootdoc: {bad} missing — got: {' / '.join(sorted({w['text'] for w in words}))[:220]}")
        return 1
    print(f"bootdoc: '{mode}' document confirmed")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
