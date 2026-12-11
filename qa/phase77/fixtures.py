#!/usr/bin/env python3
"""Phase 77 — the performance fixtures, and the manifest that makes them repeatable.

Performance numbers are only comparable if the input is identical every time, so every
fixture here is generated from a fixed seed with a fixed alphabet, and `fixtures.py
manifest` records the size and SHA-256 of each one in `golden/fixtures.tsv`. The harness
regenerates the set, re-hashes it and refuses to measure anything whose digest moved: a
benchmark whose input changed is not the same benchmark, and a slower number on a bigger
file is the kind of false finding that wastes a phase.

The shapes are not decoration. Each one targets a different cost inside Scintilla and
inside the port:

  tiny.txt        the floor — everything below is measured against this launch cost
  small.txt       1 MB, ordinary lines: the file a person actually double-clicks
  mid.txt         16 MB: the point where a naive O(n^2) loader stops being deniable
  big.txt         64 MB: the same shape, four times the bytes, for the linearity ratio
  manylines.txt   2 000 000 lines of ~18 bytes: Scintilla's per-LINE cost (its line
                  index, the fold/margin arrays, the line-number margin width)
  oneline.txt     32 MB in ONE line: Scintilla's per-LINE-LAYOUT cost — the same bytes
                  as longlines.txt, which is cheap, so the two together say which of
                  the two costs the engine is paying
  longlines.txt   32 MB in 1 023 lines of 32 KB: the control for the row above
  utf8.txt        16 MB of multibyte text: the byte/character divergence the search
                  engine, the caret and the status bar all have to live with
  ansi.txt        16 MB in CP1252 with CRLF: the one load path that is not a
                  pass-through — every block goes through iconv (Phase 76 proved which
                  iconv table, Phase 77 measures what that table costs)

Usage:  fixtures.py generate [dir]     write the set (default /tmp/p77-fx) + the manifest
        fixtures.py manifest [dir]     write golden/fixtures.tsv for that set
        fixtures.py verify  [dir]      re-hash and compare with golden/fixtures.tsv
        fixtures.py reproduce [dir]    regenerate, then verify — and never touch the manifest
"""

import hashlib
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
GOLDEN = os.path.join(HERE, "golden")
DEFAULT_DIR = "/tmp/p77-fx"

MB = 1 << 20

# The word pool is fixed and ASCII on purpose: the byte count of a generated line must
# not depend on the locale, on the platform's line ending, or on anything else about the
# machine that runs this.
WORDS = ("alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron "
         "pi rho sigma tau upsilon phi chi psi omega").split()


def _lines(path, target_bytes, words_per_line):
    """Deterministic lorem-ish lines until the file reaches target_bytes."""
    import random
    rng = random.Random(20261209)          # fixed seed: the bytes are the contract
    written = 0
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        while written < target_bytes:
            line = " ".join(rng.choice(WORDS) for _ in range(words_per_line)) + "\n"
            f.write(line)
            written += len(line.encode("utf-8"))
    return os.path.getsize(path)


