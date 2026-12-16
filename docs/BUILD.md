# BUILD.md — how to build, run, and QA the macOS port

## Requirements

| Tool | Version | Notes |
|---|---|---|
| macOS | 15 Sequoia | deployment target of every target |
| Xcode | 16+ | Apple Silicon (`arm64`) only |
| [XcodeGen](https://github.com/yonaskolb/XcodeGen) | 2.x | `brew install xcodegen` — only needed to regenerate the project; the `.xcodeproj` is committed, so a clone builds without it |

## Project structure

| Path | Contents |
|---|---|
| `project.yml` | **Source of truth** for the Xcode project (targets, settings, sources) |
| `Textoryx.xcodeproj` | **Committed**, so a clone opens and builds; generated from `project.yml` — regenerate with `xcodegen generate` after editing `project.yml` or adding files, and commit the project in the same change |
| `Sources/App/` | Objective-C++/AppKit application layer (`main.mm`, `AppDelegate`, UI) |
| `NppCore/` | Platform-independent C++ static library (ported Notepad++ logic; **no `<windows.h>`, no AppKit**) |
| `Vendor/scintilla/` | Scintilla 5.6.9 + Cocoa frontend, byte-identical copies (`VENDORED.md` records provenance) |
| `Vendor/lexilla/` | Lexilla 5.5.5, byte-identical copies + minimal `winshim/windows.h` (documented) |
| `docs/` | This documentation set |
| `qa/` | Per-phase build evidence: `build.log`, `console.log`, `screenshot.png` |
| `tools/` | QA + automation scripts |

## Build

The project file is committed, so a clone builds as it stands: open
`Textoryx.xcodeproj`, pick the **Textoryx** scheme, and press Build. The scheme's
default configuration is **Release**, so the Build button and ⌘R produce the shipping
program: `NDEBUG`, optimized, `ENABLE_NS_ASSERTIONS = NO`, and the self-test suite out of
reach (the road to it is `#if DEBUG`). Debug is the flip — Edit Scheme ▸ Run ▸ Build
Configuration, or `-configuration Debug` on the command line — and it is what anyone
working on the C++ suites wants. What `project.yml` owns is the *contents* of that project
— its per-target `sources` globs — so a file you add to `Sources/`, `NppCore/` or
`Vendor/` joins the build only on the next `xcodegen generate`, and the regenerated
project belongs in the same commit as the file it picked up.

```sh
# `xcodegen generate` is only needed after editing project.yml or adding a source
# file; the project file itself is committed, so a clone can start at xcodebuild.
xcodegen generate
xcodebuild -project Textoryx.xcodeproj -scheme Textoryx \
    -configuration Release -destination 'platform=macOS' build
```

Product: `build/Products/<Configuration>/Textoryx.app`, always.
`project.yml` pins `SYMROOT` and `OBJROOT` there, so the Xcode Build button, `xcodebuild`
and every harness write the same tree, and **Product ▸ Show Build Folder in Finder** opens
a folder inside the repository rather than a hashed one under `~/Library`. `build/` is
git-ignored and a clone creates it on its first build. Xcode still keeps its own logs and
index in `~/Library/Developer/Xcode/DerivedData`, as it does for every project; those are
not build products. Every harness names `-configuration Debug` explicitly — the suite is
`#if DEBUG` — and `tools/package.py` reads its input from this same directory.

Or simply open `Textoryx.xcodeproj` in Xcode and press ⌘R.

### Targets

| Target | Type | Purpose |
|---|---|---|
| `Textoryx` | app | The application (Objective-C++/AppKit shell + everything below) |
| `NppCore` | static lib | Ported platform-independent C++ logic |
| `ScintillaLib` | static lib | Scintilla 5.6.9 core + Cocoa frontend |
| `LexillaLib` | static lib | Lexilla 5.5.5 lexers (+ `winshim` for `LexUser.cxx`) |

Link order matters: the app links `NppCore`, `LexillaLib`, `ScintillaLib` and
needs `-framework Cocoa` (already in `OTHER_LDFLAGS`).

## Run

```sh
open "…/Debug/Textoryx.app"            # or:
"…/Debug/Textoryx.app/Contents/MacOS/Textoryx"   # console log visible inline
```

On launch the app logs the `NppCore` self-test result (Phase 4+) and the
Scintilla/Lexilla runtime checks (Phase 2–3) — these must stay green.

**What a launch is allowed to say (Phases 91 and 92).** A boot prints four lines: the
version banner, the plugin manager's count, the single-instance socket, and
AppKit's persistence note (`ApplePersistenceIgnoreState` is set in the app's own
domain, because the port restores sessions from `session.xml` the way Windows
does, not through AppKit state restoration). Ending the instance with SIGTERM adds
the `p21:` seam marker, which is the quit path, not the launch.

