#!/usr/bin/env python3
"""add_source_to_project.py — put a new source file into project.pbxproj.

This project has no `PBXFileSystemSynchronizedRootGroup` (checked: 0 occurrences),
so every file is listed by hand in four places:

    PBXFileReference   the file itself
    PBXBuildFile       the link from file to build phase, for compilable sources
    a PBXGroup         so it appears in the navigator
    the Sources phase  so it actually gets compiled

Missing any of the four fails in a different, easy-to-miss way: no FileReference
means Xcode shows nothing; no Sources entry means the file looks fine in the
editor and the link then fails with "_OBJC_CLASS_$_NppChromeAccessibility
undefined", which reads like a code bug and is a bookkeeping bug.

Two things this project's shape makes easy to get wrong, both found the hard way:

  * The project has **nine** targets and nine Sources phases. Appending to, or
    searching globally for, "the Sources phase" can land an app-only file in a
    plugin target, which then fails to compile it (a plugin does not link AppKit
    the way the shell does). The phase is therefore chosen from a *sibling*: the
    phase that already compiles another file of the same directory. That is also
    the right answer semantically — a file in Sources/App belongs to whatever
    target Sources/App belongs to.
  * The sections are sorted, and by different keys: the two object sections by
    UUID, the group children and the Sources phase entries by file name. The
    script follows each convention rather than appending, so the next
    human-readable diff stays small.

The group is found, not guessed: whichever group already lists a file of the new
file's directory is the one that represents that directory, whatever the project's
nesting happens to be.

Usage:
    tools/add_source_to_project.py Sources/App/NppChromeAccessibility.h \\
                                   Sources/App/NppChromeAccessibility.mm
    tools/add_source_to_project.py --dry-run <file> ...
"""

import argparse
import os
import re
import sys
import uuid

PBXPROJ = "NotepadPlusPlus.xcodeproj/project.pbxproj"

# Extensions the Sources phase compiles, and the lastKnownFileType Xcode uses.
KINDS = {
    ".mm": "sourcecode.cpp.objcpp",
    ".m": "sourcecode.cpp.objcpp",
    ".c": "sourcecode.c.c",
    ".cc": "sourcecode.cpp.cpp",
    ".cpp": "sourcecode.cpp.cpp",
    ".cxx": "sourcecode.cpp.cpp",
    ".h": "sourcecode.c.h",
    ".hpp": "sourcecode.c.h",
    ".swift": "sourcecode.swift",
}
COMPILED = {".mm", ".m", ".c", ".cc", ".cpp", ".cxx", ".swift"}

CHILD = re.compile(r"^\s+[0-9A-F]{24} /\* (.+?) \*/,$")
SRC_ENTRY = re.compile(r"^\s+[0-9A-F]{24} /\* (.+?) in Sources \*/,$")


def new_uuid(text):
    """A 24-hex-uppercase id, exactly the form Xcode itself writes."""
    return uuid.uuid5(uuid.NAMESPACE_URL, "npp-port/" + text).hex.upper()[:24]


def group_headers(lines):
    """name -> the line index of the `children = (` header it appears under."""
    out, cur = {}, None
    for i, ln in enumerate(lines):
        if re.match(r"^\s*children = \($", ln):
            cur = i
        elif cur is not None:
            m = CHILD.match(ln)
            if m:
                out.setdefault(m.group(1), cur)
            elif re.match(r"^\s*\);\s*$", ln):
                cur = None
    return out


def group_children(lines, header):
    """The names listed under one `children = (` header, in order."""
    names = []
    for j in range(header + 1, len(lines)):
        if re.match(r"^\s*\);\s*$", lines[j]):
            break
        m = CHILD.match(lines[j])
        if m:
            names.append(m.group(1))
    return names


