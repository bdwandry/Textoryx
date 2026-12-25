# Phase 71 — the auto-update mechanism + the crash-safe tail

The port's counterparts of `winmain.cpp`'s updater roads and exception tail.
The mechanism itself lives in `NppCore/src/NppUpdater.cpp` (paths, signature
gate, spawn, `buildGupParams`, the startup road (phase 103: every launch,
`forceCheck` — no longer date-gated), the exit road)
and `Sources/App/NppCrashRecovery.mm` (the two crash handlers, the reference's
five catch clauses, `emergency`/`dumpFiles`/`doException`). The Tier map —
what is 1:1, what is a native equivalent, what is dropped — is in the headers
and in `docs/PLATFORM_MAPPING.md`; the shipped default carries the helper since
Phase 103, so the Help menu is the twelve-row one (menu9 takes the helper out
again to prove the nine-row road), and `checkModule` only exists in Release
builds, exactly like the reference's `checkModule` in Debug ones.

## What the suite already proves (in-app)

Paths + existence, `buildGupParams` token for token, `needsElevation4Access`,
the recovery dump's names/contents/destructive rule/answer formula, the Help
menu's 12↔9 shapes and the deleted rows, the `disableNppAutoUpdate.xml`
marker through `load()`, the date gate's boundary and the interval's `abs`,
`NPPM_DISABLEAUTOUPDATE`, and the Debug-Info line's inputs.

## What this harness adds (between processes)

Every launch runs from a **copy** of the built bundle under `/tmp/p71-qa`
with its own `-settingsDir` and `NPP_QA_INSTANCE_DIR`; the helper is a stub
that records its argv — the real helper is a Windows binary (Tier-4), so
argv is the honest evidence. The signature gate is compiled out of the Debug
build, exactly as the reference compiles its own out of Debug.

| mode | road | evidence |
|---|---|---|
| `selftest` | the suite | the `ALL … checks passed` line, zero `FAIL: p71:` |
| `menu9` | no helper (taken out; the shipped default carries it) | `_doesExistUpdater=0`, Help menu 9 rows, no updater ids, `shouldDoUAC=1` (the reference's APPDATA branch), no spawn |
| `menu12` | helper present | `_doesExistUpdater=1`, Help menu 12 rows with `IDM_UPDATE_NPP`(47006) + `IDM_CONFUPDATERPROXY`(47009); phase 103: the road checks every launch, so the stub spawns despite the future date |
| `marker` | `disableNppAutoUpdate.xml` in the install dir | `autoUpdateDisabled=1` with the helper present, the startup road shut despite an old date, the Help menu deletes anyway |
| `state` | shipped default | the exact flags the Debug Info `WinGUp:` / `disableNppAutoUpdate.xml:` lines and the Preferences row read |
| `startup` | boot road (`winmain.cpp:988-994`) | stub argv = the 13 `buildGupParams` tokens in order (quotes per `parseCommandLine`), `nextUpdateDate` advanced to today+15 in config.xml |
| `gated` | `today < nextUpdateDate` — the reference's gate, replaced at phase 103 by forceCheck's every-launch road | the road wakes anyway: one spawn, the argv exact, the date advanced to today+15 |
| `exitlaunch` | exit road (`winmain.cpp:1061-1070`) | "on exit" mode: no boot spawn; the quit spawns once, argv exact, config.xml re-saved with the advanced date |
| `sigterm` | the WM_ENDSESSION counterpart | SIGTERM → silent quit: no prompt, the dirty file keeps its on-disk bytes, session.xml still written, updater suppressed by `isEndSessionCritical()`, date unmoved |
| `critical` | the critical gates | speaker box + `doSaveOrNot` both answer IDCANCEL(2) without showing anything |
| `crash` | uncaught ObjC exception | three real boxes (Unknown Exception → Recovery initiating → Recovery success) dismissed by real OK clicks; the dump in `<temp>/Notepad++ RECOV` holds the typed text |
| `cppthrow` | uncaught `std::runtime_error` | the same, through `std::terminate`'s Runtime Exception clause |

## Notes

- `dismiss.applescript` clicks the OK of any window that has one — the main
  window has none, so only the modal recovery boxes match.
- The crash modes add `.ips` crash reports under `~/Library/Logs/DiagnosticReports`
  — the OS's own report, MiniDumper's Tier-4 counterpart; the modes run
  exactly two deliberate crashes.
- The RECOV directory is shared with the user's own crashes: the modes record
  it first and delete only the dumps they created.
- The `-errLogPath` token is matched by shape — its folder is the port's
  Tier-2 counterpart of `%LOCALAPPDATA%\Notepad++` and belongs to the machine.
- The exit road runs at the end of `applicationWillTerminate:`, not after
  `[NSApp run]`: AppKit ends the process inside the `terminate:` reply (the
  `exitlaunch` mode measures exactly this), so the terminate tail is the
  reference's post-message-loop position.

## The three port shots (`shots.sh`)

`zsh qa/phase71/shots.sh` takes them: **`port-help-menu-9.png`** (no helper —
the shipped nine rows), **`port-help-menu-12.png`** (helper present — the
twelve Windows rows, `Update Notepad++` + `Set Updater Proxy...` between the
web rows and Debug Info) and **`port-recovery-box.png`** (a real crash's
`Unknown Exception` box, the reference's text verbatim).

The menu bar is the port's own in-window `NppMenuBarView`, so no accessibility
element names a title: the shot is taken the way a hand takes it — a real
`CGEventPost` click on the reference's `?` title at a measured offset from the
window's top-left corner, then the popup's **own** rectangle read back from the
window server. The shot is taken only once that window exists, so a wrong
offset fails the run instead of photographing nothing. Each shot's row count is
cross-checked against the app's own `help-menu count=` line in the same run.

Two rules this script learned the hard way:

- **every process is addressed by its unix id, never by name.** The user's own
  Windows Notepad++ runs here under CrossOver and is named `Notepad++` to the
  accessibility API. Until the Phase-97 rename the port answered to that same
  name, so `tell process "Notepad++"` could drive the user's app instead of the
  copy; since the rename it is a worse mistake rather than a subtler one, because
  the name now matches ONLY the user's app — the probe would drive their document
  and report success. Probes that must name the port name its bundle identifier
  (`org.textoryx.macos`), which is nothing else's identity.
- **the copy's window is parked at the right edge before a shot.** The user
  works on this machine, and a centred window means the crop captures whatever
  is centred: a system permission dialog belonging to the user's CrossOver
  `Textoryx.app` sat exactly where the port's centred modal box appears and
  covered it. The dialog is the user's to answer; the shots just stop standing
  in front of it.

## Usage

```
zsh qa/phase71/run.sh                 # all 12 modes (needs Accessibility for the crash modes)
zsh qa/phase71/run.sh startup crash   # only these
zsh qa/phase71/shots.sh               # the three port shots above
KEEP=1 zsh qa/phase71/run.sh          # leave /tmp/p71-qa and the RECOV dumps in place
```
