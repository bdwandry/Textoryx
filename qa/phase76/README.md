# Phase 76 — behaviour parity golden tests (search, encodings, UDL, sessions)

Every earlier phase proved behaviour by asserting a number a human typed into a source
file next to the code under test. That answers "does the port do what the port does" and
says nothing about "does the port do what Notepad++ does". Phase 76 replaces the typed
number with a **corpus**: files in `golden/` that hold the expected values, each one
saying where its values came from. The app-side block in
`Sources/App/AppDelegate.mm` (`_runPhase76SelfTests:`) never computes an expectation — it
parses a corpus file and compares. If the two disagree, one of them is wrong, and the
header of the corpus file tells you which one to go argue with.

## Where the expected values come from

Three kinds of authority, and the difference matters:

1. **An independent oracle**, where one exists. Nothing in this corpus trusts either
   program for these:
   * Python's `codecs` for the Windows and DOS code pages — a third implementation of the
     same Microsoft tables `WideCharToMultiByte` reads, written by people who had to get
     it right for a language runtime, not for one editor.
   * Python's `xml.etree` for `session.xml` and the `.udl.xml` files. The reader is
     pugixml in both programs, but the *meaning* of the fixture is what a conforming XML
     reader says it is, and the expected model is built in Python from that.
   * The `SCFIND_*` and `SCE_USER_*` constants, **parsed** out of
     `Vendor/scintilla/include/Scintilla.h`, `BoostRegexSearch.h` and `SciLexer.h` — the
     headers both programs compile against. Typing them is how you get a table that is
     confidently wrong: Scintilla 5 moved `SCFIND_REGEXP` to `0x00200000` and
     `SCFIND_POSIX` to `0x00400000`, away from the `0x40`/`0x10` of Scintilla 4.
2. **Derived from the reference's source, cited by file and line**, where the reference is
   the only authority. `encodings[]` and its menu chain (`EncodingMapper.cpp:23-73`,
   `menuCmdID.h:428-478`, `Notepad_plus.rc:883-987`), the session reader/writer pair
   (`Parameters.cpp:3416` / `:4832`), the UDL reader (`:4353`, `:5143`, `:5180`), the
   extended-mode escape parser (`FindReplaceDlg.cpp:132-253`) and `buildSearchFlags`
   (`FindReplaceDlg.h:141`). These generators read the reference's text, so when the
   reference changes, the generator's `check` mode fails and the corpus tells you the
   reference moved — it does not silently keep asserting the old answer.
3. **Plain pins**, where the shared vendored engine *is* the authority: Scintilla's byte
   positions for the search results, pugixml's output form (`<X />` with the space).

## The corpus

| file | what it holds | authority |
| --- | --- | --- |
| `encoding-table.tsv` | `encodings[]` — 49 rows: index, code page, every alias, the id-comment, the `menuCmdID` name, the `.rc` label | derived: `EncodingMapper.cpp:23-73` + `menuCmdID.h:428-478` + `Notepad_plus.rc:883-987` |
| `encoding-convert.tsv` | 33 code pages: one fixture in UTF-8, its bytes in each page, and back | oracle: Python `codecs` |
| `session-rich.xml`, `session-minimal.xml`, `session-backup.xml` | inputs for the reader: every attribute / almost none / a `backupFilePath` outside the backup dir | written by `sessions.py`, parsed by Python for the expectations |
| `session-summary.tsv` | what `loadSession` reports per file: counts, active view, FileBrowser presence | derived from the fixtures |
| `session-files.tsv` | the full model after the reader — 8 files × 34 columns, defaults applied, marks and folds filtered, `backupFilePath` confined | derived: `Parameters.cpp:3416-3700` |
| `session-rewrite-{rich,minimal,backup}.xml` | what `writeSession` must put back for exactly those models | derived: `Parameters.cpp:4832-4990` |
| `udl-{21,old,broken}.udl.xml`, `udl-markdown.udl.xml` | the three generations of UDL files, plus the reference's own sample | the reference's `UDLs/` |
| `udl-parse.tsv` | every keyword list, style and colour the reader should produce | oracle: Python `xml.etree` + `SCE_USER_*` from `SciLexer.h` |
| `udl-mappers.tsv` | `GlobalMappers` — name → id and id → name, both directions | derived: `Parameters.cpp:5143-5240` |
| `search-extended.tsv` | `convertExtendedToString` — every escape, the malformed ones, and the returned length | derived: `FindReplaceDlg.cpp:132-253` |
| `search-flags.tsv` | `buildSearchFlags` for every dialog combination | derived formula + parsed `SCFIND_*` |
| `search-engine.tsv` | `processFindNext` on a real document — positions, wrap, direction | plain pin: Scintilla |
| `search-doc.txt` | the document those positions are in | pin |

