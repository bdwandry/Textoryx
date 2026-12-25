# Final regression report

Phase 82. Eighty-one phases of porting end with two questions, and neither one
is answered by a green test run: **did every instrument written along the way
still pass, on the machine, against the build that ships** — and **does the
build that ships still look like the Windows original, in the pixels, at the
places a behavioural test cannot see?** This document is the answer to both, with
the evidence in the repository rather than in a transcript.

It is the last phase whose deliverable is a measurement rather than a feature.
Phase 83 is the release polish and the handover.

## The short version

```
zsh qa/phase82/run.sh                     # everything, about 35 minutes
python3 qa/phase82/sweep.py plan          # which harness runs which, and why once
python3 qa/phase82/sweep.py run           # every earlier harness, once each
python3 qa/phase82/shots.py catalogue     # 21 pairs; every reference capture catalogued
python3 qa/phase82/shots.py measure       # re-measure both halves of every pair
python3 qa/phase82/labels.py check        # every caption, against the .rc that owns it
python3 qa/phase82/shots.py reshoot       # the shipping build, in each archived state
python3 qa/phase82/shots.py compare       # current build vs the archived capture and the reference
python3 qa/phase82/shots.py fresh         # the live Windows reference vs the current build
python3 qa/phase82/shots.py compose       # side-by-side images into qa/phase82/evidence
python3 qa/phase82/shots.py report        # these tables agree with the data
```

Three instruments, because the question has three parts. `sweep.py` re-runs the
fifteen harnesses Phases 66-81 left behind and checks that their suite totals
still add up. `shots.py` re-measures the twenty-one screenshot pairs the earlier
phases captured against the running Windows application, re-shoots the ones a
hook can reproduce from the current sources, and photographs the live reference
beside the current build. `labels.py` reads every caption the port draws and
every caption the Windows resources hold, and joins them on the rect in dialog
units — the one check in the project that can see a label that is *not there*.

## Why re-running old harnesses is a phase of its own

A harness that has not been run since its own phase is a claim, not evidence. Six
of them had been written against a build that has since grown a Preferences
dialog, a plugin host and a packaging step, and the only way to know whether they
still measure what they measured is to run them again and compare the numbers they
printed then. `sweep.py` keeps the full log of every invocation in
`qa/phase82/golden/logs/`, so a row in the table below is a pointer, not an
assertion.

A row is green only when the process exits 0 **and** its log contains no `FAIL`
line **and** its summary headline does not say "fail". All three conditions carry
weight: two of the nine harnesses (`qa/phase74` and `qa/phase75`) exit 0 with a
headline that says `passed` rather than `OK`, so a rule keyed to one word instead
of the log would have thrown away two green harnesses. **A return code is not a
result**, and an instrument that reports "all 412 checks passed" while exiting 1
is wrong in exactly one of the two ways a suite can be wrong.

## What the sweep found in the harnesses

The sweep's first real finding was not in the port. On one certification run
`qa/phase71`'s self-test did not print its summary line within its own 240 s, and on
the next run `qa/phase73` died with a zsh parse error on its way out. Those were two
symptoms of one thing, and the sweep's log is what made it visible.

`qa/phase70`'s Services mode performs the `Edit with Textoryx` verb, and on this
machine Launch Services sometimes answers that verb by **starting a copy of the app
itself** rather than handing the file to the instance already running. The copy it
started lived in a sibling harness's sandbox — `/private/tmp/p71-qa/NppP71.app`,
registered because it had been run — so it matched no pattern `qa/phase70` kills by:
that file's pattern named the build tree, not any copy of this build. A bare instance
is precisely the thing that file's own comment says must never happen: it carries no
`-settingsDir`, so it uses the **user's own settings tree**. It rewrote their
`langs.xml` and `stylers.xml`, and while it lived it took every later launch of this
build tree — which is why a suite in a different harness, twenty minutes later, never
got to run at all.

Three separate faults, all three closed:

- **The pattern was too narrow.** `qa/phase70` now matches any copy of this build
  (`Contents/MacOS/Textoryx`), which is what its `one_at_a_time` and its leak check
  both needed, and it still cannot match the CrossOver reference: that container's
  processes are `winewrapper.exe`, `wineserver` and `Contents/MacOS/Menu Helper`.
- **The leak is caught and undone.** The mode watches for an instance it does not
  track, ends it, restores any settings file the bare launch rewrote from the bytes it
  took before the verb, and says so in a `WARN` line. What the bare launch wrote is
  the port's rule rather than a defect: the rebuilt `langs.model.xml` is newer than
  the user file's `modelFileLastModifiedDate`, so `Parameters.cpp:2244-2249` re-merges
  and re-stamps — which is exactly what a Windows user gets when they install a new
  build over an old settings folder. What the harness may not do is leave it there.
- **The sweep witnesses the user's tree itself, per harness.** `sweep.py` copies the
  tree aside before each invocation, compares afterwards, puts back what changed and
  fails that row with the file names in it. The family's end-of-run witness could say
  only that the tree had changed *somewhere* in nine invocations; the row now says
  which, and the next harness starts where the user did.
