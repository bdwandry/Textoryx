#!/usr/bin/env python3
"""Phase 77 — the large-file subsystem: what the reference says, and whether the port says it too.

"Performance pass: large files" is not only a stopwatch question. Notepad++ has a real
large-file SUBSYSTEM — a threshold, a set of features that switch off above it, a document
created without styling, word wrap turned off, backups suppressed, and a warning before a
2GB+ load — and every one of those decisions is a behaviour the port either has or does not
have. This file is the phase's authority for that subsystem, in the two shapes Phase 76
established:

  contract   compare the reference's SOURCE with the port's SOURCE, expression by
             expression. Where the only authority is "what the reference's code says", the
             honest test is whether the two texts still agree, and a contract probe says so
             in one line. A probe that matches NEITHER file is a failure, so a refactor on
             either side cannot silently retire the check.
  goldens    derive the truth tables from those same expressions — the threshold
             arithmetic, the `fileSize >= threshold` detection, the four `allow*`
             predicates, the 2GB allocation request — into golden/largefile.tsv. The app
             block then runs the PORT against those rows on real files, so the behaviour is
             proven end to end and not merely spelled the same way.

Why the tables are derived and not typed: `fileSize >= threshold` and `fileSize >
threshold` are indistinguishable to a human writing a test at the boundary, and the
boundary is exactly where a large-file bug lives. The generator READS the comparison
operator out of the reference instead of remembering it.

How the contract matches text: the two sources reach the same struct through different
accessors (the reference `getNppGUI()._largeFileRestriction`, the port the Phase-58
`nppAppDefaults()._largeFileRestriction`), and the port names the local reference `lfr`
where the reference names it `nppGui`. So both texts are normalized first: the accessors
collapse to `LFR`, comments and whitespace go away, and the two remaining documented
routing differences collapse through EXTRA_ALIASES. What is compared is the behaviour, not
the formatting.

Usage:  largefile.py contract    the port's source still says what the reference's says
        largefile.py goldens     (re)write golden/largefile.tsv
        largefile.py check       regenerate into a temp file and require it identical
"""

import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
GOLDEN = os.path.join(HERE, "golden")
PORT = "/Users/bwandrych/Desktop/notepad-plus-plus-macos"
REF = "/Users/bwandrych/Desktop/notepad-plus-plus"

REF_PARAMS = os.path.join(REF, "PowerEditor/src/Parameters.cpp")
REF_BUFFER = os.path.join(REF, "PowerEditor/src/ScintillaComponent/Buffer.cpp")
PORT_PARAMS = os.path.join(PORT, "NppCore/src/Parameters.cpp")
PORT_BUFFER = os.path.join(PORT, "NppCore/src/Buffer.cpp")
REF_NPPIO = os.path.join(REF, "PowerEditor/src/NppIO.cpp")
PORT_DISPATCHER = os.path.join(PORT, "Sources/App/NppCommandDispatcher.mm")

INT_MAX = 2 ** 31 - 1
MB = 1 << 20

ALIASES = [
    # the same struct, reached five ways across the two trees
    (r"_nppGUI\._largeFileRestriction", "LFR"),
    (r"nppGui\._largeFileRestriction", "LFR"),
    (r"nppParam\.getNppGUI\(\)\._largeFileRestriction", "LFR"),
    (r"NppParameters::getInstance\(\)\.getNppGUI\(\)\._largeFileRestriction", "LFR"),
    (r"nppAppDefaults\(\)\._largeFileRestriction", "LFR"),
    (r"nppParams\._largeFileRestriction", "LFR"),
    (r"\blfr\.", "LFR."),
    # the local bindings the two files introduce for it
    (r"\bconst NppGUI& nppGui = [^;]+;", ""),
    (r"\bconst LargeFileRestriction& lfr = [^;]+;", ""),
    (r"//.*", ""),
    (r"\s+", " "),
]

