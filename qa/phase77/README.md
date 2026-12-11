# Phase 77 — performance: large files, memory, startup

Phase 77 is the phase that carries a stopwatch instead of a screenshot. It measures the
Release build, holds the numbers to budgets, and — the part that actually matters — says for
every cost **who owns it**. A performance pass that only records numbers produces a list of
apparent defects that are Notepad++'s own behaviour, and "fixing" one of those either changes
behaviour the reference defines or edits `scintilla/`, which AGENTS.md forbids.

```
qa/phase77/
  run.sh            the harness: 8 steps, sandboxed, witnessed
  fixtures.py       the eight measured files + golden/fixtures.tsv (sizes + SHA-256)
  largefile.py      the large-file subsystem: 30 source-contract probes + derived goldens
  hotpaths.py       the vendored engines, by digest; the port's own hot paths, by contract
  perf.py           the measurement matrix + golden/budget.tsv, held every run
  golden/
    fixtures.tsv    every fixture: bytes, sha256
    largefile.tsv   49 rows: 6 threshold, 5 detect, 32 allow, 6 2GB-boundary
    budget.tsv      14 budgets: 12 asserted, 2 documented engine costs
```

## What the reference does about large files, and whether the port does it too

The large-file logic (`largeFileRestriction`, `_isLargeFile`, the four `allow*()` predicates,
`SC_DOCUMENTOPTION_STYLES_NONE`, `deactivateWordWrap`, the 2GB warning, `-loadingTime`) was
already ported, in Phases 20/22/21. So this phase does not add that logic — it **proves** it,
in the two shapes Phase 76 established:

`largefile.py contract` compares the reference's source with the port's, expression by
expression, after normalizing away the two trees' different accessors
(`getNppGUI()._largeFileRestriction` vs the Phase-58 `nppAppDefaults()._largeFileRestriction`)
and comments. **30 of 30 agree.** Two differences are stated in `EXTRA_ALIASES` rather than
hidden in a regex:

| the reference | the port | why it is not a defect |
|---|---|---|
| `(x / 1024) / 1024` | `x / 1024 / 1024` | integer division is left-associative: same value for every input |
| `if (isWrap) command(IDM_VIEW_WRAP)` | `_pNotepadPlus->deactivateWordWrap()` | the Tier-2 equivalent of that same command (win32 → Cocoa, Phase 22); both gate on the same condition |
| `if (buffer->isLargeFile())` | `if (!buffer \|\| buffer->isLargeFile())` | the port's host pointer may be nil in a headless launch; the rule compared is the same |

`golden/largefile.tsv` is then **derived** from those expressions, not typed. The generator
READS the comparison operator out of `Buffer.cpp` — `isLargeFile = fileSize >= threshold` —
because `>=` and `>` are indistinguishable to a human writing a test at the boundary, and the
boundary is exactly where a large-file bug lives. `run.sh largefile` re-derives the table and
requires it byte-identical, and re-reads the operator out of the port.

The app block (`-runPhase77SelfTests:`, gated on `NPP_QA_P77_GOLDEN`) runs the port against
that table on real files. **54 checks:**

| rows | what the port is asked |
|---|---|
| 6 | the six `fileSizeMB` values the Performance spinner offers (1/20/200/1024/2048/4096) become the right byte count — 2048 and 4096 are there because `getRangeDefaultAttribute` returns `long long` and a careless `int` would overflow |
| 2 | the writer puts `fileSizeMB` and `suppress2GBWarning` back the way the reader reads them, across a restart |
| 5 | 1 048 575 / 1 048 576 / 1 048 577 bytes, an empty file, and 16 MB with the restriction off — through `Buffer::isLargeFile()`, on files of exactly those sizes |
| 4 | the consequences: the document really is created with `SC_DOCUMENTOPTION_STYLES_NONE`, word wrap really is turned off (so the block turns it on first, or the check would prove nothing), the language stays Normal Text, all four `allow*()` predicates are off |
| 4 | `NppIO.cpp:1798`'s backup gate: saving a large file writes **no** backup, while the same save on a small file writes exactly one — the gate is the file, not the setting |
| 32 | the full truth table of `(!_isLargeFile \|\| allow) \|\| !isEnabled` for all four predicates |
| 1 | the six 2GB-boundary rows still follow `fileSize + min(1MiB, size/6) > INT_MAX` — checked as arithmetic in C++, never by opening a 2GB file: a QA run has no right to ask a person's machine for 2GB+ of live memory |

