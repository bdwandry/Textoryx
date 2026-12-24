# AGENTS.md — Notepad++ for macOS port

## Hard constraints (never violate)

1. **`~/Desktop/notepad-plus-plus` (the Windows source) is READ-ONLY.** Never write, edit, delete, move, or reformat anything inside it. It may only be read/copied *from*. If `git status` there ever shows changes, the project is void.
2. **All work happens in `~/Desktop/notepad-plus-plus-macos`.** This is the only writable project folder.
3. **Native macOS only.** No Wine, no Crossover, no shims, no embedded Windows binaries. Crossover's Notepad++ container may be used **only** to take reference screenshots for visual comparison — never as an implementation dependency.
4. **Support macOS only** (macOS 15 Sequoia, Apple Silicon). Do not add other-platform code paths.
5. **Faithful port:** logic, command IDs, config file formats, and UI behavior must match the Windows original. Where Win32 mechanisms have no macOS equivalent, build a native equivalent and document it.
6. **ONE running port application, ever (user rule 2026-12-07).** At most one macOS Notepad++ port instance may be alive at any moment — never a fleet of them, never one per test case left on screen. Before launching anything, kill every instance of this build tree; after each verification step, kill it again; and at the end of every phase (and of every interrupted run) leave zero port instances running. `pgrep -f 'DerivedData/Build/Products.*MacOS/Textoryx'` must print nothing before an answer is given (that pattern matches a relative `./build/...` launch too, and cannot match CrossOver). This applies to QA harnesses, ad-hoc launches, self-test runs, and screenshots alike. **Never** kill the CrossOver / Windows Notepad++ — the pattern is always the build tree's output path (`DerivedData/Build/Products.*MacOS/Textoryx`), never a bare `Notepad` glob. Ad-hoc probes must be launched with the harness's guard or killed inside the same command, never left for a later step.