Phase 92 corrected what Phase 91's version of this paragraph assumed: **the four
lines are what a launch says to stderr, and stderr is not what Xcode shows.** os_log
records are mirrored onto a process's stderr only while a debugger is attached, so the
same binary with the same arguments says 4 lines when it is run directly and **13**
when Xcode runs it. `qa/phase92` is the harness that closes the gap — the only one in
this repository that launches under a debugger — and it classifies every line into the
port's own, AppIntents, Xcode's injection, evidenced system lines, and unexplained,
with unexplained pinned at 0 on all four launches. Of the 13, four are the port's own
and nine are linkd refusing to register the ad-hoc-signed bundle with the App Intents
registry; the nine are pinned to the bundle's `TeamIdentifier`, so signing the build
with an identity that carries a team ([`HANDOVER.md`](HANDOVER.md)) turns the gate into
one that demands 0 without anyone editing a table.

Two things a developer should know from the same measurement:

* **Debug and Release now print the same thing.** Xcode 15+ builds a Debug app as a
  stub whose code is injected at launch, which put `Textoryx.debug.dylib` and
  `__preview.dylib` in `Contents/MacOS` beside the port's own binary and announced the
  injection with a run of `[PreviewsAgentExecutorLibrary]` lines on every debugged boot.
  `ENABLE_DEBUG_DYLIB = NO` (`project.yml`) turns it off: the app has no SwiftUI
  previews, nothing can inject into it, and the Debug product is now the one-binary
  shape the Release product and `tools/package.py` already ship.
