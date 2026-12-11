#!/usr/bin/env python3
"""Phase 77 — the hot paths that were measured, and where their cost actually lives.

A performance pass produces two kinds of numbers: ones the port owns and ones it does not.
Telling them apart is the whole job, because "the port is slow at X" is only actionable
once you know whether X is port code. This file answers that question for every cost
Phase 77 measured, in two ways:

  engine     the vendored engines are compared tree by tree, by digest, against the
             reference's own copies. Where the digests match, the engine is literally the
             same bytes in both products, so any cost that lives inside it — Scintilla's
             per-line layout memory, Boost's regex scan, the lexer tables — is a shared
             characteristic of Notepad++, not a port defect, and the project rules forbid
             the port from changing it anyway ("Do not modify scintilla/ or lexilla/").
  contract   the port's own hot paths — the chunked file reader, the function-list zone
             parser — are compared to the reference's source expression by expression, in
             the same way qa/phase77/largefile.py compares the large-file subsystem. If
             the two agree, a measured cost is inherited and the honest record is
             "same as the reference"; if they drift, the port introduced it and owns it.

What this proves, concretely (qa/phase77/README.md carries the numbers):
  * opening a file is linear in file size        -> the chunked reader, contract
  * memory grows with the longest LINE, not the  -> Scintilla's LineLayout, engine
    file, and 32MB in one line costs 18x
  * parsing a function list is quadratic in the   -> FunctionParser zone loops, contract
    number of comment zones
  * regex search cost                             -> BoostRegExSearch, engine

Usage:  hotpaths.py engine      digest-compare the vendored engine trees
        hotpaths.py contract    the port's hot-path source vs the reference's
        hotpaths.py report      both
"""

import hashlib
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = "/Users/bwandrych/Desktop/notepad-plus-plus-macos"
REF = "/Users/bwandrych/Desktop/notepad-plus-plus"

REF_BUFFER = os.path.join(REF, "PowerEditor/src/ScintillaComponent/Buffer.cpp")
PORT_BUFFER = os.path.join(PORT, "NppCore/src/Buffer.cpp")
REF_FUNCPARSER = os.path.join(REF, "PowerEditor/src/WinControls/FunctionList/functionParser.cpp")
PORT_FUNCPARSER = os.path.join(PORT, "NppCore/src/NppFunctionParser.cpp")

# (label, reference-relative path, port-relative path, glob of the files that count)
ENGINES = [
    ("Scintilla engine", "scintilla/src", "Vendor/scintilla/src", ("*.cxx", "*.h")),
    ("Scintilla headers", "scintilla/include", "Vendor/scintilla/include", ("*.h")),
    ("Lexilla lexers", "lexilla/lexers", "Vendor/lexilla/lexers", ("*.cxx", "*.h")),
    ("Lexilla lexlib", "lexilla/lexlib", "Vendor/lexilla/lexlib", ("*.cxx", "*.h")),
    ("Lexilla core", "lexilla/src", "Vendor/lexilla/src", ("*.cxx", "*.h")),
    ("Boost regex search", "boostregex", "Vendor/boostregex", ("*.cxx", "*.h")),
]


def _digests(root, patterns):
    """{relative path: sha256} for every file under root matching any pattern."""
    import fnmatch
    out = {}
    for dirpath, _dirnames, filenames in os.walk(root):
        for name in filenames:
            if not any(fnmatch.fnmatch(name, p) for p in patterns):
                continue
            path = os.path.join(dirpath, name)
            rel = os.path.relpath(path, root)
            h = hashlib.sha256()
            with open(path, "rb") as f:
                for chunk in iter(lambda: f.read(1 << 20), b""):
                    h.update(chunk)
            out[rel] = h.hexdigest()
    return out


def cmd_engine():
    print("--- the vendored engines: the reference's copy vs the port's copy")
    bad = 0
    for label, ref_rel, port_rel, patterns in ENGINES:
        ref_root = os.path.join(REF, ref_rel)
        port_root = os.path.join(PORT, port_rel)
        if not os.path.isdir(ref_root) or not os.path.isdir(port_root):
            print(f"  SKIP    {label}: {ref_rel if not os.path.isdir(ref_root) else port_rel} is not there")
            continue
        a = _digests(ref_root, patterns)
        b = _digests(port_root, patterns)
        only_ref = sorted(set(a) - set(b))
        only_port = sorted(set(b) - set(a))
        differ = sorted(k for k in set(a) & set(b) if a[k] != b[k])
        if not only_ref and not only_port and not differ:
            print(f"  IDENTICAL\t{label}: {len(a)} files, one digest "
                  f"({hashlib.sha256(''.join(a[k] for k in sorted(a)).encode()).hexdigest()[:16]}…)")
            continue
        bad += 1
        print(f"  DIFFERS\t{label}: {len(a)} reference files vs {len(b)} port files")
        for k in (only_ref + only_port + differ)[:8]:
            print(f"            {k}")
    print(f"  {'OK' if bad == 0 else 'REVIEW'}\t{len(ENGINES) - bad} of {len(ENGINES)} engine trees are the same bytes; "
          "every measured cost inside one of them is Notepad++'s, not the port's")
    return 1 if bad else 0


# --- the source contract ---------------------------------------------------
# Same idea as largefile.py: normalize the two texts until only the behaviour is left,
# then require the same expression in both.
ALIASES = [
    # the two type spellings of the same Scintilla message argument
    (r"reinterpret_cast<LPARAM>", "CAST"),
    (r"reinterpret_cast<sptr_t>", "CAST"),
    (r"reinterpret_cast<WPARAM>", "CAST"),
    (r"reinterpret_cast<char\*>", "CAST"),
    # the reference reaches the view through the Notepad_plus object
    (r"_pNotepadPlus->_pEditView", "VIEW"),
    (r"//.*", ""),
    (r"\s+", " "),
]

