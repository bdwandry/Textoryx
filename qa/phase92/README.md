# Phase 92 — the console Xcode shows, measured instead of assumed

## The report

> "Ok really, you removed ALL warnings and errors? Huh Weird, cause why am I
> getting these when I launch the app. Remember, the main goal is to clean up
> and remove all warning and errors"
> — user report, 2026-12-13, one day after Phase 91 closed, with 13 lines pasted.

Phase 91 had put two of those lines in its "documented rather than fixed"
section. The verb was wrong. They were not documented, they were unmeasured —
and the harness that should have caught them was reading the wrong surface.

## Why ninety-one phases of harnesses reported a clean boot

Every harness in this repository does the same thing: run
`Contents/MacOS/Textoryx` and read its stderr. Xcode does not do that. It
attaches a debugger, and **while a debugger is attached, os_log records are
mirrored onto the process's stderr**. Records from Apple frameworks therefore
exist in one console and not the other, and `qa/` was reading the quiet one.

The same binary, the same arguments, both ways, from this harness (`console`):

| launched | console lines |
|---|---|
| directly, as every harness here did | **4** — the port's own, and nothing else |
| under a debugger, as Xcode launches it | **13** — the same 4 plus 9 |

That is the whole discrepancy, and it is why the 2026-12-13 report looked
unreproducible: it was reproducible, just not on the surface being read.

## The 13 lines, by family

| records | the line | whose, and what Phase 92 did |
|---|---|---|
| 4 | `Textoryx v1.0.0 (port of Notepad++ 8.9.9.1) — NppCore linked, C++ ABI OK`, `NppPluginsManager: N plugin(s) loaded …`, `NppInstance: receiver listening (…)`, and the quit-path marker | **the port's own** — kept, deliberately: they are the four lines that say a boot happened, and four other harnesses grep for them |
| 9 | `[Connection] Unable to get remoteObjectProxy …` ×4, `[Connection] Unable to re-register with Process Instance Registry …` ×3, `[Connection] Will NOT re-try to establish the connection`, `[Application] Error registering app with AppIntents framework: …` | **AppIntents**, and not removable without a signing identity — see below |
| 1, sometimes | `[Common] Unable to obtain a task name port right for pid 174: (os/kern) failure (0x5)` | **BaseBoard**, about a system process (pid 174 is not the port). Reported, not pinned: it appeared in 1 of 3 runs |
| a run, Debug only | `[PreviewsAgentExecutorLibrary] Looking up debug dylib install name` … `Found debug dylib install name string \`@rpath/Textoryx.debug.dylib\`` … `Debug dylib handle: 0x6f738a20` … | **Xcode's debug-dylib injection** — **fixed**, see below. Its line count is deliberately not pinned; the row that is pinned says **0** |

The 9 AppIntents lines are deterministic: 9 lines, 4 distinct shapes, in every
run, on both configurations. `console` pins the count *and* the shape count,
because a fifth shape would mean a different failure wearing the same clothes.

## Fixed: Xcode's debug-dylib injection (`ENABLE_DEBUG_DYLIB = NO`)

Xcode 15+ turns the debug dylib on by default for app targets. It rebuilds the
product as a stub whose real code is injected at launch, so
`Textoryx.app/Contents/MacOS` carried three files instead of one:

```
before Phase 92:   Notepad++   Textoryx.debug.dylib   __preview.dylib
after  Phase 92:   Notepad++
```

The feature exists for SwiftUI Previews' hot reload. This app has no previews,
nothing can inject into it, and while a debugger is attached the injection
announces itself with a run of `[PreviewsAgentExecutorLibrary]` lines — which is
why a Debug launch said more than a Release one. How many lines that run was is
not stated: the first measurement caught the family while the instance was still
booting, so it saw a prefix of it, and a number copied from a prefix would be a
made-up number. The number that is pinned is the one that says 0 today. Turning
the setting off makes the Debug product the same shape as the Release product,
which is what every harness here measures and what `tools/package.py` ships. The
build after the change: `** BUILD SUCCEEDED **`, 0 warnings, 0 errors.

## Not fixable in code: the 9 AppIntents lines want a team ID

AppKit registers every app with the App Intents process-instance registry while
it finishes launching. This harness catches the request at the moment the
connection is created (`reason`):