- **The kill pattern was unsafe in the opposite direction.** Every harness in this family
  ends stray instances with `pkill -9 -f`, and what it matched was a substring of a path.
  `pkill -f` tests an expression against a process's *whole command line*, so
  `Contents/MacOS/Textoryx` also matches any process that merely names the bundle in its
  arguments. Measured:

  ```
  $ pgrep -f "Contents/MacOS/Textoryx"
  46661                                    <- the instance
  46737                                    <- python3 -c 'import time; time.sleep(35)'
                                             --watch /Users/x/Textoryx.app/Contents/
                                             MacOS/Textoryx
  ```

  A sweep with that pattern can therefore SIGKILL the user's editor, a `tail -f`, or a
  build script for the crime of mentioning a path, and one of this phase's own monitoring
  shells was in fact killed by the sweep while it was watching it. Every pattern in the
  family — 26 files, including `tools/nppshot.py` and `qa/phase77/perf.py` — is now
  anchored at `^[^ ]*/`, so the match must begin at `argv[0]`, which is the executable's
  own path and the only thing that says *an instance of this build*. Measured again:
  anchored, the pattern still finds the app launched by relative path, by absolute path
  and from a sandbox copy under `/private/tmp`, and finds nothing else; and it still
  cannot reach the CrossOver reference, whose processes are `winewrapper.exe`,
  `wineserver` and `Contents/MacOS/Menu Helper`.