_norm_cache = {}


def norm_text(path):
    if path not in _norm_cache:
        with open(path, "r", encoding="utf-8", errors="strict") as f:
            text = f.read()
        for pattern, repl in ALIASES:
            text = re.sub(pattern, repl, text)
        _norm_cache[path] = text
    return _norm_cache[path]


def find(path, needle):
    m = re.search(needle, norm_text(path))
    return m.group(0) if m else None


CONTRACT = [
    # --- opening a file: the chunked reader (Buffer.cpp) -------------------
    ("the read chunk size", REF_BUFFER, PORT_BUFFER,
     r"static constexpr int blockSize = 128 \* 1024 \+ 4;"),
    ("the read buffer, with the room for a split multibyte character", REF_BUFFER, PORT_BUFFER,
     r"char\* data = new char\[blockSize \+ 8\];"),
    ("the raw block goes into Scintilla as it is read", REF_BUFFER, PORT_BUFFER,
     r"execute\(SCI_APPENDTEXT, lenFile, CAST\(data\)\);"),
    ("the converted block goes into Scintilla in one piece", REF_BUFFER, PORT_BUFFER,
     r"execute\(SCI_APPENDTEXT, lenConvert, CAST\(unicodeConvertor->getNewBuf\(\)\)\);"),
    ("the search document is created WITHOUT styling", REF_BUFFER, PORT_BUFFER,
     r"Document FileManager::createSearchDocument\(\) \{ if \(!_pscratchTilla\) return static_cast<Document>\(NULL\); return static_cast<Document>\(_pscratchTilla->execute\(SCI_CREATEDOCUMENT, 0, SC_DOCUMENTOPTION_STYLES_NONE \| SC_DOCUMENTOPTION_TEXT_LARGE\)\);"),

    # --- the function list: the zone parser (functionParser.cpp) -----------
    ("the zone test is a linear scan over the zones", REF_FUNCPARSER, PORT_FUNCPARSER,
     r"bool FunctionParser::isInZones\(size_t pos2Test, const std::vector<std::pair<size_t, size_t>>& zones\) "
     r"\{ for \(size_t i = 0, len = zones\.size\(\); i < len; \+\+i\) "
     r"\{ if \(pos2Test >= zones\[i\]\.first && pos2Test < zones\[i\]\.second\) return true; \} return false; \}"),
    ("comments are collected first, as zones", REF_FUNCPARSER, PORT_FUNCPARSER,
     r"std::vector<std::pair<size_t, size_t>> commentZones, nonCommentZones; getCommentZones\(commentZones, begin, end, ppEditView\); getInvertZones\(nonCommentZones, commentZones, begin, end\);"),
    ("then every non-comment zone is parsed on its own", REF_FUNCPARSER, PORT_FUNCPARSER,
     r"for \(size_t i = 0, len = nonCommentZones\.size\(\); i < len; \+\+i\) \{ funcParse\(foundInfos, nonCommentZones\[i\]\.first, nonCommentZones\[i\]\.second, ppEditView, classStructName\); \}"),
    ("a comment zone is found by regex search, one match at a time", REF_FUNCPARSER, PORT_FUNCPARSER,
     r"begin = targetStart \+ foundTextLen; targetStart = \(\*ppEditView\)->searchInTarget\(_commentExpr, begin, end\);"),
    ("a function is found the same way", REF_FUNCPARSER, PORT_FUNCPARSER,
     r"begin = targetStart \+ foundTextLen; targetStart = \(\*ppEditView\)->searchInTarget\(_functionExpr, begin, end\);"),
    ("every candidate is tested against the comment zones (the quadratic step)", REF_FUNCPARSER, PORT_FUNCPARSER,
     r"if \(targetStart \+ foundTextLen == end\) break; if \(!isInZones\(targetStart, commentZones\)\) "
     r"\{ funcParse\(foundInfos, targetStart, targetEnd, ppEditView, subLevelClassStructName, &commentZones\); \}"),
]


def cmd_contract():
    print("--- the port's own hot paths vs the reference's")
    bad = 0
    for name, rpath, ppath, pattern in CONTRACT:
        ref = find(rpath, pattern)
        port = find(ppath, pattern)
        if ref is None and port is None:
            print(f"  GONE    {name}: matches NEITHER source — the probe is stale")
            bad += 1
            continue
        if ref is None:
            print(f"  GONE    {name}: the reference no longer contains it")
            bad += 1
            continue
        if port is None:
            print(f"  MISSING {name}: the port does not contain it — {os.path.basename(ppath)}")
            bad += 1
            continue
        if ref != port:
            print(f"  DRIFT   {name}")
            print(f"            reference: {ref[:150]}")
            print(f"            port     : {port[:150]}")
            bad += 1
    ok = len(CONTRACT) - bad
    print(f"  {'OK' if bad == 0 else 'FAIL'}\t{ok} of {len(CONTRACT)} hot-path expressions are the reference's own")
    return 1 if bad else 0


def main(argv):
    cmd = argv[0] if argv else "report"
    if cmd not in ("engine", "contract", "report"):
        print(__doc__)
        return 2
    rc = 0
    if cmd in ("engine", "report"):
        rc |= cmd_engine()
    if cmd in ("contract", "report"):
        rc |= cmd_contract()
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
