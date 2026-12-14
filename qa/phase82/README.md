# Phase 82 — Final regression: every instrument, run again; every pair, measured again

Phases 0–81 built the port and, as they went, wrote fifteen QA harnesses and
captured twenty-one screenshot pairs against the Windows application running under
CrossOver. Each harness was green on the day it was written. Nothing re-ran them
afterwards, and nothing has looked at those captures since the phase that took
them. This phase runs all of it again against the build that ships, and reports
what is still true.

The report itself is **[`docs/REGRESSION.md`](../../docs/REGRESSION.md)**. This
README is about the three instruments that produce it, and the two things they
found.

## Why a phase of re-running is a phase at all

A suite of 3,556 checks that has not been run as a whole is a pile of claims. Six
harnesses were written against a build that has since grown a Preferences dialog, a
plugin host and a packaging step; two of them had been edited by later phases
without being re-run at all. And a screenshot pair that nobody has re-measured is
evidence about a build that no longer exists.

The second half of the question is the one that matters more. Behavioural tests
check what the application *does*. The port's remaining defects were in what it
*draws*, and nothing in the suite could see them: a group box whose title is
missing is a thing that is wrong by being absent, and absent things leave no trace
in a test.

## The three instruments

```
qa/phase82/sweep.py    plan · run · show      every earlier harness, once each
qa/phase82/shots.py    catalogue · measure · reshoot · compare · fresh · compose · report
qa/phase82/labels.py   check · report         every caption, against the .rc that owns it
zsh qa/phase82/run.sh  everything, about 35 minutes
```

Each invocation is wrapped in a witness of the user's own settings tree: the files are
copied aside before the harness runs, compared afterwards, and anything that moved is
put back — with the row failed and the file names in it. The family's end-of-run
witness could say only that the tree had changed *somewhere* in nine invocations, which
is not a diagnosis, and it cannot undo anything.

**`sweep.py`** invokes nine harness scripts and covers fifteen harnesses, because
`qa/phase73/run.sh` is itself the family's regression and re-runs 66, 67, 68, 70,
71 and 72. It keeps each one's full log in `golden/logs/` and records, per row, the
exit status, the number of `FAIL` lines in the log, the suite totals it printed, and
its own summary headline. `show` then proves the totals still decompose — 199
harnesses, 159 of them shell-or-python, 3460 checks, 3505 with Phase 76's corpus,
3514 with Phase 77's, 3559 with both — because a total that no longer adds up means
a harness stopped reporting, which is the failure mode a suite this size actually
has.

A row is green only when the exit status is 0 **and** the log has no `FAIL` line
**and** the headline does not say "fail". Two of the nine harnesses (`qa/phase74`,
`qa/phase75`) exit 0 saying `passed`: a return code is not a result. Each harness is
invoked with `KEEP=1`, so a red row still has the sandbox and the log that explain
it; a green sweep deletes them.

**`shots.py`** is the screenshot half, and it is deliberately not a pixel diff. A
diff between two operating systems is uninterpretable — the fonts differ, the chrome
differs, and the two applications were left in different states — so the comparison
is over **what the two windows say**, read with `tools/nppocr` (Vision), plus the
geometry that is comparable: device-px width, client-area top, row pitch. This is
Phase 75's doctrine for the main window, extended to every pair in the project.

Its four rules are worth stating, because each one exists to stop the report
lying:

- **Only the same window at the same scale is compared on geometry.** Twelve of the
  twenty-one pairs are; the rest are crops, 1x witnesses and title bars, and the
  table says which.
- **A word folds as Vision noise only if it is a near-miss of a word the other side
  shows at the same place** — within 32 px across and 48 px down, which is the two
  dialogs' own measured layout drift — and only if no closer candidate already
  claims that partner. A loose threshold folded the port's missing group title away
  as OCR error, because `characters` and `character` are one edit apart.
- **A page's scrollable list is compared by row count, not by words.** Which rows a
  list shows depends on where it is scrolled and on which row of the list beside it
  was clicked; how many rows the box holds is a fact about the box. The count is
  gated between the archived capture and the current build, because that is the pair
  whose state the harness can reproduce — the reference's own capture of the File
  Association page holds an empty list, because nothing was selected in it.
- **The Windows reference is the referee of any disagreement** between the current
  build and an archived capture, in both directions. Losing a word the reference
  shows is a regression; gaining a word the reference shows is the point of the
  exercise; a difference neither side's reference has is a state, not a defect.