def sources_phase_of(lines, sibling):
    """(start, end) of the Sources phase that compiles `sibling`, or None.

    Exactly one entry is required: a file compiled by two targets says nothing
    about which one a new file of that directory belongs to, and guessing is
    what puts an app file in a plugin."""
    pat = re.compile(r"^\s+[0-9A-F]{24} /\* %s in Sources \*/,$" % re.escape(sibling))
    hits = [j for j, ln in enumerate(lines) if pat.match(ln)]
    if len(hits) != 1:
        return None
    j = hits[0]
    while not re.match(r"^\s*files = \($", lines[j]):
        j -= 1
    k = hits[0]
    while not re.match(r"^\s*\);\s*$", lines[k]):
        k += 1
    return (j, k)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("files", nargs="+")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    if not os.path.exists(PBXPROJ):
        sys.exit(f"{PBXPROJ} not found — run from the project root")
    out = open(PBXPROJ, encoding="utf-8").read().split("\n")
    text = "\n".join(out)
    used = set(re.findall(r"\b[0-9A-F]{24}\b", text))

    todo = []
    for rel in args.files:
        rel = rel.strip()
        if not os.path.exists(rel):
            sys.exit(f"{rel}: no such file")
        base = os.path.basename(rel)
        ext = os.path.splitext(base)[1]
        if ext not in KINDS:
            sys.exit(f"{rel}: unknown extension {ext!r}")
        if re.search(r"path = %s; sourceTree" % re.escape(base), text):
            print(f"  {base}: already in the project, skipped")
            continue
        todo.append((rel, base, ext))
    if not todo:
        return

    groups = group_headers(out)

    for rel, base, ext in todo:
        fr_id, bf_id = new_uuid("file/" + rel), new_uuid("build/" + rel)
        while fr_id in used or bf_id in used:
            fr_id, bf_id = new_uuid(fr_id), new_uuid(bf_id)
        used.update((fr_id, bf_id))

        # The group of this directory, and a sibling that is already compiled.
        d = os.path.dirname(rel)
        header = None
        for sib in sorted(os.listdir(d)):
            if sib in groups:
                header = groups[sib]
                break
        if header is None:
            sys.exit(f"{rel}: no group lists any file of {d}/ — add the group first")
        sibs = [n for n in group_children(out, header)
                if os.path.splitext(n)[1] in COMPILED and os.path.exists(os.path.join(d, n))]
        phase = None
        for sib in sibs:
            phase = sources_phase_of(out, sib)
            if phase:
                break
        if ext in COMPILED and phase is None:
            sys.exit(f"{rel}: no sibling of {d}/ is compiled by exactly one target — "
                     f"refusing to guess a target")

        inserts = [("\t\t%s /* %s */ = {isa = PBXFileReference; lastKnownFileType = %s; "
                    "path = %s; sourceTree = \"<group>\"; };" % (fr_id, base, KINDS[ext], base),
                    "PBXFileReference", fr_id, None)]
        if ext in COMPILED:
            inserts.append(("\t\t%s /* %s in Sources */ = {isa = PBXBuildFile; fileRef = %s "
                            "/* %s */; };" % (bf_id, base, fr_id, base),
                            "PBXBuildFile", bf_id, None))
            inserts.append(("\t\t\t\t%s /* %s in Sources */," % (bf_id, base),
                            "SOURCES", base, phase))
        inserts.append(("\t\t\t\t%s /* %s */," % (fr_id, base), "GROUP", base, header))

        # One insertion at a time, re-scanning each time: an 8 000-line pbxproj is
        # cheap to scan and a saved line-number list goes stale as soon as the
        # first insertion shifts everything below it.
        for line, kind, key, span in inserts:
            if kind == "GROUP":
                lo, hi = span, len(out)      # span is the group's children header
            else:
                lo, hi = span if span else (0, len(out))
            at = None
            for j in range(lo + 1, hi):
                if kind == "GROUP" and re.match(r"^\s*\);\s*$", out[j]):
                    at = j
                    break
                m = (CHILD if kind in ("GROUP",) else SRC_ENTRY).match(out[j]) \
                    if kind in ("GROUP", "SOURCES") else \
                    re.match(r"^\t\t([0-9A-F]{24}) /\* .* \*/ = \{isa = " + kind + ";", out[j])
                if m and m.group(1) > key:
                    at = j
                    break
            if at is None:
                sys.exit(f"{rel}: {kind} insertion point not found")
            out.insert(at, line)

        print(f"  + {base}  (fileRef {fr_id}"
              + (f", buildFile {bf_id}, Sources phase lines {phase[0]}-{phase[1]}"
                 if ext in COMPILED else "") + ")")

    if args.dry_run:
        print("--dry-run: project.pbxproj unchanged")
        return
    open(PBXPROJ, "w", encoding="utf-8").write("\n".join(out))
    print(f"wrote {PBXPROJ}")


if __name__ == "__main__":
    main()
