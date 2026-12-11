# Phase 73 — the Segment I sweep

Phase 73 ports nothing, so this harness ports nothing either. What it carries is the
answer to a question the six per-phase harnesses cannot ask: **is Phases 62-72 still a
coherent segment?** Each of them passed its own script when it landed, and they share more
than that tests: the boot road (the plugin loader, the tray's `-systemtray` branch), the
exit road (the session write, the updater, the handoff's second instance), and the menu
tree (the Plugins rows, the updater rows, the context menu). A change that keeps one phase
green can break a neighbour, and only a run of the whole segment sees it.

So this is a **driver**. It does not reimplement any phase's checks — each phase's own
`run.sh` stays the authority for its own phase, and this script quotes its verdict.

## Usage

```
./run.sh              the whole sweep — the Dock invariant, the suite twice, then six
                      harnesses (~20 min)
./run.sh launch       only the Dock invariant (a user launch, a suite launch)
./run.sh suite p72    only these steps
./run.sh --list       the step names
KEEP=1 ./run.sh …     leave /tmp/p73-qa in place (the two sandboxes and every step's log)
SEED=0 ./run.sh suite the pristine suite launch only
```

Steps: `suite`, `p66`, `p67`, `p68`, `p70`, `p71`, `p72`.

## What it runs

**The suite, twice.** Once against a **pristine** settings dir and once against a
**copy of the user's own** `config.xml`/`shortcuts.xml`/`stylers.xml`/`langs.xml`/
`plugins`. Both must answer 199 / 159 / 3407. A first-run tree is not a courtesy case: it
is the only tree that carries the reference's shipped `SHORTCUT_XML_CONTENT`, which ships
one live example macro and three live Run commands, and that is exactly what exposed six
Macro-menu checks that had hard-coded *this machine's* `shortcuts.xml` (see
`docs/PHASE_LOG.md`, Phase 73, finding 2).

**Then the six harnesses**, in the order their features come alive: a plugin has to load
before its menu (`p66`, `p67`), a menu before its context menu (`p72`), the process before
the handoff (`p68`), the window before the tray (`p70`), the launch before its exit
(`p71`). Each is invoked as its own script, and each has to come back 0.

**Between every step**, zero instances of the build tree — checked per step rather than
only at the end, because a harness that leaves its instance alive is a bug in *that*
harness, and the next step's one-instance guard would otherwise hide it.

**Before and after**, three witnesses, none of which a run may move: the user's **settings
tree** by md5 (`config.xml`, `session.xml`, `shortcuts.xml`, `contextMenu.xml`, `langs.xml`,
`stylers.xml` and the plugin tree — deliberately *not* the `WinePrefix`/`WinePluginFixtures`
beside them, which are the user's CrossOver fixtures and not ours), their `session.xml` on
its own, and the count of items in the user's Dock. The per-step line prints the user's
`config.xml` md5 next to the Dock count, because the first version of this file witnessed
only the plugin tree and `session.xml`, reported "identical" run after run, and missed
`config.xml` being rewritten during the `p70` step: `qa/phase70`'s `services` mode performs
the Services verb, and with none of its own instances alive Launch Services starts the
registered bundle **bare** — no `-settingsDir`, no seam, no pid the harness knows — which
wrote `<History />` into the user's `config.xml` and left a Dock tile nobody could end. The
mode launches its own instance before the attempt and counts instances after it now;
witnessing the whole settings dir is what caught it, and that is why the witness is the
whole dir.

## Why the Dock is one of the witnesses

Because it is the only thing a QA run can leave on the user's screen, and it is not
self-cleaning: a tile made by an instance that died while visible stays until the Dock is
restarted. `dock_count` counts every UI element of the Dock's list 1, blank entries
included — grepping for "notepad" finds only the user's own CrossOver tile and misses the
dead ones, which is how a review once ended with 17 of them (AGENTS.md hard constraint 8).

## The first step is the Dock invariant itself

`launch` is not a harness check, it is the rule AGENTS.md hard constraint 8 states: **one
launch = one Dock spot**. It measures the two launches whose behaviour the rule depends on,
because the failure mode is invisible from inside the app — the Dock adds a **new tile for
every activation** (`SETFRONT`) an app makes, runs its duplicate-cleanup pass once, and
keeps the rest as blank tiles with no process behind them. Measured on 2026-12-09, from the
one launch that no harness had ever made: 25 activations in 450 ms, 20 tiles inserted, 18
left in the user's Dock, for one running process.

* **A — the launch a user makes**: `open -n` with no QA environment at all. It must run no
  suite (the suite is opt-in: `NPP_QA_SELFTEST=1`, inside `#if DEBUG`), must hold exactly
  `baseline + 1` items while alive, and must be back at baseline once it is gone.
* **B — the launch a developer asks for**: `NPP_QA_SELFTEST=1` without the seam. It runs the
  suite (three summaries) and must hold `baseline` at every reading before, during and after
  — a suite launch has no tile at all, and must never become Regular, because becoming
  Regular materializes every activation the suite made at once (measured: 23 → 41).

The sweep also prints the count **after each step**, so a tile can be attributed to the
script that made it. That is how this file's one honest wrinkle got described rather than
argued:

> a full 13-mode `qa/phase68` run leaves **one blank tile at the moment it ends, and the
> Dock takes it back within ~10 s** (23 → 24 at t+0, 23 from t+10 on, watched for a minute);
> every one of its modes, run individually, leaves none — `openurls` and `reopen` included.

So the Dock is judged after it settles (up to 90 s), and the invariant stays sharp: a
*leftover* — the SIGKILL-while-visible kind, or the +22 that the tray's quit road used to
make per run — never goes back by itself, and still fails the sweep. `qa/phase70`'s `tile`
mode is the corresponding positive proof: it boots without the seam, counts the Dock with
the window up (+1), counts it again once the instance is hidden (back to the baseline, the
process still alive), and ends the instance **while it is hidden**, which is the state in
which there is no tile left to remember.

## Why every launch here is sandboxed

`-settingsDir=<throwaway>` + `NPP_QA_INSTANCE_DIR=<throwaway>` + `NPP_QA_NO_DOCK=1`, and
SIGTERM to end it. That is what Phase 73 made possible for the suite itself: `load()`
re-applies the command-line settings dir to `_userPath` (`Parameters.cpp:347-362`,
verbatim), so `-settingsDir=` used to undo every suite block's own temp tree, a p25 block
read back a file it had not written, and its `substr(npos)` threw into the Phase-71
exception box — which stopped the launch, because a boot suite has nobody to press OK. The
suite now neutralizes the command-line dir for its own duration and puts it back with the
rest of the pinned state. Before that, the suite had to run **bare**, i.e. on the user's
own config dir, which is why `qa/phase66`/`67` installed their plugin bundles into the
user's plugin root and `qa/phase68`/`71` hard-killed their suite launches: a bare instance
must never be asked to quit, because it writes the user's `session.xml` (measured twice,
restored twice from the port's own `session.xml.inCaseOfCorruption.bak`).

Redirecting `HOME` is not a sandbox: `NSHomeDirectory()` answers from `getpwuid()->pw_dir`,
and the harness expands `$HOME` too, so the checks watch a tree the app never touched while
the app rewrites the user's.

## What a green run looks like

```
--- A. the launch a user makes (LaunchServices, no QA environment)
    no suite in the launch's own log, Dock peaked at 24 for a baseline of 23
    after quit: 23 items, back to the 23 it started from
--- B. the launch a developer asks for (NPP_QA_SELFTEST=1, no seam)
    suite ran, Dock held at 23 throughout (baseline 23)
--- suite, pristine settings dir
    NppCore self-test: ALL 199 checks passed ✅
    NppBuffer self-test: ALL 159 checks passed ✅
    NppEditorView self-test: ALL 3407 checks passed ✅
--- suite, the user's settings copied into a sandbox
    … same three lines …
    (Dock after suite: 23, started at 23)
--- p66 (phase66/run.sh)
    Phase 66 QA: all 10 mode(s) captured, the user's tree and session are untouched
--- p67 … 7 modes · p68 … 13 modes · p70 … 11 modes · p71 … 12 modes · p72 … 7 modes
user's settings tree: identical to before
user's session.xml: unchanged (9ddb06b81f20904cfaf38951420fadd9)
user's Dock: 23 items, exactly the 23 it started with
Phase 73 sweep: 7 step(s) green, the user's tree, session and Dock are untouched
```

Nothing here prints. The only print-shaped thing in the segment is `-quickPrint`, which
`qa/phase68` routes through the `CGPDFContext` seam into a PDF, and its sibling mode that
asserts the seam's default — declined and logged, exit still posted.