Suite totals, pinned by `run.sh`: **199 / 159 / 3556** with both corpora,
**199 / 159 / 3511** with this phase's alone, **199 / 159 / 3457** with neither — the corpus is
additive, and every earlier harness keeps the number it was written against.

## The measurement matrix

Release bundle (`build/DerivedData/Build/Products/Release` — the one product directory the
project pins, so the Xcode build button puts it there too), 3 launches per subject, median. The Debug bundle
the suite family uses is `-O0` and measures the absence of optimization, so `perf.py` refuses
it. Wine is never timed: a second `notepad++.exe` would steal focus and put windows on the
user's screen, and its numbers would not be the authority — the reference's *source* is.

The work of opening a file is `loading_cmdline_s`, the phase the reference itself measures
(`-loadingTime`), not the wall time until the window appears, which carries the ~0.28 s launch
floor. Memory is always the **marginal** cost over the empty launch: an idle window already
holds ~156 MB, and a factor that counted that would report that a 1 MB file costs 159× its own
size.

| subject | size | open work | RSS | marginal RSS per file byte |
|---|---|---|---|---|
| (empty launch) | — | — | 156 MB | — (init 0.169 s) |
| tiny.txt | 17 B | 0.001 s | 140 MB | — |
| small.txt | 1 MB | 0.004 s | 144 MB | — |
| mid.txt | 16 MB | 0.046 s | 194 MB | 2.4× |
| big.txt | 64 MB | 0.176 s | 380 MB | 3.5× |
| manylines.txt | 35.2 MB / 2 000 000 lines | 0.090 s | 301 MB | 4.1× |
| longlines.txt | 32 MB / 1 023 × 32 KB lines | 0.076 s | 225 MB | 2.2× |
| oneline.txt | 32 MB / **one** line | 0.087 s | 732 MB | **18.0×** |
| utf8.txt | 16 MB multibyte | 0.083 s | 182 MB | 1.6× |
| ansi.txt | 16 MB CP1252 CRLF | 0.041 s | 198 MB | 2.6× |

Session restore, the reference's own `loadLastSession()`: 25 tabs 0.018 s, 200 tabs 0.175 s,
400 tabs 0.469 s — **1.2 ms per tab, linear.**

Idle CPU, 15 s with nothing happening: 0.09 s of CPU (0.6%). The port has exactly two
`NSTimer`s, both in the Column Editor dialog (the 0.25 s blink and the 3.5 s balloon), and the
reference has exactly one `SetTimer` (the Find-in-Files highlight delay). Nothing polls.

### Finding 1 — memory grows with the longest *line*, not with the file (engine, not port)

32 MB in 32 KB lines costs 2.2× the file. The same 32 MB in **one** line costs 18.0×, and its
first frame takes 5.2× longer to lay out. It is not file size and not line count: it is
Scintilla's `LineLayout`/`Positions` for a single very long line — the wrap cache, the
per-position arrays, the style spans for one unbroken run.

That code is `Vendor/scintilla/src/LineLayout.cxx`, and `hotpaths.py engine` proves the
vendored trees are **byte-identical** to the reference's own copies:

```
Scintilla engine    74 files   IDENTICAL
Scintilla headers   11 files   IDENTICAL
Lexilla lexers     128 files   IDENTICAL
Lexilla lexlib      29 files   IDENTICAL
Lexilla core         1 file    IDENTICAL
Boost regex search   4 files   IDENTICAL
```

The Windows original costs the same on the same file, and AGENTS.md forbids the port from
changing it. So the honest record is: **documented, pinned as `kind=documented` in
golden/budget.tsv with a ceiling of 26×, and reported every run** — so that if the engine is
ever bumped and this cost changes, the harness says so loudly instead of a person discovering
it in a bug report. `rss.long_line_control_factor` (the 32 KB-line control, asserted at ≤ 4.5×)
is the budget that would catch a *port-side* memory regression in the same shape.

### Finding 2 — the function list is quadratic in the number of comment zones (reference's own algorithm)

`-export=functionList` on a generated 24 MB C++ file with 200 000 functions and 200 000
`/* … */` comments took **319 s**, 99% of it on the main thread. The cost is not the regex: it
is `FunctionParser::isInZones()`, which linearly scans every comment zone for every candidate,
so the work is `zones × candidates`.

`hotpaths.py contract` proves the port's `NppFunctionParser.cpp` is the reference's
`functionParser.cpp` expression for expression — the linear `isInZones`, the
collect-comments-then-parse-each-zone loops in `FunctionZoneParser::parse` /
`FunctionUnitParser::parse` / `FunctionMixParser::parse`, and the per-candidate
`if (!isInZones(targetStart, commentZones))` recursion. Byte-identical behaviour, so the
Windows original is equally slow on the same file, and making the port faster would mean
diverging from the reference in a feature the user can see (the tree's contents and order come
out of those zone decisions).