7. **NO SUB-AGENTS (user rule 2026-12-08, reconfirmed 2026-12-09, 2026-12-10, 2026-12-11
   and 2026-12-24 — "write this down in
   your memory").** All work is done directly by the single
   working agent: no `subagent` tool calls, no spawned explorers, no parallel agent
   runs — not for research, not for code, not for verification. This replaces the
   earlier "one sub-agent at a time" allowance, which caused too many problems. Read
   and search the codebase directly (and batch independent shell/read calls in one
   message when that is faster).

8. **THE DOCK IS THE USER'S SCREEN (user rule 2026-12-08, restated 2026-12-09:
   ONE LAUNCH = ONE DOCK SPOT, ALWAYS).** A pile of blank application tiles (they said
   `Notepad++` until Phase 97 renamed the product; a dead one says nothing at all) in
   the user's Dock is cleared only by restarting the Dock, so the rules are about never
   making one, not about mopping one up. And the cause is NOT only overlapping instances — that
   belief was wrong and it hid the real one: **a single process makes a tile per
   activation.** Every `-[NSApplication activateIgnoringOtherApps:]` (and any activation
   policy change) is a front-application change, and the Dock answers each one by
   inserting a NEW tile; its duplicate-cleanup pass runs once, so a burst leaves the rest
   forever. Measured 2026-12-09 with `/usr/bin/log show`: one process, one check-in, 25
   `SETFRONT` in 450 ms, 20 tiles inserted, 18 left behind — no process behind any of
   them, and no quit removes them. The rules that follow:
   - **A launch of the application must own exactly one Dock spot and leave nothing
     behind.** The self-test suite is therefore opt-in (`NPP_QA_SELFTEST=1`, and inside
     `#if DEBUG`, so a packaged build cannot run it): a launch a user makes runs no suite,
     steals no focus and adds no tiles. A launch that DOES run the suite never has a Dock
     tile at all — `NppLaunchStaysOutOfDock()` is the single predicate that decides it, in
     `main()` and in every policy change the tray roads make. Do not add a second copy of
     that question: the first version asked it twice, a Phase-70 policy restore answered
     the wrong one mid-suite, and the Dock went 23 → 41 in one step. `qa/phase73/run.sh`'s
     `launch` step measures both halves on every sweep, so a regression fails a test
     instead of landing on the user's screen.
   - **Never restore a Regular policy just because a QA phase ended.** Activations made
     while Accessory are not harmless, merely unmaterialized; becoming Regular
     materializes every one of them at once.
   - **One instance at a time, and prove it between launches.** Before each launch
     `pgrep` the build tree's output path and require zero; after each mode require
     zero again. Never run two harnesses, or one harness while an earlier instance
     is still alive. Measured with a fresh Dock: one instance adds exactly one tile
     and releases it when it exits (SIGTERM or SIGKILL alike) — it is the overlap
     that leaves tiles behind.
   - **QA launches carry `NPP_QA_NO_DOCK=1`** (a QA-only seam, `main.mm`): the
     instance runs as an accessory app, which is the one activation policy with no
     Dock tile at all, so a harness cannot litter the Dock even if it dies badly or
     overlaps. Windows, key handling and popups all work; a popup the app tracks
     *itself* does not (an accessory app is not the active one), which is why
     `qa/phase72`'s tab shot is produced by a real right-click instead. The tray
     roads record the policy they want through `nppSetTrayActivationPolicy`, so the
     seam never weakens a Phase-70 check.
   - **Every harness sets it, `qa/phase70` included — since Phase 73.** p70 used to
     stay off the seam because its modes asserted on the live policy (`bgOnly=`), and
     that cost the user up to two tiles a run. The assertion moved: the two tray roads
     now log the policy they asked for (`p70-qa: hideMainWindowToTray
     wanted=accessory` / `… showMainWindowFromTray wanted=regular`), which is the same
     value the Phase-70 suite checks read, and the Dock itself is measured by one
     dedicated mode, `qa/phase70/run.sh tile`, which boots WITHOUT the seam, counts our
     Dock tiles with the window up (+1) and again once the instance is hidden (back to
     the baseline, the process still alive), and then ends the instance **while it is
     hidden** — the state in which there is no tile left to remember. Measured 23 → 24
     → 23 → 23 on the day the rule was written, zero residue.
   - **The count is OUR tiles, never the Dock's size (measured 2026-12-15).** Every
     harness's `dock_count()` used to count every element of the Dock's list 1, which
     made the witness a measurement of what the user was doing: their CrossOver
     Notepad++ started mid-sweep, the Dock went 23 → 24, and six harnesses reported a
     tile they had not added (`the user's Dock reached 25 for a baseline of 23`) while a
     real leftover of ours could equally have hidden inside a total that moved for
     someone else's reason. It now counts the union of the two things a run here causes:
     tiles named after this product — read from the bundle's `CFBundleName`, never
     hardcoded, because Phase 97 is the proof that a hardcoded name goes blind the day
     the product renames — and blank (`missing value`) tiles, which a killed instance
     leaves and a grep for the product's name cannot see. `dock_total()` still reports
     the Dock's size, so a reader can see the whole screen; it is not what is judged.
   - **No harness launches bare.** Every launch carries `-settingsDir=<throwaway>` +
     `NPP_QA_INSTANCE_DIR=<throwaway>` and is ended with SIGTERM, `kill -9` only for an
     instance that ignores it. That became possible for the startup suite too in Phase
     73: `load()` re-applies the command-line settings dir to `_userPath`
     (`Parameters.cpp:347-362`, verbatim), so `-settingsDir=` used to undo every suite
     block's own temp tree and a block that trusted its read-back threw — which is why
     every harness used to run the suite on the **user's own config dir**. The suite now
     neutralizes the command-line dir for its own duration and puts it back with the
     rest of the pinned state (see `-[AppDelegate _runEditorSelfTests]`). **Redirecting
     `HOME` does nothing** — `NSHomeDirectory()` answers from
     `getpwuid()->pw_dir`, not `$HOME` (measured: a `HOME=/tmp/…` launch wrote
     nothing there and wrote the user's `session.xml` instead, while its harness
     reported "unchanged" because the harness expanded `$HOME` too). Measured cost
     of a bare clean exit, twice: the user's `session.xml` rewritten
     (`9ddb06b8… → 517ab4e1… → 34731010…`, both restored from the port's own
     `session.xml.inCaseOfCorruption.bak`) and `<History nbMaxFile>` in `config.xml`
     reset from the user's 30 to the built-in 10. That measured cost is the reason the
     rule is "never launch bare" rather than "never quit a bare launch": a bare
     `kill -9` still leaves the tile, and the suite writes `config.xml` as it runs.
   - **The aggregate check is `qa/phase73/run.sh`** — the suite twice (a pristine tree
     and a copy of the user's, both must answer the current
      baseline — 199 / 159 / 3426 since Phase 74) plus the six Segment
     I harnesses, with the user's plugin tree, `session.xml` and Dock item count taken
     as witnesses before and after, and a per-step Dock reading so a tile can be
     attributed. One measured wrinkle: a full 13-mode `qa/phase68` run leaves **one
     blank tile at the moment it ends and the Dock takes it back within ~10 s** (23 →
     24 at t+0, 23 from t+10 on; every mode individually leaves none), so the sweep
     waits for the Dock to settle before it judges it, and a leftover — the kind that
     never goes back — still fails.
   - **A road that lets Launch Services start the bundle is a BARE launch, whatever the
     harness has in its environment.** `NSPerformService`, `open -a`, a double-clicked
     document or a Services verb can start the registered `.app` with no arguments at all
     and no inherited env — so no `-settingsDir`, no `NPP_QA_NO_DOCK`, and no pid the
     harness knows about. Measured: with one of the harness's own instances alive, such an
     attempt is absorbed and nothing is written; with none alive it started the built app,
     rewrote the user's `config.xml` and left a Dock tile nobody could end. So a mode that
     triggers one must first have its own sandboxed instance running, and must then assert
     `pgrep -f <build tree>` still counts exactly one (`qa/phase70`'s `services` mode does
     both).
   - **A QA screenshot raises its window; it never activates the app.** An accessory
     instance cannot become the front application at any price, because activation is
     exactly what makes the Dock insert a tile — so `activateIgnoringOtherApps:` and the
     AppleScript `set frontmost` recipe are both unavailable to a harness that keeps the
     user's Dock clean. Use `[window orderFrontRegardless:]`, then wait one run-loop pass
     (AppKit composites after the call returns) before `screencapture`. Measured
     2026-12-09: the first five Phase-74 captures were of whatever window happened to be in
     front, three of them byte-identical to each other, and every one of them still passed
     the harness's own "it launched" check.
   - **`killall Dock` is a repair, not a teardown** — something the user has to
     accept. Use it only when the Dock is already littered, and say so, and say that the
     run that littered it was yours.
   - **`log` is shadowed by a zsh function in this shell.** `log show ...` answers "too
     many arguments" and every query looks empty, which turns a diagnosable event into a
     mystery. The tool is `/usr/bin/log show --start ... --end ... --info --debug
     --predicate '...'`; it is what names the process that made a Dock tile, and it is
     worth reading before theorising about one.

