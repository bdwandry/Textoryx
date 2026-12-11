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
          headline check green and break 3457 checks somewhere else.

Both modes read the same thing the user reads: the status bar, in points, with
Vision. The strings are the ones the reference's own status-bar parts produce
(Notepad_plus.cpp's SetParts list), so passing means the port says what the
reference says, not that some internal counter was bumped.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mainwindow import ocr_words  # noqa: E402

# What each mode's status bar must say, and the source that says it.
EXPECT = {
    "empty": (
        ("normal text file", "the doc-status part names the language: L_TEXT, "
                             "Parameters.h:501"),
        ("length: 0", "an empty document has no bytes: newEmptyDocument(), Buffer.cpp:1882"),
        ("lines: 1", "and one line: Scintilla reports 1 line for a 0-length buffer"),
    ),
    "demo": (
        ("c++ source file", "the fixture is L_CPP: installStartupDemoDocument()"),
        ("length: 306", "the demo's exact byte count, unchanged since Phase 3"),
        ("lines: 11", "and its exact line count"),
    ),
}


def main(argv):
    if len(argv) < 2 or argv[1] not in EXPECT:
        print(__doc__.strip().splitlines()[0])
        return 2
    png, mode = argv[0], argv[1]
    words = ocr_words(png)
    low = " ".join(w["text"] for w in words).lower()
    print(f"bootdoc: {os.path.basename(png)} as '{mode}' ({len(words)} text boxes read)")
    bad = 0
    for needle, why in EXPECT[mode]:
        got = needle in low
        print(f"  {'OK    ' if got else 'FAIL  '} says {needle!r}")
        print(f"          {why}")
        bad += 0 if got else 1
    # The tab, on both modes: the document is still an untitled "new 1", which is the
    # part a fixture cannot change either — the reference's tab reads "new 1 *".
    got = "new 1" in low
    print(f"  {'OK    ' if got else 'FAIL  '} its tab/title says 'new 1'")
    print(f"          the untitled-document name, FileManager::newEmptyDocument()'s title")
    bad += 0 if got else 1
    if bad:
        print(f"bootdoc: {bad} missing — got: {' / '.join(sorted({w['text'] for w in words}))[:220]}")
        return 1
    print(f"bootdoc: '{mode}' document confirmed")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