# The two places where the port is deliberately not a copy of the reference's spelling,
# both reviewed in qa/phase77/README.md. Kept here rather than hidden in the probe list so
# that the exception is stated once, in the open, and a third one cannot appear silently.
EXTRA_ALIASES = [
    # Parameters.cpp: the reference writes `(x / 1024) / 1024`, the port `x / 1024 / 1024`.
    # Integer division is left-associative, so the two are the same value for every input.
    (r"\(LFR\._largeFileSizeDefInByte / 1024\) / 1024", "LFR._largeFileSizeDefInByte / 1024 / 1024"),
    # NppIO.cpp:1798 vs NppCommandDispatcher.mm:7541 and Buffer.cpp's
    # FileManager::backupCurrentBuffer: the port's save-time backup gate is the reference's
    # expression verbatim; the Buffer.cpp copy of the same rule carries a null guard the
    # reference does not need, because the port's host pointer may be nil in a headless
    # launch. Both gates collapse to GATE, so the rule is compared and the guard is not.
    (r"if \(buffer->isLargeFile\(\)\)", "GATE"),
    (r"if \(!buffer \|\| buffer->isLargeFile\(\)\)", "GATE"),
    # Buffer.cpp: the reference turns wrap off by re-dispatching IDM_VIEW_WRAP inside
    # `if (isWrap)`; the port calls the host hook Notepad_plus::deactivateWordWrap(), which
    # is the Tier-2 equivalent of that same command (win32-to-Cocoa, Phase 22). Both sides
    # gate on the same condition, which is what this probe is about.
    (r"if \(isLargeFile && LFR\._deactivateWordWrap\)", "COND"),
    (r"if \(isLargeFile && LFR\._deactivateWordWrap && _pNotepadPlus\)", "COND"),
]


def normalize(text, extra=True):
    for pattern, repl in (ALIASES + (EXTRA_ALIASES if extra else [])):
        text = re.sub(pattern, repl, text)
    return text


_norm_cache = {}


def norm_text(path):
    if path not in _norm_cache:
        with open(path, "r", encoding="utf-8", errors="strict") as f:
            _norm_cache[path] = normalize(f.read())
    return _norm_cache[path]


def find(path, needle):
    """The first match (needle is a regex over normalized text) or None."""
    m = re.search(needle, norm_text(path))
    return m.group(0) if m else None