**Documented, not fixed.** What the phase did instead is pin the attribution, so that the next
person who times this does not spend a phase hunting a port-side bug that is not there. If the
project ever wants it faster, the change belongs in the reference first.

### The 156 MB idle window, accounted

`vmmap` on an idle Release instance: **47.2 MB of private dirty** across 5 928 regions, of
which **32.2 MB is two IOSurface back buffers** (1854×1084, one per layer) and ~27 MB is the
malloc zone. The remaining ~110 MB of the 156 MB RSS is shared framework `__TEXT` from the
dyld shared cache — every Cocoa process maps it and macOS accounts it to each of them. Nothing
port-owned is holding the idle footprint, so `rss.idle_mb` is budgeted at ≤ 260 MB and left
alone.

## The budgets, and why they are mostly ratios

`golden/budget.tsv` records `kind, metric, relation, budget, from, margin, note`. Absolute
times on a laptop move by tens of percent with thermals and whatever else is running, so a
golden that said "opening mid.txt takes 0.046 s" would fail for reasons unrelated to the code.
What is asserted is mostly **shape**:

| budget | this run | limit |
|---|---|---|
| `startup.init_s` | 0.169 | ≤ 1.5 |
| `startup.total_s` | 0.169 | ≤ 1.5 |
| `startup.phases_vs_total_s` | 0.000 | ≤ 0.01 — the four phases must add up to the total `nppLoadingTimesText()` reports |
| `rss.idle_mb` | 156.3 | ≤ 260 |
| `open.linear_ratio_16_64` | 3.83 | ≤ 6 — 4× the bytes may cost ~6× the time; a quadratic loader would cost 16× |
| `open.throughput_mbps` | 250 | ≥ 80 |
| `open.work_2m_lines_s` | 0.090 | ≤ 0.5 |
| `open.utf8_vs_ascii_ratio` | 1.80 | ≤ 3.5 — the multibyte path, same size |
| `open.ansi_vs_utf8_ratio` | 0.89 | ≤ 4 — the CP1252 path converts every block through iconv (Phase 76 pinned which table); this is the budget that notices if that gets worse |
| `rss.marginal_factor_normal` | 4.11 | ≤ 6 |
| `rss.long_line_control_factor` | 2.16 | ≤ 4.5 |
| `session.per_file_ms` | 1.20 | ≤ 4 |
| `rss.longest_line_factor` | 18.0 | ≤ 26 — *documented*, engine-side, reported not asserted |
| `open.layout_ratio_oneline_vs_longlines` | 5.25 | ≤ 10 — *documented*, engine-side |

`perf.py budget` also refuses to run if the table's metric set and `derive_metrics()` disagree:
a budget silently dropped by a rename is worse than a failing one, because it looks like a pass.

## The `-loadingTime` seam

`-loadingTime` shows a modal box in the reference, which a harness cannot read and a headless
launch cannot survive. `NPP_QA_P77_LOADING_TIME=1` makes the port log **the identical text**
`nppLoadingTimesText()` returns instead of showing it: the seam changes the transport, never
the measurement, the wording or the caption, and the box itself stays proven by p68's
text-level check of all five lines. Every measurement launch in the matrix carries it, which
is how "how long did the window take" and "which boot phase did that time go into" come from
the same run.

## Running it

```
./run.sh                    all 8 steps (~10 min)
./run.sh --list             contract hotpaths fixtures largefile suite p77only baseline perf
KEEP=1 ./run.sh             leave /tmp/p77-qa (logs, fixtures, measured.tsv)
P77_PERF=0 ./run.sh          everything except the Release-build measurement
```

`perf` needs the Release bundle:

```
xcodebuild -project NotepadPlusPlus.xcodeproj -scheme 'Notepad++' -configuration Release \
  -destination 'platform=macOS' build
```

No `-derivedDataPath` is needed: `project.yml` pins `SYMROOT` to `build/DerivedData`, so
that is where every product goes — from the GUI, from this command, and from the harnesses.

Every launch carries `NPP_QA_NO_DOCK=1` and its own `-settingsDir` + `NPP_QA_INSTANCE_DIR`;
the harness refuses to start if an instance from this build tree is already running (measuring
next to one proves nothing, and its own cleanup would kill it). The user's settings tree,
`session.xml` and the Dock are witnessed before and after: a run that moves any of them fails
even if every check above passed. Nothing here touches the CrossOver reference.
