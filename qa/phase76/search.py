#!/usr/bin/env python3
r"""search.py — the Find/Replace pre-processor, from the reference's own code.

WHY THIS FILE EXISTS
    Before Notepad++ searches, it rewrites what you typed. In "extended" mode
    `\n`, `\t`, `\0`, `\x41`, `\u00e9`, `\d233`, `\o377`, `\b1010` all become
    characters, and anything that is not a valid escape is kept as the two literal
    characters you typed. That function — `Searching::convertExtendedToString`
    (`FindReplaceDlg.cpp:132-224`) — plus its helper `readBase` (`:225-253`) is a
    self-contained state machine with a `[[fallthrough]]` in the middle of it, and it
    is exactly the kind of code a port can retype plausibly and get wrong in the
    corners. `buildSearchFlags` (`FindReplaceDlg.h:141`) is the other half: four
    dialog checkboxes into Scintilla's `SCFIND_*` bits.

    Both are pure, so the goldens are exact: this file re-reads the reference's
    algorithm and writes down the answer for every input it can distinguish. The
    app-side p76 block runs the port's own functions over the same inputs and must
    agree on every row.

THE CORNERS THE CORPUS COVERS
    * every named escape (`\r \n \0 \t \\`) and a string with no escapes at all;
    * every counted escape, at its exact digit count: `\b10101010` (8 binary),
      `\o377` (3 octal), `\d255` (3 decimal), `\xFF` (2 hex), `\uABCD` (4 hex);
    * NOT enough characters left — the `[[fallthrough]]` to the default branch, which
      emits the backslash and the letter as two ordinary characters, so `\x4` in a
      string that ends there is the three characters `\`, `x`, `4`
      (`FindReplaceDlg.cpp:203-212`);
    * digits that do not belong to the base — `\xZZ`, `\d99a`, `\o8` — `readBase`
      returns false and the same fallback applies;
    * `readBase`'s own oddity: it uppercases any character `>= 'A'` with `&= 0xdf`
      before checking the range (`:236-240`), so `\xff` and `\xFF` both work, and a
      character like `[` becomes `J` and then fails the range test;
    * a trailing backslash: `charLeft` is already 0, so the backslash is literal
      (`:142`);
    * `\0` — the result contains a NUL in the middle, and the returned length is the
      character count BEFORE that NUL, which is why the callers pass lengths around
      rather than trusting `wcslen`;
    * a backslash directly followed by another backslash-escape (`\\n` is a literal
      backslash and `n`, not a newline);
    * all 24 `buildSearchFlags` combinations (whole-word × match-case × {normal,
      extended, regex} × dot-matches-newline).

THE ENGINE TABLE
    `golden/search-engine.tsv` pins what the engine reports for a fixture document:
    the first hit, the last, the hit after a given position in both directions, and
    what happens at the ends with and without wrap-around. The expected values come
    from Python's own `str`/`re` — a second implementation of the same plain-text
    semantics — over `golden/search-doc.txt`, with the rules the reference's
    `processFindNext` (`FindReplaceDlg.cpp:3028`) states: downwards searches the
    target range `[anchor, caret]`…`[caret, end]` then wraps, and the whole-word and
    case flags are Scintilla's, so the fixtures stay inside the ASCII word-character
    set where Python's `\b` and Scintilla's `IsWordChar` agree.

Usage:
    search.py corpus     write the tables + the fixture document
    search.py check      re-derive the tables and require them unchanged
"""

import os
import re
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = os.path.abspath(os.path.join(HERE, "..", ".."))
GOLDEN = os.path.join(HERE, "golden")

# The SCFIND_* bit values, read out of the vendored headers BOTH programs compile
# against — never typed in. Scintilla 5 renumbered the regex bits (SCFIND_REGEXP is
# 0x00200000 and SCFIND_POSIX 0x00400000, not the 0x40/0x10 of Scintilla 4), and
# SCFIND_REGEXP_DOTMATCHESNL lives in BoostRegexSearch.h beside the engine that reads it.
# Typing the old values produces a table that is confidently wrong, which is exactly the
# failure mode a corpus like this exists to catch.
SCILEXER_DIR = os.path.join(PORT, "Vendor/scintilla/include")


def scfind_constants():
    out = {}
    for name in ("Scintilla.h", "BoostRegexSearch.h"):
        with open(os.path.join(SCILEXER_DIR, name), "r", encoding="utf-8",
                  errors="strict") as f:
            for m in re.finditer(r"#define\s+(SCFIND_[A-Z0-9_]+)\s+(0x[0-9A-Fa-f]+)",
                                 f.read()):
                out[m.group(1)] = int(m.group(2), 16)
    missing = [n for n in ("SCFIND_MATCHCASE", "SCFIND_WHOLEWORD", "SCFIND_POSIX",
                           "SCFIND_REGEXP", "SCFIND_REGEXP_DOTMATCHESNL") if n not in out]
    if missing:
        raise SystemExit(f"search.py: {missing} not found under {SCILEXER_DIR}")
    return out