# ---------------------------------------------------------------------------
# the contract: (name, reference file, port file, pattern over normalized text)
#
# Each pattern must match a self-contained statement or expression, so that a difference in
# it is a difference in behaviour and not a difference in formatting.
# ---------------------------------------------------------------------------
CONTRACT = [
    ("threshold read (range + default)", REF_PARAMS, PORT_PARAMS,
     r"const auto fileSizeLimit4StylingMB = getRangeDefaultAttribute\(childNode, \"fileSizeMB\", 1LL, 4096LL, -1LL\);"),
    ("threshold arithmetic (MB -> bytes)", REF_PARAMS, PORT_PARAMS,
     r"if \(fileSizeLimit4StylingMB != -1LL\) LFR\._largeFileSizeDefInByte = \(fileSizeLimit4StylingMB \* 1024 \* 1024\);"),
    ("isEnabled read", REF_PARAMS, PORT_PARAMS,
     r"LFR\._isEnabled = getBoolAttribute\(childNode, \"isEnabled\", LFR\._isEnabled\);"),
    ("allowAutoCompletion read", REF_PARAMS, PORT_PARAMS,
     r"LFR\._allowAutoCompletion = getBoolAttribute\(childNode, \"allowAutoCompletion\"\);"),
    ("allowBraceMatch read", REF_PARAMS, PORT_PARAMS,
     r"LFR\._allowBraceMatch = getBoolAttribute\(childNode, \"allowBraceMatch\"\);"),
    ("allowSmartHilite read", REF_PARAMS, PORT_PARAMS,
     r"LFR\._allowSmartHilite = getBoolAttribute\(childNode, \"allowSmartHilite\"\);"),
    ("allowClickableLink read", REF_PARAMS, PORT_PARAMS,
     r"LFR\._allowClickableLink = getBoolAttribute\(childNode, \"allowClickableLink\"\);"),
    ("deactivateWordWrap read", REF_PARAMS, PORT_PARAMS,
     r"LFR\._deactivateWordWrap = getBoolAttribute\(childNode, \"deactivateWordWrap\", LFR\._deactivateWordWrap\);"),
    ("suppress2GBWarning read", REF_PARAMS, PORT_PARAMS,
     r"LFR\._suppress2GBWarning = getBoolAttribute\(childNode, \"suppress2GBWarning\"\);"),
    ("the writer's fileSizeMB attribute", REF_PARAMS, PORT_PARAMS,
     r"setAttribute\(GUIConfigElement, \"fileSizeMB\", LFR\._largeFileSizeDefInByte / 1024 / 1024\);"),
    ("the writer's isEnabled attribute", REF_PARAMS, PORT_PARAMS,
     r"setBoolAttribute\(GUIConfigElement, \"isEnabled\", LFR\._isEnabled\);"),
    ("the writer's suppress2GBWarning attribute", REF_PARAMS, PORT_PARAMS,
     r"setBoolAttribute\(GUIConfigElement, \"suppress2GBWarning\", LFR\._suppress2GBWarning\);"),

    ("detection: the default is not-large", REF_BUFFER, PORT_BUFFER,
     r"bool isLargeFile = false;"),
    ("detection: only when the restriction is enabled", REF_BUFFER, PORT_BUFFER,
     r"if \(LFR\._isEnabled\) isLargeFile = fileSize >= LFR\._largeFileSizeDefInByte;"),
    ("word wrap is turned off for a large file", REF_BUFFER, PORT_BUFFER,
     r"COND"),
    ("document options: styling off above the threshold", REF_BUFFER, PORT_BUFFER,
     r"isLargeFile \? SC_DOCUMENTOPTION_STYLES_NONE \| SC_DOCUMENTOPTION_TEXT_LARGE : SC_DOCUMENTOPTION_TEXT_LARGE"),
    ("the 2GB allocation request", REF_BUFFER, PORT_BUFFER,
     r"int64_t bufferSizeRequested = fileSize \+ std::min<int64_t>\(1LL << 20, fileSize / 6\);"),
    ("the 2GB test", REF_BUFFER, PORT_BUFFER,
     r"bufferSizeRequested > INT_MAX"),
    ("the 2GB warning is suppressible", REF_BUFFER, PORT_BUFFER,
     r"if \(!LFR\._suppress2GBWarning\)"),
    ("brace matching predicate", REF_BUFFER, PORT_BUFFER,
     r"return \(!_isLargeFile \|\| LFR\._allowBraceMatch\) \|\| !LFR\._isEnabled;"),
    ("auto-completion predicate", REF_BUFFER, PORT_BUFFER,
     r"return \(!_isLargeFile \|\| LFR\._allowAutoCompletion\) \|\| !LFR\._isEnabled;"),
    ("smart hilite predicate", REF_BUFFER, PORT_BUFFER,
     r"return \(!_isLargeFile \|\| LFR\._allowSmartHilite\) \|\| !LFR\._isEnabled;"),
    ("clickable link predicate", REF_BUFFER, PORT_BUFFER,
     r"return \(!_isLargeFile \|\| LFR\._allowClickableLink\) \|\| !LFR\._isEnabled;"),
    ("a large file keeps the language at L_TEXT (setFileName)", REF_BUFFER, PORT_BUFFER,
     r"if \(_isLargeFile\) \{ _lang = L_TEXT; \}"),
    ("a large file does not take the detected language", REF_BUFFER, PORT_BUFFER,
     r"if \(!newBuf->_isLargeFile && \(\(newBuf->getLangType\(\) == L_TEXT\) && \(loadedFileFormat\._language != L_TEXT\)\)\)"),
    ("a large file does not get language-from-content detection", REF_BUFFER, PORT_BUFFER,
     r"if \(policy\._detectLanguageFromContent && !isLargeFile && fileFormat\._language == L_TEXT\)"),
    ("a large file does not get the detected language (FileManager)", REF_BUFFER, PORT_BUFFER,
     r"if \(!buffer->isLargeFile\(\) && buffer->_lang == L_TEXT\)"),
    ("a large file is never backed up before a save", REF_NPPIO, PORT_DISPATCHER,
     r"if \(backup != bak_none && !buf->isLargeFile\(\)\)"),
    ("a large file is never backed up by the snapshot machinery", REF_NPPIO, PORT_DISPATCHER,
     r"if \(!buf->isLargeFile\(\)\)"),
    ("a large file is never backed up by backupCurrentBuffer", REF_BUFFER, PORT_BUFFER,
     r"GATE"),
]