```
#00 libxpc.dylib`xpc_connection_create_mach_service        ← com.apple.linkd.autoShortcut
#01 Foundation`-[NSXPCConnection initWithMachServiceName:options:]
#02 LinkServices`+[NSXPCConnection(ApplicationService) ln_applicationServiceWithError:]
#03 AppIntents`-[LNProcessInstanceRegistryClient _makeXPCConnection]
#04 AppIntents`-[LNProcessInstanceRegistryClient _performRegistrationWithCompletionHandler:]
```

linkd answers it, in the same run, with its own two records:

```
Failed to generate bundleIdentity: -Unable to get teamId from org.textoryx.macos
Rejecting invalid client due to requiresValidatedBundle
```

because the bundle is signed ad-hoc: `project.yml` pins `CODE_SIGN_STYLE
Manual` and `CODE_SIGN_IDENTITY "-"`, so `codesign -dvv` reports
`TeamIdentifier=not set` — and a team ID is exactly what linkd wants.
AppIntents then retries four times on a 0.5/1/2/4 s backoff, which is why the
refusal is 9 lines and not 1.

The comparison that settles it is on this machine, in the same log: Bambu Studio
(`TeamIdentifier=T3UBR9Y3B2`) launches, asks for the same service in the same
second, and linkd answers `Emitting connection accepted [thirdParty]`, the audit
record `appintents:register process` is written, and **no error record is
produced at all** — its own errors were for its `WebContent` children.

So the fix is a certificate. The owner has none and does not want one, which is
the project's decision, not a gap in this phase. `expected.txt` therefore pins
the expectation to the signature rather than to a memory: `run.sh` reads
`TeamIdentifier` out of the bundle and picks `appintents-unsigned 9` or
`appintents-signed 0`. Sign the bundle for real and the same harness starts
demanding silence.

### Ruled out by measurement, not by reading

| idea | how it was tested | result |
|---|---|---|
| a bundle-side opt-out | `-[LSApplicationRecord(LNAdditions) ln_isAppIntentsEnabled]` is the property that decides whether a bundle is App-Intents enabled. Breakpoints on it resolve to **3 live addresses** (`ls-gate-live = 3`, lldb's own report) | consulted **0 times** on this path (`ls-gate-consulted = 0`), so there is nothing to set from the bundle |
| the hardened runtime | staged bundle with `ENABLE_HARDENED_RUNTIME`, identical launch | identical 9 lines |
| the launch method | `exec` of the binary vs `open` of the bundle | both refused, both 9 lines |
| an entitlement | `com.apple.private.appintents.bypass-bundle-validation` | present in linkd's own requirements; Apple-only, cannot be granted to a third-party bundle |
| a self-signed identity | built one (`OU=P92QA00000`) | abandoned: it only became a valid identity after macOS raised a trust-settings authorization dialog, which is the same kind of intrusion this phase is trying to remove. Reverted completely — the keychain search list is restored, the temporary keychain is gone, the user's trust settings hold exactly the 18 certificates they held before with zero entries for this port, and `security find-identity` reports 0 valid identities |

## The privacy dialog, and why a launch sometimes "never boots"

The port reads its own startup directory while it loads — `NppCore/src/
Parameters.cpp:374-378`, Phase 56's mapping of the reference's
`GetCurrentDirectory`. macOS guards that read when the directory the process
started in is one of the privacy folders (Desktop, Documents, Downloads), and
the answer is a dialog on the user's screen:

> "Notepad++" would like to access files in your Desktop folder.

The launch does not continue until it is answered. A `sample` taken while this
harness was waiting for a boot that never came shows exactly where it sits:

```
__open_nocancel   open$NOCANCEL   __getcwd   __private_getcwd
NppParameters::load(...) at Parameters.cpp:376
main(...) at main.mm:298
```

Three consequences, all handled:

* **this checkout lives in `~/Desktop`**, so a launch started from it asks the
  user a privacy question, and every rebuild re-signs the bundle ad-hoc with a
  new cdhash, so a previous answer does not stick. Nothing in the port can dodge
  it: Darwin's `getcwd()` answers from `$PWD` when `$PWD` agrees with the real
  cwd, and opens the directory only when it has to, and any way of learning the
  cwd needs that directory. An app installed in `/Applications` starts with cwd
  `/` and never asks. For a developer, the fix is placement — keep the checkout
  outside `~/Desktop`, or set the scheme's working directory to something outside
  the guarded folders.
* **the harness no longer pokes it**: `LAUNCH_CWD=/private/tmp`, so every launch
  the console steps make starts outside the guarded folders. That is also closer
  to a normal install, not further from it.
* **a launch that never boots now says so properly**: the failing branch takes a
  `sample` of the target and, when the main thread is in `__getcwd`, says it is
  waiting on a privacy dialog and what to do about it, instead of reporting a
  bare "never finished booting" — which is what an earlier version of this file
  did while the user was looking at a dialog on their screen.

The `suite` step is the one launch that must start from the repository:
`NppSelfTest.cpp` opens `Resources/localization/english.xml` through a path
relative to the cwd and *skips* its four english.xml checks when that open
fails, so a suite run from anywhere else reports 195 and calls it a pass. That
step therefore `cd`s to the port root and exports a matching `PWD`, which keeps
the value the reference would have had and leaves the dialog unasked.

## How this harness was validated

Four of its own bugs were found by making it prove itself, and each is now a
guard rather than a lesson:

* **a zero that meant nothing.** The first version armed the LaunchServices gate
  breakpoints by name before launch. lldb reports those as "no locations
  (pending)" and never resolves them, so `ls-gate-consulted = 0` was a *missing
  symbol*, not a negative result. The row now pins lldb's own
  "`N` locations added to breakpoint 1" line (`ls-gate-live = 3`) before the zero
  is allowed to mean anything.
* **an inverted boot check.** `grep -q "receiver listening" && bad …` reported
  "never finished booting" for a launch that had booted. The debugger-facing
  console is exactly the thing this phase is about, so a check that fails on
  success is the worst possible bug here.
* **carriage returns.** lldb runs the instance through a pty, so a console line
  ends `\r\n` under a debugger and `\n` without one. The `\r` sits after the last
  character and silently breaks every end-anchored pattern: the first run
  classified the version banner as a line in no family. `messages()` strips it.
* **ending the launch was part of the measurement.** Killing the debugger leaves
  the traced process's fate to chance — once it ran its quit path, once it was
  killed mid-launch. The instance now gets `SIGTERM` itself, with lldb told to
  pass it through (`process handle SIGTERM --stop false`) rather than stop on it,
  and `attached-quit-gracefully-*` pins lldb's own `exited with status = 0`. The
  one difference between the two launches is the debugger, not how the process
  died, so the two `own` counts are comparable line for line.

A scripted lldb callback must also return the right boolean: **`True` STOPS,
`False` CONTINUES.** Returning `True` in the chain probe parked the process at
every mach service it created and a Debug instance sat in the debugger for 100 s
without finishing its boot — a measurement of nothing. Both callbacks continue,
and the name is read straight out of the process's memory rather than through
the expression parser.

## Measured

| | before | after |
|---|---|---|
| files in `Contents/MacOS` (Debug) | 3 — `Notepad++`, `Textoryx.debug.dylib`, `__preview.dylib` | **1** — `Notepad++` |
| `[PreviewsAgentExecutorLibrary]` lines, Debug under a debugger | a run of them, named only as "lines in no family" until Phase 92 gave them one | **0**, pinned, on both configurations |
| console lines, either bundle, no debugger | 4 | **4** |
| console lines in no family | — | **0**, both bundles, both surfaces |
| console lines dropped for want of a prefix | — | **0** — a line the prefix does not match would be invisible to every row here |
| AppIntents lines, shapes | 9 in 4 shapes | 9 in 4 shapes, pinned, and the expectation follows `TeamIdentifier` |
| self-test totals | 199 / 159 / 3457 | **199 / 159 / 3457** |
| build | — | `** BUILD SUCCEEDED **`, 0 warnings, 0 errors |
| the user's Dock, settings tree, `session.xml` | — | untouched, 23 items, `7743828794cf52c2b1e5b61210e66b46` / `63f46d83773162719eaeb61f6d168808` |

## What this phase changed outside itself

Two things the measurement dragged into the open, both fixed where they live:

* **`project.yml`** — `ENABLE_DEBUG_DYLIB = NO`, described above. Two files left
  `Contents/MacOS` and nine console lines stopped.
* **ten harnesses launched their suite from the wrong directory.** `qa/phase68`,
  `qa/phase70`, `qa/phase71`, `qa/phase72`, `qa/phase78`, `qa/phase79`,
  `qa/phase80`, `qa/phase81`, `qa/phase83` and `qa/phase86` ran the self-test with
  whatever cwd they were invoked with, while `NppSelfTest.cpp` opens
  `Resources/localization/english.xml` by a path relative to the cwd and **skips**
  its four english.xml checks when that open fails — so from any other directory
  the suite answers `ALL 195 checks passed ✅` and every one of those harnesses
  calls it a pass, several against a pinned `199`. `qa/phase81` and `qa/phase83`
  both said exactly that when Phase 92 ran them from their own folders rather than
  from the port root, which is how the bug was found at all: a harness that is
  always run from the right directory never shows it. Those launches now
  `cd "$PORT"` and export a matching `PWD`, the shape `qa/phase73`, `qa/phase91`
  and `qa/phase92` already used, and `qa/phase92`'s own step is covered by the same
  rule. A total that depends on which directory a person stood in is not a total,
  and `ALL … passed ✅` over four silently skipped checks is this phase's own
  finding one level down: a number about the harness, reported as a number about
  the port.

## The steps

* `console` — boots each bundle twice, directly and under a debugger, and
  classifies every console line into a family: the port's own, AppIntents,
  Xcode's injection, evidenced system lines, and **unexplained**. `unexplained`
  is pinned at 0 on all four launches, which is the row that makes this a
  measurement rather than a description: a line nobody can name fails the step.
  It also pins `console-unprefixed-*` at 0, so a line whose prefix the pattern
  does not match cannot hide between the rows.
* `reason` — re-reads the explanation from the machine in the same run: the
  bundle's `TeamIdentifier`, linkd's own refusal in the unified log, the frames
  that created the connection, and the LaunchServices gate's live addresses
  against its consultation count.
* `suite` — 199 / 159 / 3460 pinned. Phase 92 changes one build setting and no
  code, so the totals must not move; the `195` this step reported once was the
  harness running from the wrong directory, which is what the cwd contract above
  is for.

Run `./run.sh` from anywhere after `xcodebuild` for both configurations. It
takes about 4 minutes, and it is the only harness here that launches under a
debugger — which is the difference between reading the console and reading
stderr.