## Icon and asset rule (since Phase 74)

- **An asset is ported when the UI draws it.** A PNG in `Resources/` that no view resolves
  is not a ported icon, and a green file-level check does not make it one. Every phase that
  touches art must answer both questions: is the file in the `.app` the build produced, and
  does the running application resolve it.
- **`python3 tools/extract_icons.py --verify` must stay green.** It walks all 327 files of
  `PowerEditor/src/icons`, pixel-compares the ones the port ships, and requires a named
  disposition (`dead` / `blank` / `colour` / `app-icon`) for the rest, so no reference file
  may be neither shipped nor explained. When the reference tree gains a file, add the asset
  or add its disposition — never narrow the walk.
- **Never invent a glyph.** No SF Symbol, no hand-drawn stand-in, for art the Windows
  original has. If the surface that would draw it does not exist yet, ship the art and say
  plainly that it is unwired — that is how `about/chameleon` landed.
- **The dark theme's art is a different file, not a tint.** The reference swaps image lists
  (`ToolBar.cpp:502-528`) between `icons/light/...` and `icons/dark/...`; 0 of 47 regular
  toolbar icons match their twin. Resolve the theme's own name (`tbThemeImage()`) rather
  than recolouring one bitmap, and do not invent a `-dark` twin for art the reference has no
  `_DM` id for — the `std-` classic bitmaps have none, and the harness fails if one appears.
- **Exact hexes do not survive a screenshot.** `screencapture` writes the display's colour
  space, so `#0078D4` lands near itself and a literal comparison fails for reasons unrelated
  to the port. Assert the contrast *sign* against a rect the app itself reports
  (`qa/phase74/pngband.py` is the pattern), and keep exact-pixel comparisons inside the
  process, where both rasters come from the same colour space.

## Visual parity rule (since Phase 75)

- **The reference's source is the authority, never the reference's pixels.** CrossOver and
  Wine disagree with the source they are running: they render `COLOR_BTNFACE` `#F5F5F5` where
  `Notepad++` asks for `0x00F0F0F0`, their status control measures ~3pt taller than the
  themed Win32 one, their title bar is `#303030` in light mode, and Win32 Scintilla draws a
  point size at `MulDiv(pt, 96, 72)` device px where the Cocoa port uses macOS points. Copying
  those numbers would make the port wrong on the platform it actually runs on. Adjudicate the
  delta with its citation — the `ADJUDICATED` verdict in `qa/phase75/mainwindow.py` — rather
  than widening a tolerance or matching the emulator.