- **The sweep deleted its own evidence.** `sweep.py run` began by removing
  `golden/sweep.tsv`, so that for the length of the sweep — including while
  `qa/phase80`'s document gate ran *as one of the swept harnesses* — the file that
  this report names by path did not exist. The gate reported it honestly ("is not a
  file in either checkout") and the sweep failed. It is also a plain hazard independent
  of the gate: an interrupted sweep used to destroy the previous sweep's table and leave
  nothing. The table is now never absent — a full sweep starts from an empty row list
  rather than a deleted file, and `write_tsv` writes a temporary file and renames it over
  the old one, which is atomic, so a reader sees either the whole old table or the whole
  new one. Observed on the run that certified this report: the file was present at the
  halfway mark of the sweep.

The same lesson is why the failure branches now carry evidence rather than adjectives.
`run_suite` in Phases 76 to 79 used to say "the process was gone before the third
summary", which was a guess: it now waits for the process, reads its exit status, and
says whether it was killed by a signal, exited by itself with a status, or was still
running when the harness ended it — and it prints the last lines of the log that are
*not* AppKit's `NSEventModifierFlagFunction` noise, because a menu rebuild emits that
noise by the thousand and it filled every tail the harness printed. `qa/phase82`'s
"3 instance(s) still running" witness now names the pids and their executable paths, for
the same reason: with the old unanchored pattern that count may not have been counting
instances at all.

The parse error was its own lesson. `qa/phase73`'s tree-witness branch printed
`` `<History />` `` inside double quotes, so the backticks were a command
substitution: a failure path that only ever runs when there is something to report,
and then died instead of reporting it. The backticks are escaped. It belongs in this
report beside the screenshot tool that photographed the wrong window, because it is
the same fault — **the least tested code in the project is the code that runs when
something is wrong.**

This is also why the sweep now invokes every harness with `KEEP=1`, the family's own
switch for "leave your `/tmp` sandbox behind": the first time the row went red, the
harness had already deleted the one log that could explain it. A green sweep deletes
the sandboxes again; a red one prints the paths it kept.

<!-- BEGIN GENERATED: sweep -->
<!-- generated by qa/phase82/shots.py report — the `sweep` block; do not edit it, run `python3 qa/phase82/shots.py report --write` -->
| harness | covers | steps its summary prints | suite totals | exit | `FAIL` lines in its log | the user's settings tree | the summary the harness itself printed |
|---|---|---|---|---|---|---|---|
| `qa/phase73` | 66,67,68,70,71,72,73 | 8 | 159,199,3460 | 0 | 0 | untouched | Phase 73 sweep: 8 step(s) green, the user's tree, session and Dock are untouched |
| `qa/phase74` | 74 | 4 | 159,199,3460 | 0 | 0 | untouched | Phase 74 QA: all 4 step(s) passed, the user's tree, session and Dock are untouched |
| `qa/phase75` | 75 | 5 | 159,199,3460 | 0 | 0 | untouched | Phase 75 QA: all 5 step(s) passed, the user's tree, session and Dock are untouched |
| `qa/phase76` | 76 | - | 159,199,3460,3505 | 0 | 0 | untouched | Phase 76: OK |
| `qa/phase77` | 77 | - | 159,199,3460,3514,3559 | 0 | 0 | untouched | Phase 77: OK |
| `qa/phase78` | 78 | 12 | 159,199,3460,3559 | 0 | 0 | untouched | Phase 78: OK — 12 step(s) green; 567 rows in parity, 5 decided, 0 unexplained |
| `qa/phase79` | 79 | 8 | 159,199,3460,3559 | 0 | 0 | untouched | Phase 79: OK — 8 step(s) green; 100 stops in parity, 0 unexplained, 55 chrome items pinned |
| `qa/phase80` | 80 | 8 | 159,199,3460,3559 | 0 | 0 | untouched | Phase 80: OK — 8 step(s) green; the fourteen documents' links, citations and generated tables agree with the code |
| `qa/phase81` | 81 | 12 | 159,199,3460 | 0 | 0 | untouched | Phase 81: OK — 12 step(s) green; 1.1.0 signed with the hardened runtime, the seal proven by breaking it, the entitlement proven by its absence, 3460 checks in the packaged bundle |

*How long each invocation took is not a column here on purpose.* `qa/phase82/golden/sweep.tsv` carries a `seconds` column and is rewritten by every sweep, so it describes the most recent run; the first certification sweep said `phase73` took 7 min and the second said 11 min with nothing in the port changed between them, because the duration measures how loaded the machine was, not what the port did. A table that moves every run without anything being wrong is a table nobody can diff, so this one holds only what a reader can check against a log: `qa/phase82/golden/logs`.
**9 harnesses, 9 of them green, 0 failed.** The suite totals column is every `self-test: ALL <n> checks` line those harnesses printed, so the row shows the numbers rather than asserting them: 159, 199, 3460, 3505, 3514, 3559, which are the two totals the family has always pinned — **3460** with no corpora loaded and **3559** with both. ``73`` covers seven harnesses because `qa/phase73/run.sh` is itself the family's regression: it re-runs 66, 67, 68, 70, 71 and 72, so nine invocations cover fifteen without running six of them twice.
<!-- END GENERATED: sweep -->

The suite totals are themselves evidence, and `sweep.py show` proves the
arithmetic: **199 harnesses, 159 of them shell or Python, 3460 checks** as the
baseline, **3505** once Phase 76's corpus harness joined, **3514** with Phase 77's,
and **3559** with both. A total that no longer decomposes that way means a harness
stopped reporting, which is the failure mode a suite of this size actually has.

## The screenshot catalogue

Twenty-one pairs. Each one is a reference capture taken from the running
CrossOver `notepad++.exe` by the phase that owned the subject, the port capture
that phase compared it against, the adjudication that phase wrote down, and the
file that holds it. All 21 reference captures under `qa/` are catalogued —
`shots.py catalogue` fails if one belongs to no pair, because a reference capture
no report shows is a measurement nobody reads — and eleven of the pairs have a
state the current build can reproduce.

Only twelve pairs are the same window at the same scale. The rest are crops,
1x witnesses, and title bars, and the table says which, because "the widths do not
match" is only a finding when the two halves were ever comparable.

<!-- BEGIN GENERATED: pairs -->
<!-- generated by qa/phase82/shots.py report — the `pairs` block; do not edit it, run `python3 qa/phase82/shots.py report --write` -->
| subject | pair | phase | same window? | reference half | port half | px (ref vs port) | client top (ref vs port) |
|---|---|---|---|---|---|---|---|
| the main window, an empty 'new 1' | `main` | 75 | no — a different extent | `main.png` | `boot.png` | 1728x1006 vs 2000x1344 | 29pt vs 25pt |
| Preferences > Editing 1 | `editing1` | 54 | yes | `ref-editing1.png` | `01-edit1.png` | 1740x820 vs 1740x770 | 29pt vs 23pt |
| Preferences > Editing 2 | `editing2` | 54 | yes | `ref-editing2.png` | `04-edit2.png` | 1740x820 vs 1740x770 | 29pt vs 23pt |
| Preferences > Dark Mode, the light appearance | `pref-light` | 55 | yes | `p55-light.png` | `01-p55-light.png` | 1740x820 vs 1740x770 | 29pt vs 23pt |
| Preferences > Dark Mode, the dark appearance | `pref-dark` | 55 | yes | `p55-dark.png` | `02-p55-dark.png` | 1740x820 vs 1740x770 | -pt vs -pt |
| the reference, back in the light appearance | `pref-light-restore` | 55 | yes | `p55-light-restore.png` | `01-p55-light.png` | 1740x820 vs 1740x770 | 29pt vs 23pt |
| Preferences > Default Directory | `page-dir` | 56 | yes | `1-dir.png` | `1-p56-dir.png` | 1740x820 vs 1740x770 | 30pt vs 23pt |
| Preferences > Recent Files History | `page-history` | 56 | yes | `2-history.png` | `2-p56-history.png` | 1740x820 vs 1740x770 | 30pt vs 23pt |
| Preferences > File Association | `page-assoc` | 56 | yes | `3-assoc.png` | `4-p56-assoc.png` | 1740x820 vs 1740x770 | 30pt vs 23pt |
| Preferences > Language | `page-lang` | 56 | yes | `4-lang.png` | `5-p56-lang.png` | 1740x820 vs 1740x770 | 30pt vs 23pt |
| Preferences > Indentation | `page-indent` | 56 | yes | `5-indent.png` | `7-p56-indent.png` | 1740x820 vs 1740x770 | 30pt vs 23pt |
| Preferences > Highlighting | `page-hilite` | 56 | yes | `6-hilite.png` | `9-p56-hilite.png` | 1740x820 vs 1740x770 | 30pt vs 23pt |
| the Run dialog, as IDM_EXECUTE opens it | `run-dlg` | 60 | yes | `ref-rundlg.png` | `1-dlg.png` | 1206x316 vs 1206x304 | 29pt vs 23pt |
| the same dialog, kept at 1x beside the 2x original | `run-dlg-1x` | 60 | no — a different extent | `ref-rundlg-1x.png` | `1-dlg.png` | 603x158 vs 1206x304 | 15pt vs 23pt |
| the Run menu with one saved user command | `run-menu` | 60 | no — a different extent | `ref-runmenu.png` | `4-menu.png` | 720x260 vs 582x266 | 87pt vs 2pt |
| the Variables popup, one variable inserted | `run-var` | 60 | no — a different extent | `ref-varinserted-1x.png` | `3-var.png` | 603x158 vs 1846x744 | 15pt vs -pt |
| the ShellExecute failure box | `run-err` | 60 | no — a different extent | `ref-err-fnf-1x.png` | `5-err.png` | 300x182 vs 520x724 | -pt vs -pt |
| the same box for an empty command line | `run-err-empty` | 60 | no — a different extent | `ref-err-empty-1x.png` | `5-err.png` | 300x182 vs 520x724 | -pt vs -pt |
| the top of the window — title, menu, toolbar, tab band | `idle-band` | interlude | no — a different extent | `ref-idle.png` | `idle-strip.png` | 1728x440 vs 2000x480 | 29pt vs 32pt |
| the File menu, open | `file-menu` | interlude | no — a different extent | `ref-file-menu.png` | `file-menu.png` | 1728x1400 vs 2000x1120 | -pt vs -pt |
| the tab band with a hovered tab | `tab-band` | interlude | no — a different extent | `ref-tab-band.png` | `hover-band.png` | 656x220 vs 800x600 | 54pt vs -pt |

21 pairs, 12 of them the same window at the same scale on both sides, and of those, **12 of 12 have the same device width to within 2 px** — the template is the same template, so a dialog's width is not a thing the port gets to approximate. The `client top` column is the reason the heights differ: a reference capture carries CrossOver's title bar and a port capture carries AppKit's, and neither application draws the one the other is wearing. Where the client top is found on both sides the client areas are the same size; where it says `-` the capture is a dark-appearance dialog, whose client is not near-white and so is not findable by that rule.
<!-- END GENERATED: pairs -->

## The words each pair shows

Pixels are the claim, but a pixel-diff between two operating systems is
uninterpretable: the fonts differ, the chrome differs, and the two applications
were photographed in different states. So the comparison is over **what the two
windows say**, read with `tools/nppocr` (Vision), plus the geometry that is
comparable — device-px width, client-area top, row pitch. This is the doctrine
Phase 75 established for the main window, applied to every pair in the project.

<!-- BEGIN GENERATED: text -->
<!-- generated by qa/phase82/shots.py report — the `text` block; do not edit it, run `python3 qa/phase82/shots.py report --write` -->
| subject | pair | words | list rows | Vision noise | only in the reference | only in the port | what the leftovers are |
|---|---|---|---|---|---|---|---|
| the main window, an empty 'new 1' | `main` | 31 / 29 | — | — | administrator, cr, notepad, ol, windows | col, textoryx, unix | the two windows are different sizes — the reference's is 860x503 pt, the port's 1000x672 — so the two read different fields of the same status bar and menu bar. The reference's title bar carries `[Administrator]`, which a non-elevated macOS process cannot have, its document is `Windows (CR LF)` and its narrower bar stops before `Col`/`Ln`; the port's document is `Unix (LF)` and its bar reaches its `Run` menu. Phase 75 compared the bands' geometry, not their text |
| Preferences > Editing 1 | `editing1` | 99 / 98 | — | bevond, beyond | copyrcut, i, o | copy, cut | Vision's fragments, not the port's: the reference's line at (867,332) reads `Enable CooviCut Line w…` and the ones at (890,235) and (890,478) `Make current level Fold…`, where the port's rendering of the same lines made no separate token |
| Preferences > Editing 2 | `editing2` | 73 / 68 | — | pertormance, performance | characters, ctri, dick, non, o, printing, vi | click, ctrl | two facts at two places. `non`, `printing` and `characters` all sit at (723,314): the group title `preference.rc:166` gives the box and the port's archived capture did not draw it — the one delta this phase found, and the `reshoot` table below shows it gone. `ctri`, `vi` and `clickyselection` all sit at (402,147), one line the two renderings garble differently: the reference reads `Enable multi-Editino OCtr +vouse cickiseleci`, the port `Enable Multi Faitina ctriMonce clicki` |
| Preferences > Dark Mode, the light appearance | `pref-light` | 67 / 66 | — | — | cyani, o | cyan | one label, `Cyan`, read twice: the reference's capture reads it as `cyani`, which the fold takes for the port's `cyan` at the same place, and what is left is a single `o` — the reference's own radio-button circle read as a letter, which is what the crop at (370,524) says (`O Cyan`) and what the port's NSButton radio does not produce |
| Preferences > Dark Mode, the dark appearance | `pref-dark` | 69 / 66 | — | ired, model, tolive, wark, olive, red | o | - | the same page's two colour labels: the reference's `ired` at (402,337) is `Red` with the mnemonic underline Windows draws and macOS does not (`docs/PLATFORM_MAPPING.md:220`), which the fold takes for the port's `red`; what is left is the reference's radio circle again, and the port's `cyan`, which the reference's dark rendering does not let Vision read |
| the reference, back in the light appearance | `pref-light-restore` | 67 / 66 | — | — | o | - | one `o`, the same radio circle the light pair already shows: this capture is the reference photographed again to prove it had really come back from its dark-mode excursion |
| Preferences > Default Directory | `page-dir` | 58 / 57 | — | — | o | - | one `o`, the page's own radio-button circle read as a letter; the `perrormance` on the same line the fold did fold against the port's `performance` |
| Preferences > Recent Files History | `page-history` | 65 / 64 | — | — | 10 | - | one `10`: the reference's factory `config.xml` holds 10 in the Max-number edit and the port's QA fixture seeds 20, which is what the hook's own comment says it seeds. The number is the fixture's, not the port's |
| Preferences > File Association | `page-assoc` | 61 / 59 | 0 / 14 | int, obic, t, inf, objc | extensions | - | the reference's capture is the elevated page, whose three lists are empty and disabled; the port's is the non-elevated page with a category selected, so its Registered-extensions list is full. What is compared is everything outside that list plus the row count the list box holds |
| Preferences > Language | `page-lang` | 55 / 54 | 14 / 13 | lanquage | - | - | the two halves' language lists are scrolled to different ends of the same 96 languages, so *which* rows either one shows is not a fact about the applications; how many rows the box holds is, and the box holds 13 in both |
| Preferences > Indentation | `page-indent` | 69 / 67 | — | defaulti | o | - | the page's language list is on another row in the two halves — the port's reads `AutoIt` at (728,334) where the reference's glyphs broke into `a` and `ll` — and the port's Tab size edit reads `4` at (902,417) where the reference's capture has nothing at that height |
| Preferences > Highlighting | `page-hilite` | 68 / 68 | — | perrormance, taken, performance, token | - | - | one line, `Highlighting comment/php/asp`: the reference's glyph run merged the two names into `phplasp` at (561,494) and the port's reads `php` and `asp` at (587,470); `y` is a fragment of the line above |
| the Run dialog, as IDM_EXECUTE opens it | `run-dlg` | 7 / 10 | — | bun, pave, save | - | command, npp, phase60, saved | `command`, `npp`, `phase60`, `saved` are the port's own QA fixture: the combo holds the saved user command `npp-phase60-saved-command` the hook seeds (`AppDelegate.mm:30081`), which the reference's session has no reason to contain |
| the same dialog, kept at 1x beside the 2x original | `run-dlg-1x` | 8 / 10 | — | — | ancel, brogram, bun, t | cancel, command, npp, phase60, program, saved | as `run-dlg`: the same fixture, read out of the same port capture at half scale |
| the Run menu with one saved user command | `run-menu` | 4 / 23 | — | — | kun, o, plugins, window | alt, count, f1, f3, f5, f6, file, get, help, in, instance, new, open, path, php, run, search, selected, shortcuts, validate, wikipedia, word, xml | the reference's half is 1x and Vision reads only its menu bar (`Run` at (90,11), `Plugins`, `Window`); the popup's own rows are 1x glyphs it makes no words of. The port's 2x half reads its rows and their accelerators (`F5`, `Alt+F1`, `Alt+F3`, `Alt+F6`) and the two user commands the fixture seeded (`Validate shortcuts.xml`, `Get PHP help`, `Wikipedia Search`, `Open selected file path in new instance`, `Word Count`) |
| the Variables popup, one variable inserted | `run-var` | 10 / 42 | — | — | bun | a, active, car, caret, column, directory, exe, ext, extension, file, i, line, linestr, name, notepad, npp, number, of, open, or, part, pathfull, pid, ports, s, selected, text, textedit, u, under, with, without, word | the reference's half is the dialog with a variable inserted and has no popup in it at all, so the port's eleven rows and their descriptions (`FULL_CURRENT_PATH` / `Full path to active file`, `CURRENT_LINE` / `Line number of caret`, …) are leftovers by construction; `bun` is the reference's own 1x fragment. Phase 60's check is the port's rows and their text column against `RunDlg.cpp:491` |
| the ShellExecute failure box | `run-err` | 18 / 21 | — | — | abcmd, commanda | no, npp, ok, phase60, such | the box quotes the command that failed, and the two fixtures differ: the reference's says `abcmd`, the port's `npp-phase60-no-such-command`. Every other word of the two boxes — `ShellExecute - ERROR`, `General failure.`, `An attempt was made to execute the below command.`, `Command:`, `Arguments:`, `Error Code: 31`, `OK` — is common to both |
| the same box for an empty command line | `run-err-empty` | 17 / 21 | — | — | 11, bad, commanda, format | 31, failure, general, no, npp, ok, phase60, such | the reference's second box is the *empty command line*, which the port has no capture of: its one box is the missing-file case. Windows answers an empty line with `Bad format.` and `Error Code: 11`, the port answers the missing file with `General failure.` and `31`, and the pair compares that one box against both of the reference's texts |
| the top of the window — title, menu, toolbar, tab band | `idle-band` | 21 / 15 | — | — | 2, a, administrator, bun, m, sg, t, tgols, x | 1, run, tools | the reference's crop is the top of its 860 pt window, so it stops before the port's reaches its `Run` menu, and its dark chrome is what Vision reads as fragments (`bun`, `ta`, `e`, and `tgols` for `Tools` at (610,69)); its title bar carries `[Administrator]` |
| the File menu, open | `file-menu` | 100 / 55 | — | saye, sessjon, eolder | 000, 03, 2, 20, 2026, 23, 3, 4, 7, 8, administrator, at, c, ca, caprogram, change, closed, col, cr, ctr, ctrito, empty, f4, files, ins, kb, kind, lf, list, log, macos, main, markdown, odified, plus, pm, pos, program, py, recent, restore, size, t, txt, utf, windows | o, x | the reference's crop is 1728x1400 of its whole window top — the menu bar, the Recent Files list with its dates and sizes (`2026`, `kb`, `txt`, `markdown`), the status bar (`UTF-8`, `Col`, `Ln`, `Windows (CR LF)`) — and the port's crop is the popup alone, so the 40 words are the reference's window, not its menu. The popup's rows are Phase 78's 566-row golden, which is the comparison with teeth |
| the tab band with a hovered tab | `tab-band` | 0 / 36 | — | — | - | a, all, alt, as, bin, close, containing, copy, ctri, ctrl, default, disk, documents, folder, from, in, load, move, multiple, n, new, o, okens, open, r, recycle, reload, rename, s, save, session, shift, to, viewer, w, workspace | the port's half has the File popup open over the band (`New`, `Open …`, `Open Containing Folder`, `Reload from Disk`, `Save All`, …) and the reference's is the band with a hovered tab and no popup, so the port's 35 extra words are the popup's own rows |

The words are read out of both halves with `tools/nppocr` (Vision) and reduced to lowercased alphanumeric words, because the two sides punctuate an ellipsis differently on purpose — Windows writes `...` in its resources, the port writes the `…` macOS uses — and Vision reads a 2x glyph as `Save….` about as often as `Save...`. **27 words** then folded as one rendering read two ways (`pertormance` for `Performance`, `lava` for `java`, `ired` for a `Red` whose mnemonic underline Windows draws and macOS does not, `docs/PLATFORM_MAPPING.md:220`), and the fold is deliberately hard to earn: a word folds only onto a near-miss of it that the other half shows within 32 px across and 48 px down — the two dialogs' own measured layout drift — and only onto one that no closer candidate already claims. A looser rule is exactly what would hide a defect: `characters` and `character` are one edit apart, and only position keeps the reference's Editing 2 group title from folding onto the `character` in the checkbox 325 px away in x.

That leaves the last two columns, and they are **not** empty: only 1 of the 21 pairs show exactly the same words, and 19 do not, which is printed rather than tuned away, because every leftover has a reason and the last column names it. 9 of the 19 that differ are halves that were never the same window at the same scale — crops, 1x witnesses, title bars; the `pair` table's `same window?` column says so, and their geometry is not compared either — so one half shows words the other does not contain anywhere. Of the 10 that are the same window, the leftovers are four things: the reference's own radio-button circles, which Vision reads as the letter `o` and an `NSButton` radio does not draw (8 pairs — `editing1`, `editing2`, `pref-light`, `pref-dark`, `pref-light-restore`, `page-dir`, `page-indent`, `run-menu`); glyph runs that merged on one side and broke apart on the other (`phplasp` for `php` and `asp`); a fixture one of the two applications was left in — `page-history`'s `10` is the reference's factory `Max-number`, where the port's QA fixture seeds another value, and `run-dlg`'s combo box holds the saved user command its own hook seeds; and **one defect**, `editing2`'s `non`, `printing`, `characters`: the group title `preference.rc:166` gives that box and the port's archived capture had stopped drawing it. The `reshoot` table below is the proof that the shipping build draws it again.

And on 2 pairs the page holds a scrollable list whose contents are state — which rows it shows depends on where it is scrolled and on which row of the list beside it was clicked — so its words are left out of the comparison and its **row count** is compared instead, and compared between the archived capture and the current build rather than against the reference, because the current build's state is the one the harness can reproduce. Both counts are printed: the Language list holds 13 rows in the reference's capture and 13 in the port's, and the File Association list 0 in the reference's, whose three lists are empty and disabled because nothing was selected, against 14 in the port's, where a category was.
<!-- END GENERATED: text -->

## The build that ships, in the states that were adjudicated

The archived halves prove what Phases 54-60 measured on the build of their day.
This table proves the same thing about the build that ships: each state is
launched from the current sources through the same `NPP_QA_PHASE*` hook,
photographed **by window id, never activated**, and asked whether its width is
still the Windows dialog's width and whether it still shows the words the
adjudicated capture showed.

One detail of the harness is worth keeping in the open: `nppshot port` takes a
`--title` because the port's main window (1000x672 pt) is bigger than its
Preferences dialog (870x385 pt), and the first version of this script shot "the
largest window of the pid" and got ten byte-identical captures of the main window
for ten different dialog states. The captures were identical, the check passed,
and it meant nothing. A tool that photographs the wrong window is worse than no
tool, because it looks like evidence.

<!-- BEGIN GENERATED: reshoot -->
<!-- generated by qa/phase82/shots.py report — the `reshoot` block; do not edit it, run `python3 qa/phase82/shots.py report --write` -->
| subject | state | width vs the Windows reference | width vs the archived port capture | words lost | words gained | list rows then / now |
|---|---|---|---|---|---|---|
| Preferences > Editing 1 | `NPP_QA_PHASE54=edit1` | +0 px | +0 px | - | - | — |
| Preferences > Editing 2 | `NPP_QA_PHASE54=edit2` | +0 px | +0 px | - | characters, non, printing | — |
| Preferences > Dark Mode, the light appearance | `NPP_QA_PHASE55=light` | +0 px | +0 px | - | - | — |
| Preferences > Dark Mode, the dark appearance | `NPP_QA_PHASE55=dark` | +0 px | +0 px | - | - | — |
| Preferences > Default Directory | `NPP_QA_PHASE56=dir` | +0 px | +0 px | - | - | — |
| Preferences > Recent Files History | `NPP_QA_PHASE56=history` | +0 px | +0 px | - | - | — |
| Preferences > File Association | `NPP_QA_PHASE56=assoc` | +0 px | +0 px | - | - | 14 / 14 |
| Preferences > Language | `NPP_QA_PHASE56=lang` | +0 px | +0 px | - | - | 13 / 13 |
| Preferences > Indentation | `NPP_QA_PHASE56=indent` | +0 px | +0 px | - | - | — |
| Preferences > Highlighting | `NPP_QA_PHASE56=hilite` | +0 px | +0 px | - | - | — |
| the Run dialog, as IDM_EXECUTE opens it | `NPP_QA_PHASE60=dlg` | +0 px | +0 px | - | - | — |

The archived halves prove what Phases 54-60 measured; this table proves the **build that ships** still does it. Each state is launched from the current sources with the same `NPP_QA_PHASE*` hook, photographed by window id (never activated), and asked two questions: is its width still the Windows dialog's width, and does it still show the words the capture that was adjudicated showed? **11 of 11 states answer both.** The rule is asymmetric on purpose: losing a word is a regression, gaining one is only a regression if the Windows original does not show it either. 1 state(s) gained words — `editing2` — and every gained word is one the reference's own capture has always shown, which is what the `editing2` row in the table above says: the port gained `Non-Printing Characters`, the group title `preference.rc:166` gives and the port had stopped drawing. A dialog that grew a pixel, lost a label or renamed one fails here rather than in a report six months later. The last column is the same argument on the two pages whose words a list's scroll position decides: the current build's list holds the rows the archived capture's held, and that is the fact worth gating, because *which* rows they are is whichever category was clicked.
<!-- END GENERATED: reshoot -->

## Every caption the port draws, against the caption the resource has

This is the instrument that found the port's last real visual delta, and nothing
else in the project could have. The suite checks behaviour; `qa/phase78`'s golden
walks the menus; the parity scripts measure the pages they were written for. A
group box that lost its **title** is a thing that is wrong by being absent, and
absent things leave no trace in a behavioural test.

The join is not a heuristic: the resource spells
`GROUPBOX "Non-Printing Characters",IDC_STATIC,11,68,310,121` and the port spells
`groupBoxAtX:11 y:68 w:310 h:121 title:@"Non-Printing Characters"`, and both are
dialog units, which is what makes the two sides joinable at all.

<!-- BEGIN GENERATED: labels -->
<!-- generated by qa/phase82/labels.py report — the `labels` block; do not edit it, run `python3 qa/phase82/labels.py report --write` -->
| helper | rect (DLU) | resource class | the resource says | the port draws |
|---|---|---|---|---|
| `groupBoxAtX` | 134,128 186x50 | GROUPBOX | Dialog Font (Need to restart Notepad++) | Dialog Font (Need to restart Textoryx) *(the rename)* |
| `checkAtX` | 37,121 350x10 | CHECKBOX | Use Monospaced font in Find dialog (Need to restart Notepad++) | Use Monospaced font in Find dialog (Need to restart Textoryx) *(the rename)* |
| `labelAtX` | 15,187 239x20 | LTEXT/RTEXT/CTEXT/TEXT | * The modification of this setting needs to restart Notepad++ | * The modification of this setting needs to restart Textoryx *(the rename)* |
| `labelAtX` | 20,0 300x16 | LTEXT/RTEXT/CTEXT/TEXT | Please exit Notepad++ and relaunch Notepad++ in Administrator mode to use this feature. | Please exit Textoryx and relaunch Textoryx in Administrator mode to use this feature. *(the rename)* |

**All 323 captioned controls the port draws through its five dialog helpers join to a caption in the reference's resources at the same rect, and every one of them is accounted for: 316 as written, 3 at a widened box, 4 renamed with the product, 0 differing.** The join is on the rect in dialog units, which both sides speak: the resource spells `GROUPBOX "Multi-Editing",id,11,3,290,59` and the port spells `groupBoxAtX:11 y:3 w:290 h:59 title:@"Multi-Editing"`. Three normalizations are applied, and none of them is this port's invention: a resource `""` and an ObjC `\"` are one quote; an ObjC `\u2011` and the resource's literal character are one character; and `&&` is one ampersand while a single `&` is a mnemonic the port does not draw, because macOS has no convention for it (`docs/PLATFORM_MAPPING.md:220`). The widened boxes are the port's documented font mapping: the resource's `70` DLU for `Windows (CR LF)` is Windows' 8 pt dialog font, and the port's macOS mapping of that font needs `100`, with the radio still inside its group box (`NppPreferenceDialog.mm:4439-4442`). 320 of the resources' 753 captioned rects across 26 `.rc` files are reachable through the five helpers; the rest belong to dialogs the port builds out of views that do not take a dialog-unit rect, and those are covered by the pixel pairs and by `qa/phase78`'s menu golden instead. **This is the check that found the one visual delta the port had left:** the outer group box of Preferences ▸ Editing 2 drew no title, where `preference.rc:166` gives it `Non-Printing Characters`. It is drawn now, and no caption differs because of it — and the delta is visible in the archived screenshot pair, where the reference's `editing2` capture shows three words the port's did not. **The rows the table does show are the product rename, not a defect.** Four captions tell the reader to restart or exit the application, so Phase 97 renamed them — `(Need to restart Textoryx)` — and the join sends the resource's caption through the same rule (`tools/product_name.py`, the Python side of `NppCore/include/NppProductName.h`) and counts the row as *renamed* rather than hiding it among the equal ones. Four is pinned in this file: a fifth would be a caption somebody renamed without deciding it, and a caption that names the *upstream* program is not renamed by the rule at all, so it fails — which is the half a gate that only hunted stray `Notepad++` strings would have waved through.
<!-- END GENERATED: labels -->

## The live reference against the current build

Every pair above has at least one archived half. This one has none: the Windows
reference running now, and the build from these sources running now, both
photographed in the same minute and compared by `qa/phase75/mainwindow.py` — the
band model that measures the title bar, menu bar, toolbar, tab band, editor
margins and status bar of a whole window.

<!-- BEGIN GENERATED: fresh -->
<!-- generated by qa/phase82/shots.py report — the `fresh` block; do not edit it, run `python3 qa/phase82/shots.py report --write` -->
One pair in this report has **both halves photographed today**: the live CrossOver reference and the current build's main window, each shot by window id, then run through `qa/phase75/mainwindow.py` — the comparison that owns the three verdicts this port uses (`OK`, `ADJUDICATED` with a source-level reason, `FAIL`). It reports **11 OK, 6 adjudicated, 0 unexplained, 0 missing** over the title bar, the menu and toolbar rows, the tab strip, the editor, the margins, the status bar and the text each window shows — the captures measured reference 1728x1006px = 864x503pt   port 2000x1344px = 1000x672pt. The whole report, measurement by measurement with its reason, is `qa/phase82/golden/fresh-mainwindow.log`.
<!-- END GENERATED: fresh -->

## The one delta this phase found

`Preferences ▸ Editing 2` drew its outer group box with no title. The resource
gives it one (`preference.rc:166`), the Windows original draws it, and the port
drew an empty frame: at the row where the reference's capture reads
`Non-Printing Characters`, the port's capture has **zero ink**.

It is fixed (`NppPreferenceDialog.mm:3667`), the `editing2` pair is the row in the
table above that gained three words, and `labels.py check` is now the gate that
keeps it fixed: it walks all 323 captioned controls the port draws through its five
dialog helpers, and any caption the resources hold and the port does not draw at
that rect fails the build.

Two things about the finding are worth writing down, because they generalise.

- **The bug was invisible to every check that existed.** Not one of 3556 suite
  checks mentioned it. The page's own parity script measured its checkboxes, which
  were in the wrong box but present, and its group box, which was the right size
  and had no words. A visual claim needs a visual instrument, and a visual
  instrument needs the reference as an oracle, not an expectation someone typed in.
- **The instrument that found it was a join over all of them, not a diff of one
  pair.** Had this phase only re-measured the pairs it was given, `editing2` would
  have been reported as "three words the reference shows and the port does not",
  which is a symptom. Reading the captions of every dialog the port builds turned
  the symptom into a one-line answer, and it is now a permanent gate rather than a
  fixed bug.

## What this report does not claim

It does not claim the two applications are pixel-identical, and it would be false
if it did. The port's dialog font is macOS' mapping of the Windows dialog font, so
its vertical dialog unit is 8% smaller than the reference's and a 120-unit list is
179.5 pt here against 194.5 pt there; the reference's title bar is CrossOver's,
29 pt of `#303030` that is not the port's to match; Windows draws a mnemonic
underline and macOS has no convention for it; Win32 indents a popup with an icon
margin and an accelerator gutter that an `NSMenu` does not have. Every one of those
is a decision, written where the mapping table for its subject lives, and the
`why` column of the tables above points at the file that says so.

What it does claim is narrower and more useful: **at every place the project has
ever photographed both applications, the shipping build still says what the
Windows original says, and the one place it did not has been fixed and gated.**