`{userPath}` is a placeholder the corpus uses for the settings directory of the run,
because the reader confines every `backupFilePath` to
`<userPath>/backup/<basename>` (`Parameters.cpp:3575-3617`) and a golden written before the
run cannot name a path that does not exist yet. The app substitutes it in both directions;
`run.sh suite` then hands the rewritten files to `sessions.py rewrite`, which resolves the
same placeholder from a path the app itself reports, so the writer is judged twice — once
inside the app, once from a language that has never heard of Notepad++.

## What the block asserts

* **A — the charset table.** All 49 rows: `getEncodingFromName` for all 161 aliases
  (`;`-separated, empty aliases, the two `""` rows), `getEncodingFromIndex`, the
  `menuCmdID` offsets, and that the port's Encoding menu has the same 46 items with the
  same labels in the same order as the `.rc`. Rows 18, 19 and 23 (ISO 8859-10, -11, -16)
  have no menu id at all — they are commented out at `menuCmdID.h:447-448,452` — and the
  corpus says so, so the port cannot accidentally invent them.
* **B — UTF-8 ↔ code page.** 33 pages, both directions, against Python. Includes the
  strictness checks: a character the page does not have must fail, not silently become
  `?`, and the 13 pages macOS cannot convert are pinned as `iconvNameForCodepage() ==
  nullptr` — see the gap below.
* **C — the command.** `IDM_FORMAT_WIN_1252` … `IDM_FORMAT_KOI8R_CYRILLIC` on a real file
  through `NppCommandDispatcher`: the buffer's code page changes, the bytes on disk do not,
  the document re-reads as the new declaration says, the auto-detector stays suppressed, a
  row with no code page leaves the encoding alone, and the status bar's part is the
  **menu's own label** (that is the reference's behaviour: `GetMenuString` on the command
  id, `Notepad_plus.cpp:3305-3320`).
* **D — sessions.** The three fixtures through the real `loadSession`, then 31 attributes
  per file against `session-files.tsv`, then `writeSession` against the rewrite goldens,
  then the FileBrowser drop (`_includeFileBrowser` is set only by `NppIO.cpp:2937`, never
  by the reader, so a rewrite drops the block in Windows too).
* **E — UDL.** `GlobalMappers` both directions, then the four fixtures through
  `importUDLFromFile` / `removeUserLang`: the 2.1 format, the pre-2.1 `keyWords` format, a
  deliberately broken file (the reference keeps what it parsed and reports the rest), and
  the reference's own markdown sample. Every keyword list, style and colour the reader
  produces is one row of `udl-parse.tsv`, and the suite compares all of them.
* **F — search.** `convertExtendedToString` on every input in the corpus (including `\0`,
  which is why the corpus stores search strings as UTF-32LE hex and the assertion compares
  the returned length, not `wcslen`), `buildSearchFlags` for every dialog combination, and
  `processFindNext` on a real document for every case — positions, whole-word, match-case,
  regex, POSIX, upward search and wrap-around restart. The suite compares `rows.count` too,
  so a corpus that silently lost a row fails instead of passing more quietly.

## Two real defects the corpus found

This is the point of the phase, so it is worth being specific.

1. **Encoding ▸ Character sets was entirely greyed.** `NppCommandDispatcher.mm` had no
   body for `IDM_FORMAT_ENCODE … IDM_FORMAT_KOI8R_CYRILLIC` at all, so assigning any code
   page was unreachable, and an earlier assertion had pinned the defect as intended
   behaviour ("charsets wait for Phase 19/20"). The block is now implemented
   `NppCommands.cpp:3107-3207` verbatim, including the `originalEncoding != -1` unicode-mode
   branch, the "encoding is used" `validateMenuItem:` branch, and the status-bar title
   coming from the menu rather than from a name the port invented.