**`labels.py`** joins the two sides on the rect in dialog units, which both speak:
the resource says `GROUPBOX "Non-Printing Characters",IDC_STATIC,11,68,310,121` and
the port says `groupBoxAtX:11 y:68 w:310 h:121 title:@"Non-Printing Characters"`. It
reads the captions of every `GROUPBOX`, `CHECKBOX`, `RADIOBUTTON`, `PUSHBUTTON`,
`LTEXT`, `RTEXT`, `CTEXT` and `CONTROL` in 26 `.rc` files and of every
`groupBoxAtX`/`checkAtX`/`radioAtX`/`pushAtX`/`labelAtX` call in `Sources/**/*.mm`,
and normalizes the two things that are not this port's invention: `""` and `\"` are
one quote, `&&` is one ampersand while a single `&` is a mnemonic macOS does not
draw, and an ObjC `\u2011` is the character the resource writes literally.

## What it found

**A bare launch that was rewriting the user's settings tree.** Two red rows looked like
flakes — a self-test that never finished, a harness that died on its way out with a zsh
parse error — and the sweep's logs tied them to one cause. `qa/phase70`'s Services mode
performs the `Edit with Notepad++` verb, and Launch Services sometimes answers that verb
by starting a copy of the app itself instead of handing the file to the instance already
running. The copy it chose was a sibling harness's sandbox bundle, which `qa/phase70`
could not see with its kill pattern (the build tree, and only the build tree), so nothing ended
it: it ran with no `-settingsDir`, used the user's real tree, rewrote their `langs.xml`
and `stylers.xml`, and stole every later launch of this build tree. It is closed on
three fronts — the pattern now matches any copy of this build, the mode ends any
instance it does not track and restores what a bare launch wrote, and this sweep
witnesses the tree per harness — and what the bare launch writes is the port's rule
rather than a bug (`Parameters.cpp:2244-2249` re-merges when the model file is newer
than the user's stamp, exactly as on Windows). The parse error was the same fault in
another place: `` `<History />` `` inside double quotes in a failure branch, so zsh ran
it as a command substitution. The least tested code here is the code that runs when
something is wrong.

**The sweep's own kill pattern could have killed the user's editor.** Every harness in
the family ends stray instances with `pkill -9 -f`, matching a *substring of a path* — and
`pkill -f` tests the expression against a process's whole command line, so
`Contents/MacOS/Notepad` matches any process that merely names the bundle in its
arguments. Measured: `pgrep -f` with that pattern returned a `python3 -c '...' --watch
/Users/x/Notepad++.app/Contents/MacOS/Notepad++` beside the real instance; one of this
phase's monitoring shells really was killed by the sweep. All 26 files that carry the
pattern now anchor it at `^[^ ]*/`, so the match must begin at `argv[0]` — the
executable's own path, which is the only thing that says "an instance of this build", is
wide enough to catch a copy launched from a sandbox, and still cannot match the CrossOver
reference (`winewrapper.exe`, `wineserver`, `Contents/MacOS/Menu Helper`).

**One real delta.** `Preferences ▸ Editing 2` drew its outer group box with no
title, where `preference.rc:166` gives it `Non-Printing Characters`. At the row
where the reference's capture reads those three words, the port's capture had zero
ink. Fixed in `NppPreferenceDialog.mm:3667`; the `editing2` pair now shows the gain,
and `labels.py check` fails the build if it ever goes missing again — all 323
captioned controls the port draws through its five helpers now join to a resource
caption at the same rect, and all 323 agree.

Not one of the 3,556 suite checks mentioned it. The page's own parity script had
measured its checkboxes (present) and its group box (the right size, no words).

**One tool that produced evidence-shaped noise.** The first version of `reshoot`
photographed "the largest normal-level window of the pid", which is the port's main
window (1000x672 pt) rather than its Preferences dialog (870x385 pt). Ten dialog
states produced ten byte-identical captures of the main window, the comparisons
passed, and they meant nothing. `nppshot port` now takes `--title`, and the
captures are distinct. A tool that photographs the wrong window is worse than no
tool, because it looks like evidence.

## What is in here

| File | What it is |
|---|---|
| `run.sh` | the gate: plan · sweep · catalogue · measure · labels · reshoot · compare · fresh · compose · report · evidence |
| `sweep.py` | the harness sweep; `golden/sweep.tsv`, `golden/logs/phaseNN.log` |
| `shots.py` | the catalogue, the measurements, the re-shoots, the live comparison, the composites |
| `labels.py` | the caption join; `golden/labels.tsv` |
| `golden/` | `sweep.tsv` · `pairs.tsv` · `reshoot.tsv` · `labels.tsv` · `fresh.tsv` · `fresh-mainwindow.log` · `logs/` |
| `evidence/` | 21 `*--side-by-side.png` composites, `index.tsv`, and `current/` — the shipping build in each archived state |
| `README.md` | this file |

## What this harness does not touch

The CrossOver reference is photographed and never disturbed: `tools/nppshot.py ref`
captures its window id, activates nothing, sends no keystroke. Every launch of the
port is accessory, owns its own `-settingsDir` and `NPP_QA_INSTANCE_DIR`, and is
ended by the harness. The Dock, the user's settings tree and `session.xml` are
witnessed before and after, and a run that moves any of them fails whatever the
checks said.