- **Never compare absolute positions between the two applications.** They are different sizes
  with different chrome above and below the client area. Compare distances between edges the
  application itself draws, and take horizontal measures from the right edge: the status bar
  is right-anchored, so an 860pt window and a 1000pt window agree from the right and differ on
  the left by design.
- **Capture by window id; activate nothing.** `screencapture -x -o -l<id>` (`tools/nppshot.py`)
  asks the window server for that window's bits, so the user's reference app is never raised,
  moved or clicked and the port never needs an activation — which is exactly what puts a Dock
  tile on the user's screen (hard constraint 8). Key window identity on **pid, not owner
  name**: the CrossOver reference's owner name is `Notepad++`, the same name the port answers
  to, and a name-keyed finder cannot tell them apart.
- **Measure a capture; do not look at it.** An image in the conversation is the most expensive
  thing an agent can spend and it is not repeatable. Band models, column runs, colour
  histograms and Vision text (`tools/nppocr`) answer the same questions in numbers. The engine
  lives in `tools/` for every phase's screens; the per-state tolerances and adjudications live
  in `qa/phaseNN/`. A comparison that has to be eyeballed is a comparison that cannot be
  re-run.
- **A launch opens an empty "new 1".** The boot document is the reference's own
  (`FileManager::newEmptyDocument()`, `Buffer.cpp:1882-1896`, `NewDocDefaultSettings` at
  `Parameters.h:496-506`). The Phase-3 C++ demo document is a QA **fixture**:
  `NPP_QA_DEMO_DOC=1` (or the suite) installs it via `NppQaDemoDocumentRequested()`, and a
  harness that wants it must name it. Nothing may make the boot install text, documents or art
  that the reference does not install — that is how 74 phases of green behaviour checks shipped
  a wrong first screen.

## Behaviour parity rule (since Phase 76)

- **An expectation must name its authority.** Every golden in `qa/phase76/golden/` says in its
  own header whether its values came from an independent oracle (Python `codecs`, Python's XML
  parser, the `SCFIND_*`/`SCE_USER_*` constants parsed out of the vendored headers), from the
  reference's source with a `file:line` citation, or from the shared vendored engine. A value
  typed by hand next to the code it tests is self-confirming: Phase 76's first corpus run found a
  Phase-13 assertion that had been pinning a **defect** (46 greyed menu items whose command had
  no body at all) as intended behaviour for 60 phases, because `[disp validateMenuItem:…] == NO`
  was written down on the day the feature was missing and nobody went back.
- **Never type a constant both programs already share.** Scintilla 5 moved `SCFIND_REGEXP` to
  `0x00200000` and `SCFIND_POSIX` to `0x00400000`; a corpus written from Scintilla-4 memory
  "proves" the port wrong. Parse the header (`qa/phase76/search.py`), and let the generator
  refuse when the name is missing.
- **A golden must describe the model after the reader, not the file as written.** `writeSession`
  emits all 35 attributes with the reader's defaults, `untitleTabRenamed` only when on
  (`Parameters.cpp:4925`), and pugixml writes an empty element as `<X />` **with the space**.
  Each of those three was a false failure of a correct port until it was written down.
- **Gate a corpus so it stays additive.** The Phase-76 block does nothing unless
  `NPP_QA_P76_GOLDEN` is set, and `qa/phase76/run.sh` pins both numbers — 3471 with the corpus,
  the 3426 every other harness pins without it. A new corpus that shifts a shared total silently
  invalidates the harnesses that assert it.
- **Pin the suites' check counts, not just their ALL.** `NppSelfTest.cpp:1009` opens the shipped
  `english.xml` through a working-directory-relative path and skips its four checks when the
  open fails, so a harness launched from outside the port root printed a green "ALL 195 checks
  passed". `qa/phase73`/`74`/`75`/`76` now `cd` to the root; a harness that only greps for `ALL`
  keeps missing that class, so require the exact number.

## Documentation rule (mandatory, applies to every phase)