SCFIND = scfind_constants()
SCFIND_MATCHCASE = SCFIND["SCFIND_MATCHCASE"]
SCFIND_WHOLEWORD = SCFIND["SCFIND_WHOLEWORD"]
SCFIND_POSIX = SCFIND["SCFIND_POSIX"]
SCFIND_REGEXP = SCFIND["SCFIND_REGEXP"]
SCFIND_REGEXP_DOTMATCHESNL = SCFIND["SCFIND_REGEXP_DOTMATCHESNL"]

# FindOption's _searchType (FindReplaceDlg.h:35-40 FindType).
FIND_NORMAL, FIND_EXTENDED, FIND_REGEX = 0, 1, 2

DOC_TEXT = (
    "Alpha beta gamma\n"
    "The quick brown fox jumps over the lazy dog.\n"
    "beta BETA Beta betaBeta\n"
    "alpha123 alpha_underscore alpha-42\n"
    "tab\there\tand\there\n"
    "number 42 and 0042 and 4.2\n"
    "dup dup dup dup\n"
    "last line dup\n"
)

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


# ---------------------------------------------------------------------------
# convertExtendedToString + readBase, re-read from FindReplaceDlg.cpp:132-253
# ---------------------------------------------------------------------------

def read_base(s, base, size):
    """`Searching::readBase` — including the `&= 0xdf` uppercase trick and the fact
    that a character above '9' but below 'A' (`:`, `@`, …) fails immediately."""
    value = 0
    mx = ord("0") + base - 1
    for i in range(size):
        cur = ord(s[i])
        if cur >= ord("A"):
            cur &= 0xDF
            cur -= ord("A") - ord("0") - 10
        elif cur > ord("9"):
            return None, False
        if ord("0") <= cur <= mx:
            value = value * base + (cur - ord("0"))
        else:
            return None, False
    return value, True


def convert_extended(query):
    """`Searching::convertExtendedToString` (FindReplaceDlg.cpp:132-224), statement
    for statement. Returns (result string, the length it returns)."""
    length = len(query)
    out = []
    i = 0
    char_left = length
    while i < length:
        current = query[i]
        char_left -= 1
        if current == "\\" and char_left:
            i += 1
            char_left -= 1
            current = query[i]
            handled = True
            if current == "r":
                out.append("\r")
            elif current == "n":
                out.append("\n")
            elif current == "0":
                out.append("\0")
            elif current == "t":
                out.append("\t")
            elif current == "\\":
                out.append("\\")
            elif current in "bdoux":
                size, base = {"b": (8, 2), "o": (3, 8), "d": (3, 10),
                              "x": (2, 16), "u": (4, 16)}[current]
                if char_left < size:
                    handled = False	# the [[fallthrough]] to the default branch
                else:
                    res, good = read_base(query[i + 1:], base, size)
                    if good:
                        out.append(chr(res))
                        i += size
                    else:
                        handled = False	# digits outside the base: same fallthrough
                if not handled:
                    out.append("\\")
                    out.append(current)
            else:
                out.append("\\")
                out.append(current)
        else:
            out.append(query[i])
        i += 1
    return "".join(out), len(out)


# The inputs, as literal text (the backslashes are the point, so no Python escapes).
EXTENDED_INPUTS = [
    "plain text",
    "a\\rb",
    "a\\nb",
    "a\\0b",
    "a\\tb",
    "a\\\\b",
    "a\\b10101010b",
    "a\\o377b",
    "a\\d255b",
    "a\\xFFb",
    "a\\xffb",
    "a\\uABCDb",
    "a\\u00e9b",
    "a\\x4b",			# one digit short of an escape: the fallthrough
    "a\\x",			# nothing left at all
    "a\\xZZb",			# digits outside the base
    "a\\d99a",			# decimal, then a letter
    "a\\o8b",			# octal, but 8
    "a\\b102b",			# binary, but 2
    "a\\u12b",			# four hex digits required
    "a\\qb",			# unknown escape
    "a\\",			# trailing backslash
    "\\\\",			# a single literal backslash
    "a\\\\nb",			# escaped backslash, then an ordinary n
    "\\n\\t\\x41",
    "no trailing escape \\x41 at the end",
    "\\x5b",			# '[' from its code point
    "\\d000",
    "\\o000",
    "\\b00000000",
]