2. **CP932 and CP874 were the wrong iconv tables.** `iconvNameForCodepage` mapped 932 to
   `SHIFT-JIS` and 874 to `TIS-620`. Those iconv names are JIS X 0201 and the strict TIS,
   where `0x5C` is YEN SIGN and `0x80`–`0x97` are undefined; Windows code pages 932 and 874
   are the **Microsoft** variants, where `0x5C` is REVERSE SOLIDUS, `0x7E` is TILDE and the
   Thai characters do exist. A Japanese file with a backslash or a tilde came out with `?`
   in their place. The names are now `CP932` and `CP874`, and the corpus catches it because
   Python's `cp932` is a third implementation of the same Microsoft table.

## The documented gap: 13 DOS code pages

macOS `iconv` has no DOS/OEM code pages, so these 13 menu items can assign a code page but
cannot convert to or from it — `iconvNameForCodepage()` returns `nullptr`, the conversion
refuses, and the suite pins exactly that:

CP437, CP720, CP737, CP775, CP852, CP855, CP857, CP858, CP860, CP861, CP863, CP865, CP869

(`IDM_FORMAT_DOS_437` … `IDM_FORMAT_DOS_869`, `encodings[]` offsets 24–39 — 16 DOS rows, of
which the three iconv knows (`CP850`, `CP862`, `CP866`) convert normally.) Windows converts
them because the conversion is the OS's, not the application's. Closing this needs a
hand-written 128-entry table per page — 13 pages, no oracle on the platform that has to
ship them, and a Tier-3 feature the reference itself buries two submenus deep. It is out of
scope for this phase; the goldens already contain the answers (Python's `codecs` has all
13), so the day someone writes those tables, the test is already there and the 13 pins flip
from "refuses" to "matches Python". `run.sh coverage` fails if a page becomes convertible
without this list being updated, so the gap cannot quietly grow or quietly shrink.

## Running it

```
./run.sh                 # every step (~5 min)
./run.sh generators      # the corpus still says what the reference says
./run.sh coverage        # what converts, and that every gap is documented above
./run.sh suite           # the app against the corpus: 199 / 159 / 3502
./run.sh baseline        # the same suite without the corpus: 3457
./run.sh stable          # every golden re-derives byte-for-byte
```

`suite` and `baseline` are the same launch with and without `NPP_QA_P76_GOLDEN`. That
environment variable is the only thing that switches the Phase-76 block on, which is why
`baseline` still reports **3457** — the number `qa/phase73`'s sweep and every earlier
harness pins. The corpus is additive by construction: unset and the block returns
immediately.

`run.sh` pins **all three** totals (199 / 159 / 3502, and 199 / 159 / 3457 without the
corpus), not just "did each line say ALL", and it `cd`s to the port root before launching.
Both of those are answers to a trap this harness fell into while it was being written:
`NppSelfTest.cpp:1009` opens the shipped `Resources/localization/english.xml` through a path
relative to the **working directory**, and its `if (f)` skips the four checks inside when the
open fails. A harness that launches the binary from anywhere else therefore reported a green
"ALL 195 checks passed" — four checks gone, nothing red. The `cd` makes the harness
location-independent, and the pinned totals mean a repeat of that mistake is a failure
instead of a smaller green number. `qa/phase73`, `74` and `75` got the same `cd`.

## Relationship to Phase 25

Phase 25 already pins a handful of search answers, typed by hand. They are not replaced:
they are the same functions, and both pass. What Phase 76 adds is the *whole* corpus —
31 escapes instead of a few, 24 flag combinations instead of the ones that happened to be
interesting, and the same treatment for three subsystems (encodings, sessions, UDL) that
had no equivalent at all.

## Hygiene

Every launch is sandboxed (`-settingsDir`, `NPP_QA_INSTANCE_DIR`, `NPP_QA_NO_DOCK=1`) and
every step ends with `no_instances`. This phase makes the app read session files, write
session files and import user defined languages, so the sandbox is not a formality: the
harness witnesses the user's real settings tree, `config.xml`, `session.xml` and the Dock
before and after, and a run that moves any of them is a failing run even if all 3502 checks
passed. Nothing here touches the CrossOver reference, and nothing here prints.