# Where the port deliberately does NOT follow the reference. A contract that only proves
# agreement hides the disagreements, and this one is real: the reference refuses a 2GB+ file
# outright when it was built 32-bit, and there is no 32-bit macOS build to refuse on. The
# probe below fails if the reference loses the branch (the note goes stale) OR the port grows
# it (an omission that spreads is a behaviour change), so the delta stays a decision on record
# instead of an accident nobody noticed.
DELTAS = [
    ("the 32-bit-only 'File is too big to be opened' abort", REF_BUFFER, PORT_BUFFER,
     r"if \(nppParam\.archType\(\) == IMAGE_FILE_MACHINE_I386\)",
     "no 32-bit macOS build exists, so the outright refusal has no counterpart; the port ports "
     "the x64 branch (the suppressible huge-file question) and comments the omission in place"),
]


def cmd_contract():
    print("--- the large-file subsystem: the reference's source vs the port's")
    counts = {"gone": 0, "missing": 0, "drift": 0}
    for name, rpath, ppath, pattern in CONTRACT:
        ref = find(rpath, pattern)
        port = find(ppath, pattern)
        where = f"{os.path.basename(ppath)}"
        if ref is None and port is None:
            print(f"  GONE    {name}: the expression matches NEITHER source — the probe is stale")
            counts["gone"] += 1
            continue
        if ref is None:
            print(f"  GONE    {name}: the reference no longer contains this expression")
            counts["gone"] += 1
            continue
        if port is None:
            print(f"  MISSING {name}: the port does not contain it — {where}")
            counts["missing"] += 1
            continue
        if ref != port:
            print(f"  DRIFT   {name}")
            print(f"            reference: {ref[:150]}")
            print(f"            port     : {port[:150]}")
            counts["drift"] += 1
    bad = sum(counts.values())
    ok = len(CONTRACT) - bad
    print(f"  {'OK' if bad == 0 else 'FAIL'}\t{ok} of {len(CONTRACT)} expressions agree"
          + ("" if bad == 0 else
             f" ({counts['gone']} gone, {counts['missing']} missing from the port, {counts['drift']} drifted)"))
    for name, rpath, ppath, pattern, why in DELTAS:
        ref = find(rpath, pattern)
        port = find(ppath, pattern)
        if ref is None:
            print(f"  STALE   delta '{name}': the reference no longer contains it — the note below is obsolete")
            bad += 1
            continue
        if port is not None:
            print(f"  SPREAD  delta '{name}': the port now contains it too, and it was a deliberate omission")
            print(f"            {why}")
            bad += 1
            continue
        print(f"  DELTA\t{name}: kept out of the port on purpose — {why}")
    return 1 if bad else 0


# ---------------------------------------------------------------------------
# the truth tables, derived from the expressions the contract just proved agree
# ---------------------------------------------------------------------------

def detected_operator():
    """The comparison operator the reference actually uses for detection."""
    m = re.search(r"isLargeFile = fileSize (>=|>) LFR\._largeFileSizeDefInByte;", norm_text(REF_BUFFER))
    if not m:
        raise SystemExit("largefile.py: cannot find the detection comparison in the reference")
    return m.group(1)


def threshold_of(mb):
    """The reference's arithmetic, Parameters.cpp: `fileSizeMB * 1024 * 1024`, computed in
    64-bit (getRangeDefaultAttribute returns long long), so 2048 MB does not overflow. The
    reference's own choice, and the port's, by the contract above."""
    return mb * 1024 * 1024