def extended_table():
    rows = ["# Phase 76 golden: Searching::convertExtendedToString's output.",
            "# Derived by re-reading FindReplaceDlg.cpp:132-224 and :225-253 in Python;",
            "# the app-side p76 block runs the port's own copy over the same inputs.",
            "# result is the string as UTF-32LE hex (the port's wchar_t is 32 bits),",
            "# length is the value the function returns — the character count, which is",
            "# how \\0 in the middle of a search string survives.",
            "# Columns: input (literal), result (hex), length."]
    rows.append("input\tresult\tlength")
    for q in EXTENDED_INPUTS:
        res, n = convert_extended(q)
        rows.append(f"{q}\t{res.encode('utf-32-le').hex()}\t{n}")
    return "\n".join(rows) + "\n"


def flags_table():
    """buildSearchFlags (FindReplaceDlg.h:141), verbatim in Python:
        (wholeWord ? SCFIND_WHOLEWORD : 0) | (matchCase ? SCFIND_MATCHCASE : 0) |
        (regex ? SCFIND_REGEXP|SCFIND_POSIX : 0) |
        (regex && dotMatchesNewline ? SCFIND_REGEXP_DOTMATCHESNL : 0)
    Note the two facts this pins: dot-matches-newline only counts in regex mode, and
    POSIX is only ever on together with regex."""
    rows = ["# Phase 76 golden: Searching::buildSearchFlags for every dialog combination.",
            "# Authority: FindReplaceDlg.h:141-147 (the formula) and the SCFIND_* values",
            "# values, parsed from the vendored Vendor/scintilla/include/Scintilla.h and",
            "# BoostRegexSearch.h both programs build against — Scintilla 5 moved",
            "# SCFIND_REGEXP to 0x00200000 and SCFIND_POSIX to 0x00400000.",
            "# Columns: wholeWord, matchCase, searchType (0 normal 1 extended 2 regex),",
            "#          dotMatchesNewline, expected flags (decimal)."]
    rows.append("wholeWord\tmatchCase\tsearchType\tdotMatchesNewline\tflags")
    for ww in (0, 1):
        for mc in (0, 1):
            for st in (FIND_NORMAL, FIND_EXTENDED, FIND_REGEX):
                for dm in (0, 1):
                    f = ((SCFIND_WHOLEWORD if ww else 0) | (SCFIND_MATCHCASE if mc else 0)
                         | ((SCFIND_REGEXP | SCFIND_POSIX) if st == FIND_REGEX else 0)
                         | (SCFIND_REGEXP_DOTMATCHESNL
                            if (st == FIND_REGEX and dm) else 0))
                    rows.append(f"{ww}\t{mc}\t{st}\t{dm}\t{f}")
    return "\n".join(rows) + "\n"


# ---------------------------------------------------------------------------
# the engine table
# ---------------------------------------------------------------------------

# (id, needle, matchCase, wholeWord, regex, direction, wrap, from, expected)
# `expected` is "start:end" of the hit, or "none"; `wrapped` says whether the search
# had to wrap past the end/beginning to get there.
ENGINE = [
    ("plain-down",	"beta", 1, 0, 0, "down", 1, 0, None),
    ("plain-down-mid", "beta", 1, 0, 0, "down", 1, 5, None),
    ("plain-case",	"beta", 0, 0, 0, "down", 1, 0, None),
    ("plain-nowrap-end", "Alpha", 1, 0, 0, "down", 0, 40, None),
    ("plain-wrap-end", "Alpha", 1, 0, 0, "down", 1, 40, None),
    ("plain-up",	"fox", 1, 0, 0, "up", 1, 60, None),
    ("plain-up-nowrap", "fox", 1, 0, 0, "up", 0, 20, None),
    ("plain-up-wrap",	"fox", 1, 0, 0, "up", 1, 20, None),
    ("word-beta",	"beta", 1, 1, 0, "down", 1, 0, None),
    ("word-alpha",	"alpha", 0, 1, 0, "down", 1, 0, None),
    ("word-dup-last",	"dup", 1, 1, 0, "down", 1, 150, None),
    ("absent",		"zebra", 1, 0, 0, "down", 1, 0, "none"),
    ("regex-class",	"[bn]eta", 1, 0, 1, "down", 1, 0, None),
    ("regex-alt",	"BETA|Beta", 1, 0, 1, "down", 1, 30, None),
    ("regex-word",	"\\bbeta\\b", 1, 0, 1, "down", 1, 5, None),
    ("regex-digits",	"\\d+", 1, 0, 1, "down", 1, 0, None),
    ("regex-line",	".+42", 1, 0, 1, "down", 1, 0, None),
    ("tab",		"\there", 1, 0, 0, "down", 1, 0, None),
]