- **Document everything while developing, not after.** Each phase must leave its documentation updated in the same step it completes:
  - `docs/PHASE_LOG.md` — mark the phase ✅, append a log entry (what was implemented, files touched, decisions, verification evidence, known gaps).
  - `docs/PORTING_MAP.md` — update module status (`ported` / `in-progress` / `not started`) whenever a module's state changes.
  - New platform-equivalent mechanisms get their own doc under `docs/` (e.g. `PLUGIN_API.md` for the macOS plugin system).
- **`docs/PHASE_LOG.md` always shows the current phase** and the full 88-phase ✅/⬜ pipeline table (Phase 0 → Phase 87 — the count was 81 until the pre-Phase-53 re-grouping added the Preferences pages, and 84 until Phases 84-87 were opened for the four known defects; the ✅ rows are the progress count).
- At the end of each phase: stop, recap the implementation, print the status table, and wait for the user to say *continue* before starting the next phase.

## Phase workflow

- 88 phases: **Phase 0 → Phase 87** (11 segments A–K). Small, focused steps only.
  Segment K is not features: Phases 84-87 are the four open issues recorded in
  `docs/HANDOVER.md`, one each, and a phase is opened for a defect for the same reason
  a bug gets a number — work that is written down but not scheduled does not happen.
- One phase = one focused change set. Do not bundle unrelated work.
- Every phase must end with: (a) the project builds in Xcode, (b) the phase is verified (build/run/screenshot), (c) docs updated, (d) status table shown to the user.
- **Before that recap: `pgrep -f 'notepad-plus-plus-macos/build'` returns nothing.** One instance while working, zero when reporting (hard constraint 6). A QA script must kill its instances on every exit path, including a signal — see the `trap ... EXIT INT TERM HUP` at the top of `qa/phase70/run.sh`.

## Porting conventions

- Windows reference code is **copied** into this project and adapted; the copy keeps original file names where practical so line-by-line parity with the Windows source can be audited.
- Ported C++ keeps the original class names (`Buffer`, `BufferSet`, `Finder`, `NppParameters`, …) and the original command IDs (`IDM_FILE_SAVE`, …) for 1:1 traceability.
- macOS UI code lives in Objective-C++ (`*.mm`); shared logic lives in the `NppCore` C++ static library.
- Third-party sources vendored from the reference repo: Scintilla 5.6.9 (+ Cocoa frontend), Lexilla 5.5.5, pugixml, uchardet, nlohmann/json, Boost.Regex (boostregex), MD5/SHA/HMAC. Vendored copies are recorded in `docs/PORTING_MAP.md`.

## Build

- **Regenerate the project** (after editing `project.yml`): `xcodegen generate`
- **Open & build:** `Textoryx.xcodeproj` in Xcode 16+ (⌘R). Scheme: **Notepad++**.
- CLI: `xcodebuild -project Textoryx.xcodeproj -scheme Textoryx -configuration Debug -destination 'platform=macOS' build`
- QA harness: `tools/build_and_screenshot.sh` builds, launches, and captures a screenshot to `qa/` (added Phase 5).
- **Screenshot budget (user rule 2026-11-22):** screenshots are expected and wanted, but take them *sparingly* — each one must prove or show something (a state change, a parity comparison, a bug's before/after). Do not re-capture unchanged state to debug automation; prefer console/AX logs for that. Roughly **30 captures in one working session overloads the user's machine** — stay well under it; ~3–6 per phase is the norm. Archive only the ones cited in `PHASE_LOG.md` under `qa/phaseNN-*/`.
- **Screenshot technique (until the Phase 5 harness exists):** launch the built binary, then before `screencapture` raise the window and mark the app frontmost via AppleScript (`set frontmost … ; perform action "AXRaise" of window 1`), read `{position, size}` of window 1, and `screencapture -x -o -R<x,y,w,h>`. Without the raise, a covering window lands in the shot.

## Project layout

```
project.yml                 XcodeGen source of truth (regenerates Textoryx.xcodeproj)
NppCore/                    Ported C++ core (static lib). NO <windows.h> / NO <AppKit/*>.
  include/  src/
Sources/App/                Objective-C++ / AppKit UI shell (main.mm, AppDelegate, Info.plist)
docs/                       PORTING_MAP.md, PHASE_LOG.md, and per-feature docs
qa/                         Screenshots + parity tests (per-phase folders)
Vendor/                     (Phase 2+) Scintilla/Lexilla/third-party copies
```

## Validation

- Before opening any PR / publishing: all builds pass, golden parity tests (`qa/`, from Phase 73) pass.
- Screenshot every UI-visible phase with `tools/build_and_screenshot.sh` and compare against Windows reference shots in `qa/reference/`.