* **keep the checkout out of `~/Desktop`.** The port reads its startup directory while
  it loads (`Parameters.cpp:374-378`, the reference's `GetCurrentDirectory`), and macOS
  guards that read when the process started inside Desktop, Documents or Downloads: a
  privacy dialog appears and the launch does not continue until it is answered, with
  the main thread parked in `__getcwd` ← `open$NOCANCEL`. Every rebuild re-signs the
  bundle ad-hoc with a new cdhash, so a previous answer does not stick and the dialog
  comes back. Nothing in the port can dodge it, and an app installed in
  `/Applications` starts with cwd `/` and never asks — but a developer running from
  `~/Desktop` will, which is why `qa/phase92` starts its launches from `/private/tmp`
  and reports a pending privacy dialog when a boot does not arrive.

Anything else a launch prints is a defect to fix at the root, not a line to filter.

## Package (Phase 81)

The build product is not the artifact. `tools/package.py` turns the build product
into the three things a release consists of — a sealed bundle, a disk image, a
portable zip — and `docs/PACKAGING.md` is the document that says why each of them
exists and what the platform's model costs the reference's behaviour.

```sh
python3 tools/package.py plan            # what it would do, touching nothing
python3 tools/package.py all             # stage, sign, verify, dmg, zip, report
python3 qa/phase81/run.sh                # the gate: 12 steps, witnessed
```

**A Release build runs that recipe by itself.** The app target's last build phase
invokes `tools/package.py all` and then re-records the manifest and the two generated
document blocks, so pressing Build or Run can never leave the artifacts describing an
older program than the one you just built. It costs 8 seconds. It is guarded three ways:
on `CONFIGURATION=Release`, because `package.py` reads the Release bundle and packaging
on a Debug build would re-issue the *previous* Release image; on `ACTION=build`, so clean
and analyze produce nothing; and on `NPP_QA_NO_PACKAGE=1`, the escape hatch for a scripted
Release build that must not touch the artifacts. A Debug build therefore touches nothing,
and every harness builds Debug. The one nuisance is deliberate: because packaging is not
reproducible, every Release build dirties `qa/phase83/golden/release.tsv`,
`docs/HANDOVER.md` and `docs/RELEASE_NOTES.md`. Commit those with your change, or revert
them if the build was only a test.

Artifacts go to `build/pkg/<version>/` and are named the way the reference names
its own (`nppSetup.nsi:42-46`): `textoryx.<version>.Installer.arm64.dmg` and
`textoryx.<version>.portable.arm64.zip`. The `<version>` there is the **port's** release
— `NppProductName.h`'s `NppPortVersion`, which is also what the bundle declares —
not the upstream number `NppCore::version()` reports to plugins. A port has two
versions and they answer different questions; `docs/PACKAGING.md`, "Two versions,
because a port has two things to say", is the rule, and `qa/phase81/pkg.py plan`
fails the package when the bundle, the file names and the About dialog stop agreeing
about which release of *this* project a person downloaded.

| | build tree (`xcodebuild`) | package (`tools/package.py`) |
|---|---|---|
| identity | ad-hoc, from `CODE_SIGN_IDENTITY: "-"` | ad-hoc, or `NPP_SIGN_IDENTITY="Developer ID Application: …"` |
| hardened runtime | off (`ENABLE_HARDENED_RUNTIME: NO`) | on (`--options runtime`) |
| entitlements | none | `Resources/Textoryx.entitlements` |
| who it is for | this machine, the debugger, and every `qa/phase*` harness | a user |

The build tree stays unhardened on purpose: the Debug bundle's executable is a
launcher for its own `@rpath` dylib, and the hardened runtime's library validation
refuses an ad-hoc-signed image that is not the host's own team — so a hardened build
tree cannot launch, and cannot load the unsigned plugin bundles the plugin harnesses
dlopen. `qa/phase81`'s `plugins` step measures exactly that, in both directions.

To debug a packaged bundle, run the Debug build from the build tree: the entitlements
file sets `get-task-allow` to `false`, which is what makes a distributed bundle
non-notarizable *and* non-attachable, and that is the reference's own Debug/Release
line (`verifySignedfile.cpp:33-40`).

## Final regression (Phase 82)

Eighty-one phases leave fifteen QA harnesses and twenty-one screenshot pairs behind
them, and "green on the day it was written" is precisely the claim that needs
re-testing. `qa/phase82/` re-runs all of it against the build that ships and writes
the answer into `docs/REGRESSION.md`, whose tables are generated from the golden data
rather than typed in. The three instruments:

```sh
zsh qa/phase82/run.sh                      # every step, about 35 minutes
python3 qa/phase82/sweep.py plan           # which harness runs which, and once each
python3 qa/phase82/sweep.py run            # the fifteen earlier harnesses, logs kept
python3 qa/phase82/sweep.py show           # their totals still add up
python3 qa/phase82/shots.py catalogue      # 21 pairs, every reference capture owned
python3 qa/phase82/shots.py measure        # both halves of every pair, from the images
python3 qa/phase82/labels.py check         # 323 captions vs the .rc that owns each
python3 qa/phase82/shots.py compare        # the shipping build vs the archived captures
python3 qa/phase82/shots.py fresh          # the live reference vs this build, same minute
```

`sweep` is the long step — the whole suite, about 25 minutes. The rest take about ten.

Two findings from it belong in a build guide, because they are about harnesses:

- **A return code is not a result.** Two of the nine sweep invocations (`qa/phase74`
  and `qa/phase75`) exit 0 with a headline that says `passed` rather than `OK`, and
  a suite that prints a total nobody recognises is a suite that stopped reporting. A sweep row is therefore green only
  when the exit status is 0 **and** its log holds no `FAIL` line **and** the headline
  does not say "fail", and `sweep.py show` re-pins the arithmetic: 199 harnesses, 159
  of them shell-or-python, 3460 checks, 3505 with Phase 76's corpus, 3514 with Phase
  77's, 3559 with both.
- **A screenshot harness must prove it photographed the right window.**
  `tools/nppshot.py port` shot "the largest normal-level window of the pid", which for
  a Preferences state is the port's main window (1000x672 pt) and not its dialog
  (870x410 pt): ten dialog states produced ten byte-identical captures and every
  comparison passed. It now takes `--title`, and the captures are distinct.

## The release (Phase 83)

The last phase ships nothing new to the editor; it makes the tree **handable**.
`qa/phase83/` holds the release manifest, the two documents whose every number is
generated (`docs/RELEASE_NOTES.md`, `docs/HANDOVER.md`), and the audit of the 1:1 claim
itself — the mechanism ledger and the plugin-facing message surface, counted from source
and pinned in `golden/`.

```sh
zsh qa/phase83/run.sh                      # all eleven steps, about eight minutes
python3 qa/phase83/audit.py all            # the two ledgers vs their goldens
python3 qa/phase83/audit.py all --bless    # re-measure them after a deliberate change
python3 qa/phase83/release.py manifest     # hash the artifacts of record
python3 qa/phase83/release.py docs --write # regenerate the six blocks
```

Two things here are different from every earlier harness, and both matter to anyone
building this tree:

- **The suite cannot be run from the packaged Release bundle — though its code is in
  there.** The *road* to it is `#if DEBUG`
  (`Sources/App/AppDelegate.mm:1684-1720`, and the same guard in `main.mm`), because its
  ~30 activations each buy a Dock tile. What that does not mean is that a Release binary
  is free of the tests: the check bodies are not guarded, so the shipped executable still
  carries 423 self-test methods among its 14,089 code symbols, and at most 0.8 MB of its
  4.3 MB of code (measured from the symbol table, so interleaved code is counted in) is
  unreachable, strings and all. Guarding those 181 blocks is a real megabyte off the
  artifact, and it is not a drive-by: those files are cited by line number by the
  thousand. `qa/phase83 suite` therefore stages and signs a **Debug** bundle with the same
  tool and flags as the artifact and runs the suite inside it — which is also the only
  way to ask whether the seal and the entitlements permit the suite at all.
- **`docs` is a build step.** The generated blocks in the two documents are rewritten
  from `build/pkg/`, the built bundle, `docs/PLATFORM_MAPPING.md` and the dispatcher, and
  the gate fails if a document and a measurement disagree in either direction. If you
  change a version, a signature, a ledger row or a `case` in the plugin dispatcher, a
  document changes with it or the build goes red.

## QA harness (every phase)

```sh
tools/build_and_screenshot.sh <phase-dir> [--no-build]
```

Does: `xcodegen generate` → `xcodebuild` → launch the app binary directly →
wait for the main window via the Accessibility API → `AXRaise` →
`screencapture -R` of the window → kill the app.

Writes to `qa/<phase-dir>/`:

| File | Contents |
|---|---|
| `build.log` | full `xcodebuild` output (must end `** BUILD SUCCEEDED **`) |
| `console.log` | app stdout/stderr — self-test + phase-specific runtime checks |
| `screenshot.png` | the raised main window |

`--no-build` reuses the existing build (screenshot + console only).

Exit codes: `0` ok · `1` build failed · `2` no window within 20 s.

### Why the harness works the way it does (hard-won notes)

- The app binary is launched **directly** so `$!` is the app PID; a wrapper
  shell would hide it from `System Events … unix id is <pid>`.
- The window is **AXRaised** before `screencapture -x -o -R…`, otherwise
  whatever overlaps the region lands in the shot.
- Screen Recording permission (System Settings → Privacy) must be granted to
  the terminal running the harness, or the PNG is blank/desktop-only.
- Scintilla 5.6.9 API gotchas for runtime checks: `SCI_GETTEXTLENGTH` (not
  `…TEXTLEN`); `SCI_COLOURISE` needs `lParam:-1` with `wParam:0` (inverted
  call hangs the lexer); cpp lexer starts with **empty** keyword lists —
  keywords must be pushed via `SCI_SETKEYWORDS` (see `Sources/App/NppEditorView.mm`).

## Troubleshooting

| Symptom | Fix |
|---|---|
| Missing file after adding it | `xcodegen generate` (sources are globs resolved at generation time) |
| `CreateLexer` undefined | `LexillaLib` not linked, or calling `Lexilla::CreateLexer` — it is a global `extern "C"` symbol |
| Link errors on Cocoa symbols | app target needs `-framework Cocoa` in `OTHER_LDFLAGS` |
| Blank screenshot | grant Screen Recording to the terminal; confirm the app window exists in `console.log` |
| Stale app in screenshots | kill leftover `Textoryx` processes: `pkill -x Textoryx` |
| `Failed to parse entitlements: AMFIUnserializeXML` | the entitlements plist is malformed. An XML comment may not contain two hyphens in a row, which is why `Resources/Textoryx.entitlements` writes flag names as descriptions; `plutil -lint` says so, and `tools/package.py plan` parses the file before it signs anything |
| the staged Debug bundle dies with `Library not loaded: @rpath/Textoryx.debug.dylib` | Xcode's debug-dylib injection, which put that dylib beside the executable and made the hardened runtime's library validation refuse it. **Phase 92 removed the cause**: `ENABLE_DEBUG_DYLIB = NO` (`project.yml`), so `Contents/MacOS` holds one file and the failure has nothing left to load. On a tree from before that change, build without the runtime on; `qa/phase81`'s `plugins` step is the measurement of this |
| the launch stops, and a dialog asks to access files in your Desktop folder | the port reads its startup directory at load (`Parameters.cpp:374-378`) and macOS guards that read inside Desktop, Documents and Downloads. Move the checkout out of a guarded folder, or point the scheme's working directory elsewhere; see "What a launch is allowed to say" above |
| `spctl --assess` answers `accepted` for an ad-hoc bundle | Gatekeeper is disabled on this machine (`override=security disabled` in the reason). The verdict is inconclusive, not green: `tools/package.py verify` says so rather than reporting a pass |
| a bundle packed with `zip` fails verification after unpacking | pack with `ditto -c -k --sequesterRsrc --keepParent` — it is the archiver that preserves the permission bits and symlinks a code signature covers |
| the console fills with `CoreUI: -[CUICatalog initWithName:fromBundle:error:] unable to find a bundle` at launch (os_log only — stderr stays clean, so a harness that reads stderr sees nothing) | the bundle has no `Contents/Resources/Assets.car`: `xcodegen generate` was skipped, or `Resources/Assets.xcassets` is gone, so every `+[NSImage imageNamed:]` lookup logs a failed open — 222 records a launch, because dark-mode resolution names `-dark` and `-light` before the base name. `ls` the bundle, then `assetutil --info …/Assets.car`; `qa/phase91`'s `art` and `console` steps both measure it |
| `Wait cursor is invalid.` / `Reverse arrow cursor is invalid.` at launch | `Resources/mac_cursor_busy.tiff` or `mac_cursor_flipped.tiff` is not in the bundle, so `+[ScintillaView initialize]` falls back to `arrowCursor` and `SCI_SETCURSOR`'s wait and reverse-arrow shapes draw an arrow. Regenerate with `python3 tools/convert_scintilla_cursors.py` and rebuild — the PNGs under `Vendor/scintilla/cocoa/res/` cannot help: they belong to a static library, and the code asks for a TIFF |