def engine_table():
    doc = DOC_TEXT
    rows = ["# Phase 76 golden: what the engine reports for golden/search-doc.txt.",
            "# Positions are UTF-8 byte offsets (what Scintilla counts). The expected",
            "# hits come from Python's own str.find / re over the same bytes, with the",
            "# flags the reference maps (FindReplaceDlg.h:141) and the direction/wrap",
            "# rules of processFindNext (FindReplaceDlg.cpp:3028-3160): a downward",
            "# search looks from the caret to the end first, then from the beginning",
            "# (that is `wrapped`), and an upward one the other way round.",
            "# Whole-word fixtures stay in the ASCII word set, where Python's \\b and",
            "# Scintilla's IsWordChar agree.",
            "# Columns: id, start, end, wrapped (true/false), then the spec for context.",
            "#          spec: needle, matchCase, wholeWord, regex, direction, wrap, from."]
    rows.append("id\tstart\tend\twrapped\tneedle\tmatchCase\twholeWord\tregex\tdirection\twrap\tfrom")
    for (eid, needle, mc, ww, rx, direction, wrap, frm, expect) in ENGINE:
        raw = needle.encode("utf-8")
        doc_b = doc.encode("utf-8")
        flags_case = mc
        hits = []
        if rx:
            pat = needle.replace(r"\d", "[0-9]")	# \d is ASCII-only in both engines
            if ww:
                pat = r"\b(?:" + pat + r")\b"
            for m in re.finditer(pat, doc, re.MULTILINE):
                a = len(doc[:m.start()].encode("utf-8"))
                b = len(doc[:m.end()].encode("utf-8"))
                hits.append((a, b))
        else:
            hay = doc if mc else doc.lower()
            nee = needle if mc else needle.lower()
            start = 0
            while True:
                k = hay.find(nee, start)
                if k < 0:
                    break
                a = len(doc[:k].encode("utf-8"))
                b = len(doc[:k + len(nee)].encode("utf-8"))
                if ww:
                    before = doc[k - 1] if k > 0 else ""
                    after = doc[k + len(nee)] if k + len(nee) < len(doc) else ""
                    if before.isalnum() or before == "_" or after.isalnum() or after == "_":
                        start = k + 1
                        continue
                hits.append((a, b))
                start = k + 1
        if direction == "down":
            ahead = [h for h in hits if h[0] >= frm]
            behind = [h for h in hits if h[0] < frm]
            chosen, wrapped = ((ahead[0], "false") if ahead
                               else ((behind[0], "true") if behind else (None, "false")))
        else:
            # processFindNext searches upwards from `cr.cpMax - 1` (:3085), so a hit
            # has to END at or before caret-1 to be in the first pass's target.
            behind = [h for h in hits if h[1] <= frm - 1]
            ahead = [h for h in hits if h[1] > frm - 1]
            chosen, wrapped = ((behind[-1], "false") if behind
                               else ((ahead[-1], "true") if ahead else (None, "false")))
        if not wrap and chosen and ((direction == "down" and wrapped == "true")
                                    or (direction == "up" and wrapped == "true")):
            chosen, wrapped = None, "false"
        if chosen is None:
            if expect and expect != "none":
                bad(f"{eid}: Python found no hit but the table expects {expect}")
            start_s, end_s = "-1", "-1"
        else:
            start_s, end_s = str(chosen[0]), str(chosen[1])
        needle_cell = needle.replace("\t", "\\t")
        rows.append("\t".join([eid, start_s, end_s, wrapped, needle_cell,
                               str(mc), str(ww), str(rx), direction, str(wrap), str(frm)]))
    return "\n".join(rows) + "\n"


def tables():
    return (("search-extended.tsv", extended_table()),
            ("search-flags.tsv", flags_table()),
            ("search-engine.tsv", engine_table()),
            ("search-doc.txt", DOC_TEXT))


def cmd_corpus():
    os.makedirs(GOLDEN, exist_ok=True)
    for name, text in tables():
        with open(os.path.join(GOLDEN, name), "w", encoding="utf-8") as f:
            f.write(text)
        n = sum(1 for l in text.splitlines() if l and not l.startswith("#"))
        print(f"  wrote    qa/phase76/golden/{name} ({n} data rows)")
    return 0


def cmd_check():
    print("--- re-deriving the search tables")
    tmp = tempfile.mkdtemp(prefix="p76-search-")
    rc = 0
    for name, text in tables():
        want = os.path.join(GOLDEN, name)
        if not os.path.exists(want):
            bad(f"{name} is missing from the corpus")
            rc = 1
            continue
        if open(want, encoding="utf-8").read() == text:
            ok(f"{name} is what the reference's algorithm says today")
        else:
            bad(f"{name} drifted — the corpus no longer matches the derivation")
            rc = 1
    return rc


def main(argv):
    if not argv or argv[0] not in ("corpus", "check"):
        print(__doc__.strip().splitlines()[-3:])
        return 2
    return {"corpus": cmd_corpus, "check": cmd_check}[argv[0]]()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