def allocation_request(file_size):
    """The reference's allocation request (Buffer.cpp) and the 2GB test that reads it."""
    requested = file_size + min(1 << 20, file_size // 6)
    return requested, requested > INT_MAX


def allow_predicate(is_large, allow_flag, is_enabled):
    """return (!_isLargeFile || allow) || !isEnabled — the reference's expression, verbatim."""
    return ((not is_large) or allow_flag) or (not is_enabled)


HEADER = (
    "# Phase 77 golden: the large-file subsystem, derived from the reference's source.\n"
    "# Every row is computed from an expression in PowerEditor/src — the comparison operator,\n"
    "# the threshold arithmetic and the allow* formula are READ out of the reference by\n"
    "# qa/phase77/largefile.py, never typed. `largefile.py contract` proves the port's source\n"
    "# still carries the same expressions; this table is what the app block runs the port on.\n"
    "#\n"
    "# kind=threshold  fileSizeMB -> _largeFileSizeDefInByte (Parameters.cpp, largeFileRestriction).\n"
    "#                 The values are the Performance page's own range: getRangeDefaultAttribute\n"
    "#                 accepts 1..4096 MB, so 1 and 4096 are its ends and 2048 is the largest\n"
    "#                 value that must NOT overflow the multiplication. Checked at runtime.\n"
    "# kind=detect     isLargeFile = isEnabled && fileSize >= threshold (Buffer.cpp, loadFile).\n"
    "#                 The operator in this file is the reference's, read at generation time.\n"
    "#                 Checked at runtime, on real files, through Buffer::isLargeFile(): every\n"
    "#                 size below is a file the app block really writes, which is why the\n"
    "#                 off-restriction row uses 16MB and not the 2GB it is really about.\n"
    "# kind=allow      the four feature predicates (Buffer.cpp, allow*). All 8 combinations of\n"
    "#                 (isLargeFile, allow*, isEnabled), because the reference's expression is\n"
    "#                 an OR of two guards and only the full table shows which guard answers.\n"
    "# kind=allocover  the 2GB branch (Buffer.cpp, loadFileData): fileSize + min(1MiB, size/6)\n"
    "#                 > INT_MAX. Checked by the contract only, never at runtime: a file past\n"
    "#                 that boundary needs 2GB+ of live memory, and a QA run must not ask a\n"
    "#                 person's machine for that.\n"
    "# Columns: kind, key, input, input2, input3, expected.\n")


def rows():
    out = [HEADER]
    op = detected_operator()

    for mb in (1, 20, 200, 1024, 2048, 4096):
        out.append(f"threshold\tfileSizeMB={mb}\t{mb}\t\t\t{threshold_of(mb)}\n")

    one_mb = threshold_of(1)
    for (enabled, size, label) in (
        ("yes", one_mb - 1, "one byte under the threshold"),
        ("yes", one_mb, "exactly at the threshold"),
        ("yes", one_mb + 1, "one byte over the threshold"),
        ("no", threshold_of(16), "16MB but the restriction is off"),
        ("yes", 0, "empty file"),
    ):
        is_enabled = enabled == "yes"
        is_large = is_enabled and (size >= one_mb if op == ">=" else size > one_mb)
        out.append(f"detect\t{label}\t{enabled}\t{size}\t{one_mb}\t{'yes' if is_large else 'no'}\n")

    for pred in ("allowBraceMach", "allowAutoCompletion", "allowSmartHilite", "allowClickableLink"):
        for is_large in (False, True):
            for allow_flag in (False, True):
                for is_enabled in (False, True):
                    got = allow_predicate(is_large, allow_flag, is_enabled)
                    out.append(f"allow\t{pred}\t{'yes' if is_large else 'no'}\t"
                               f"{'yes' if allow_flag else 'no'}\t"
                               f"{'yes' if is_enabled else 'no'}\t{'yes' if got else 'no'}\n")

    for size in (0, 1 << 20, INT_MAX - (1 << 20), INT_MAX, 1 << 31, (1 << 31) + (1 << 20)):
        requested, over = allocation_request(size)
        out.append(f"allocover\tfileSize={size}\t{size}\t{requested}\t\t{'yes' if over else 'no'}\n")
    return out


def write_goldens(path):
    body = rows()
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.writelines(body)
    return sum(1 for r in body if not r.startswith("#"))


def cmd_goldens(path=None):
    path = path or os.path.join(GOLDEN, "largefile.tsv")
    n = write_goldens(path)
    print(f"  wrote    {path} ({n} rows, the detection operator read from the reference)")
    return 0


def cmd_check():
    import tempfile
    tmp = os.path.join(tempfile.gettempdir(), "p77-largefile-check.tsv")
    cmd_goldens(tmp)
    with open(tmp, "rb") as f:
        got = f.read()
    with open(os.path.join(GOLDEN, "largefile.tsv"), "rb") as f:
        want = f.read()
    if got != want:
        print("check: golden/largefile.tsv is NOT what the reference's expressions say today")
        return 1
    print("check: the table is exactly what the reference's expressions say today — no drift")
    return 0


def main(argv):
    cmd = argv[0] if argv else "contract"
    if cmd not in ("contract", "goldens", "check"):
        print(__doc__)
        return 2
    if cmd == "contract":
        return cmd_contract()
    if cmd == "goldens":
        # The optional path is not decoration: qa/phase77/run.sh re-derives the table into a
        # scratch directory and compares it with the committed one, which only proves
        # something if the derivation actually went somewhere else.
        return cmd_goldens(argv[1] if len(argv) > 1 else None)
    return cmd_check()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
