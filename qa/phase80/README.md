# Phase 80 — The documents, checked against the code they describe

Phases 0–79 each ended with a harness that proved a *behaviour*. Phase 80 changes no
behaviour: it writes the five documents a person needs in order to **use** this
application and **write for** it, and then it makes those documents impossible to leave
stale. That is a different gate, and the difference is the whole design:

> A claim in a document is a claim about the code. So check it against the code.

Three kinds of claim in a document are mechanically checkable, and `docs.py` checks all
three across fourteen documents (9,956 lines of prose, 1,144 citations, 1,127 backticked
paths — Phase 80 blessed thirteen documents, 3,181 of those citations and 1,101 paths;
Phase 81 added `docs/PACKAGING.md` to `PROSE`, and the counts moved with it, which is
what a document outside the list quietly avoids):

| a document says | the check | the mode |
|---|---|---|
| "see `docs/PLUGIN_API.md` §7.8" | the file exists, and so does the `#anchor` | `links` |
| "`NppBigSwitch.cpp:3049`" | that file is in one of the two checkouts and has that line | `cites` |
| "110 rows, in the port's own table order" | the table is re-derived from the source and compared byte for byte | `guide` |

```
qa/phase80/
  run.sh     the harness: 8 steps, 6 of them launch-free, witnessed (~1 min + 2 suite runs)
  docs.py    the whole tool — 6 modes and 12 generators, one implementation per fact
```

## The documents

| new | for |
|---|---|
| `docs/USER_GUIDE.md` | **use it.** The window, the menus one by one, the files and formats, the keyboard, what differs on macOS, troubleshooting, and a list of what is *not* implemented |
| `docs/SHORTCUTS.md` | every default key: 110 rendered rows, the 9 macOS would not let the port take, the 103 Scintilla rows, the Shortcut Mapper, the mouse chords |
| `docs/PLUGIN_DEVELOPMENT.md` | **write for it.** The `.bundle` layout, the six exports, the command table, the build target, installing, debugging, what will not work |

They join the six that already existed, and `docs/PHASE_LOG.md` gained a generated index
of all 84 phases. `README.md`'s table is the front door and `coverage` proves it names
every document, in both directions.

## Twelve tables that are not typed

Each table lives between `<!-- BEGIN GENERATED: name -->` and `<!-- END GENERATED: name -->`
and is rewritten from the file that owns its data. `guide` fails on a single byte of
drift, so a document cannot survive a rename, a moved line, or a new menu row.

| block | in | derived from |
|---|---|---|
| `index` | `PHASE_LOG.md` | the pipeline tables + the entries + `qa/phaseNN/` on disk |
| `menus` | `USER_GUIDE.md` | `qa/phase78/golden/checklist.tsv` |
| `statusbar` | `USER_GUIDE.md` | `NppStatusBarView.h`'s enum + `NppNotification.cpp`'s double-click switch |
| `gaps` | `USER_GUIDE.md` | the dispatcher's switch: every `case` group whose body is a comment |
| `files` | `USER_GUIDE.md` | every `.xml` literal `NppCore/src/Parameters.cpp` uses |
| `docs` | `USER_GUIDE.md` | `docs/` on disk |
| `keymap` | `SHORTCUTS.md` | `kAccels[]` joined to Phase 78's menu table |
| `unbound` | `SHORTCUTS.md` | the 119 keyed `winKeyDefs` rows minus the 110 in `kAccels[]` |
| `scintilla` | `SHORTCUTS.md` | `scintKeyDefs` in table order |
| `exports` | `PLUGIN_DEVELOPMENT.md` | the two loaders' symbol lookups |
| `served` | `PLUGIN_DEVELOPMENT.md` | the dispatcher's `NPPM_*` cases, hollow ones excluded |
| `notifications`, `layout` | `PLUGIN_DEVELOPMENT.md` | the post sites outside self-tests; `bootstrapPlugins` |

**One fact, one implementation.** `docs.py` imports Phase 78's `checklist.py` rather than
re-parsing the menu resource, and re-uses its key-table parser for both key tables. A
second parser would be a second chance to be wrong in a different way.

## `gaps` is the table this phase was for

Parsing the dispatcher for command cases whose body is only a comment found three
commands that arrive and do nothing — **Post-It**, **Distraction Free Mode** and
**Summary** — each with a comment naming a phase that had already shipped something else.
`docs/FEATURE_CHECKLIST.md` could not see them: it measures menu *rows*, and those rows
are at parity. Now the gap list is generated from the switch, so a row disappears when
someone implements the command and a new one appears the moment someone defers one:

```
3 commands: IDM_VIEW_POSTIT · IDM_VIEW_DISTRACTIONFREE · IDM_VIEW_SUMMARY
```

That is the phase's real product. A gap nobody can see is a gap nobody fixes.

## What `cites` does not do

It does **not** require that a citation's sentence name something found in the file it
cites. It *reports* that number — 966 of 1,140 claims — and fails only if it collapses
(174 unproved, floor 180). The reason is the shape of this corpus: a sentence that
compares two products cites one of them.

> "the reference's `AnsiCharPanel`, ported as `NppAnsiCharPanel` (`ListView.cpp:45`)"

is correct prose whose citation names nothing. A gate that demanded otherwise would be
wrong often enough to get switched off, which is the fate of a stricter gate than this
one. What it *does* fail on is the mass case — a rename or a file move that left the
documents pointing at the old place — and the two structural claims (the file exists, the
line is inside it) are failed one by one. Tuning it found and fixed eleven real
documentation bugs: a `Finder.cpp` that does not exist (the class lives in
`FindReplaceDlg.cpp`), a `colors.h` in the wrong folder, `pluginsAdmin.rc:60-75` in a
40-line file, `NppIO.cpp:3049` in a 3,008-line file (the line is in `NppBigSwitch.cpp`),
an `IDD_FINDINPROJECTS` that no resource defines, and six more.

Runtime files are excused by *derivation*, not by a hand-written list: `session.xml`,
`config.xml` and the rest of the settings tree are the names `Parameters.cpp` opens, the
same set the `files` table is built from. So a misspelt file name is still caught — a
name nobody derives is not on the list.

## Running it

```sh
./qa/phase80/run.sh                    # 8 steps
./qa/phase80/run.sh log links cites    # the launch-free half, in seconds
python3 qa/phase80/docs.py guide --write   # regenerate after a deliberate change
python3 qa/phase80/docs.py cites --all     # every identifier note, not the first 20
```

Six of the eight steps need no build and no launch: a document is data. `suite` and
`baseline` are the regression proof — this phase must leave **199 / 159 / 3460** and
**3559** exactly where they were, and it does: the only code changes are two comments in
`NppCommandDispatcher.mm`, each written to keep the file's line count identical, because
**1,500+ citations point at line numbers in that file**. That is the constraint that
decided the shape of the fix.

Every launch is sandboxed (`-settingsDir=` + `NPP_QA_INSTANCE_DIR` +
`NPP_QA_NO_DOCK=1`), the harness refuses to start while a port instance is running, and
the user's settings tree, `session.xml` and `config.xml` are byte-identical before and
after with the Dock at **23** items. This phase needed **zero screenshots**: a citation,
a menu row and a key table are all data.