def build(target):
    """Create every fixture. Returns {name: size}."""
    os.makedirs(target, exist_ok=True)
    out = {}

    with open(os.path.join(target, "tiny.txt"), "w", newline="\n") as f:
        f.write("Normal text file\n")
    out["tiny.txt"] = os.path.getsize(os.path.join(target, "tiny.txt"))

    out["small.txt"] = _lines(os.path.join(target, "small.txt"), 1 * MB, 5)
    out["mid.txt"] = _lines(os.path.join(target, "mid.txt"), 16 * MB, 5)
    out["big.txt"] = _lines(os.path.join(target, "big.txt"), 64 * MB, 5)

    with open(os.path.join(target, "manylines.txt"), "w", newline="\n") as f:
        for i in range(2_000_000):
            f.write(f"line {i} value\n")
    out["manylines.txt"] = os.path.getsize(os.path.join(target, "manylines.txt"))

    with open(os.path.join(target, "oneline.txt"), "w", newline="\n") as f:
        f.write("x" * (32 * MB))
    out["oneline.txt"] = os.path.getsize(os.path.join(target, "oneline.txt"))

    with open(os.path.join(target, "longlines.txt"), "w", newline="\n") as f:
        for _ in range(1023):
            f.write("y" * 32768 + "\n")
    out["longlines.txt"] = os.path.getsize(os.path.join(target, "longlines.txt"))

    with open(os.path.join(target, "utf8.txt"), "w", encoding="utf-8", newline="\n") as f:
        corpus = "日本語のテキスト αβγδ ёжик café naïve → ✓\n"
        written = 0
        while written < 16 * MB:
            f.write(corpus)
            written += len(corpus.encode("utf-8"))
    out["utf8.txt"] = os.path.getsize(os.path.join(target, "utf8.txt"))

    with open(os.path.join(target, "ansi.txt"), "wb") as f:
        body = b"Lorem ipsum dolor sit amet, consectetur adipiscing elit.\r\n"
        f.write(body * ((16 * MB) // len(body)))
    out["ansi.txt"] = os.path.getsize(os.path.join(target, "ansi.txt"))

    return out


def digest(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


HEADER = ("# Phase 77 golden: the performance fixtures and their digests.\n"
          "# Generated by qa/phase77/fixtures.py — never hand-edited. A benchmark whose\n"
          "# input changed is a different benchmark, so the harness refuses to compare\n"
          "# numbers across a digest change. Columns: fixture, bytes, sha256.\n")


def write_manifest(target, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    rows = [HEADER]
    for name in sorted(os.listdir(target)):
        p = os.path.join(target, name)
        if not os.path.isfile(p):
            continue
        rows.append(f"{name}\t{os.path.getsize(p)}\t{digest(p)}\n")
    with open(path, "w", encoding="utf-8") as f:
        f.writelines(rows)
    return len(rows) - 1


def cmd_manifest(target, path):
    n = write_manifest(target, path)
    print(f"  wrote    {path} ({n} fixtures)")
    return 0


def cmd_verify(target, path):
    want = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            if line.startswith("#") or not line.strip():
                continue
            name, size, sha = line.rstrip("\n").split("\t")
            want[name] = (int(size), sha)
    bad = 0
    for name, (size, sha) in sorted(want.items()):
        p = os.path.join(target, name)
        if not os.path.exists(p):
            print(f"  MISSING {name}")
            bad += 1
            continue
        got = (os.path.getsize(p), digest(p))
        if got != (size, sha):
            print(f"  DRIFT   {name}: {got[0]} bytes {got[1][:16]}…, the manifest says {size} {sha[:16]}…")
            bad += 1
    if bad:
        print(f"verify: {bad} fixture(s) differ from the manifest — regenerate before measuring")
        return 1
    print(f"  OK      {len(want)} fixtures, every digest exactly what golden/fixtures.tsv says")
    return 0


def cmd_reproduce(target):
    """Regenerate the whole set and verify it against the committed manifest, WITHOUT
    rewriting that manifest: this is what a harness calls, and a harness that could rewrite
    its own answer key would not be testing anything."""
    build(target)
    return cmd_verify(target, os.path.join(GOLDEN, "fixtures.tsv"))


def main(argv):
    cmd = argv[0] if argv else "generate"
    if cmd not in ("generate", "manifest", "verify", "reproduce"):
        print(__doc__)
        return 2
    target = argv[1] if len(argv) > 1 else DEFAULT_DIR
    manifest = os.path.join(GOLDEN, "fixtures.tsv")
    if cmd == "generate":
        sizes = build(target)
        for name in sorted(sizes):
            print(f"  {name:<14} {sizes[name]:>10} bytes")
        return cmd_manifest(target, manifest)
    if cmd == "manifest":
        return cmd_manifest(target, manifest)
    if cmd == "reproduce":
        return cmd_reproduce(target)
    return cmd_verify(target, manifest)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
