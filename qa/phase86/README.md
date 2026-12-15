# Phase 86 — the plugin messages nobody answered (`qa/phase86`)

48 `NPPM_*` messages the reference answers and this port relayed, served in
`-[NppCommandDispatcher pluginMessage:handle:wParam:lParam:]`
(`Sources/App/NppCommandDispatcher.mm`), each with the body its `case` in
`Notepad_plus::process` (`PowerEditor/src/NppBigSwitch.cpp`) has. The surface goes
from 49 served messages to 97 of the reference's 118.

The claim being held is not "a number came back". It is *what the reference's body
does* — which value, in which units, with which sign, written to which buffer, and
whether the message is relayed to the other plugins on the way out. No log the host
writes about itself can show that, because "answered the reference's failure value
for the wrong reason" and "answered it correctly" are the same line in such a log.
So this harness does not read the host's log. It loads a **real plugin bundle**
through the real loader (`NppPluginsManager`'s scan of the sandbox's `plugins/`) and
has that plugin ask every message of a real host, from inside `setInfo` and
`beNotified`, the way an author's code would.

## The probe

`probe/NppProbePlugin.cpp` is built by `run.sh` with `xcrun clang++` into
`NppProbePlugin.bundle/Contents/MacOS/NppProbePlugin` and installed into the
sandbox's plugin root. It is ordinary plugin source: the six exports, `NppData` kept
from `setInfo`, everything through `NppData::_sendMessage`. It writes
`KEY VALUE` lines to the file `NPP_QA_PHASE86_REPORT` names and prints one log line
when it is done, which is what the harness waits for.

Driving it from `setInfo` alone would have measured a host with no documents, so the
probe runs from `NPPN_READY` — and that is where the phase's first real finding came
from. **The port fired `NPPN_READY` before the command-line files were opened**
(`AppDelegate.mm:2112`), so a plugin that obeyed the documented "you may now query
the host" gate saw the session's tabs but not the files the user had just named on
the command line. The reference's `READY` goes out after them. The notification
moved down the boot to match, and the `suite` step below is what says nothing else
in the boot moved with it.

The rows come in groups, and each group is a different kind of promise:

| rows | what they hold |
|---|---|
| `STATE_*` | not a message at all: tab counts, the active view and the current path, snapshotted before and after every group below. A probe that changed the host's state would be measuring something else by the time it asked the next question, and every later row would be reading a different host |
| `CHROME_*`, `TOOLBAR_ICONSET_*` | the four `HIDE*` toggles and the four `IS*HIDDEN` queries, in and out of each state and back again, plus the icon-set number a hidden toolbar still answers |
| `DOCLIST_*` | show, hide, and the two column toggles, with `ISDOCLISTSHOWN` asked between every step |
| `DARKMODE_*` | the size-as-ABI-version rule, all twelve fields written, and what a null struct answers |
| `LINENUM_*`, `SMOOTHFONT_*`, `BORDER_EDGE_*`, `TABCOLOR_*`, `ISAUTOINDENTON`, `EDITOR_DEFAULT_*` | the view-state writes, each read back through the `SCI_*` query a plugin would use to check it rather than through the port's own state |
| `MODMASK_*` | the one message that mutates both views from a parameter, proved by reading both views' masks afterwards |
| `ENCODE_*`, `DECODE_*` | the two encoders, including the number the detector answers for 7-bit text versus UTF-8-without-BOM |
| `POS_*` | the packed view-and-index answer, before and after really moving a document to the other view through the View menu's command |
| `SESSION_*` | save, save-as, the two session-file queries, load; each writes into the sandbox and the file is read back |
| `RELOAD_*`, `SAVEFILE_*`, `SAVECURRENTFILEAS_*` | the file operations, including the two relay rows |
| `SETUNTITLEDNAME_*`, `UNTITLED_*`, `NEW_TAB_*` | the four rejections in the reference's order, the rename, and the two notifications a plugin gets around it |
| the rest | the macro status, the command line, the native-language pair, the three paths, Find in Files, the filename at the cursor, and the current buffer id the `POS_*` group is asked about |

## The disagreements, and the two places the port was wrong

Some rows pin a disagreement the port keeps because the Windows program has it:

* **`NPPM_HIDETOOLBAR` and `NPPM_HIDESTATUSBAR` answer with the opposite sign to
  `NPPM_HIDEMENU` and `NPPM_HIDETABBAR`.** All four answer "the state as it was",
  but two of them measure visibility (`NppBigSwitch.cpp:3497-3504`,
  `:3533-3549`) and two measure hidden-ness (`:3473-3489`, `:3511-3527`). The rows
  walk all four into each state so the sign is visible, not asserted.
* **`NPPM_SETLINENUMBERWIDTHMODE` flips the line-number margin's width on every
  accepted call**, because the internal message it sends (`:3394`) has one handler
  and that handler *toggles* the margin (`:4174-4192`). A plugin sees the flip as
  the margin's width, which is what `SCI_GETMARGINWIDTHN` answers, not its type.
* **`NPPM_GETTABCOLORID` answers `-1` for a view index that is neither view**,
  because the reference's fallback is the active view (`:3433-3448`).
* **`NPPM_RELOADFILE` is the one published message the reference both answers and
  relays** — it sets `result` and `break`s (`:713-741`) rather than returning, so
  the call reaches every other plugin's `messageProc`. Only a plugin can see this.
  The probe counts its own hits (2, because it calls it twice inside the counted
  window) and counts **zero** for `NPPM_ISTABBARHIDDEN`, which the host answers and
  therefore never relays.

Two other rows pin the opposite: a place where the port's first draft read the
reference wrong, and the reference turned out to say *no*.

* **A null `NPPM_GETDARKMODECOLORS` struct answers `FALSE`.** The
  `if (currentColors != NULL)` has no `else`, and the two cases under it are the
  editor's default colour queries, so the fall-through reading is tempting — and the
  first draft of that case took it, answering the editor's background colour. The
  case ends in `return static_cast<LRESULT>(false);`, after the brace
  (`NppBigSwitch.cpp:3776-3801`).
* **A 7-bit ASCII file's buffer is not `uni7Bit`.** `Utf8_16_Read` detects 7-bit
  text as `uni7Bit`, and `FileManager::resolveLoadedEncoding`
  (`PowerEditor/src/ScintillaComponent/Buffer.cpp:1165-1174`) then turns that into
  `uniUTF8_NoBOM` because `_openAnsiAsUtf8` is true (`Parameters.h:500`). So
  `NPPM_DECODESCI` answers 4, not 5.

Both rows were first written by reading the port's own behaviour and comparing it
with itself. Both were wrong. That is the reason this harness exists: a row blessed
off the thing it is supposed to be testing proves nothing, and the only repair is to
read the reference for the value instead. `expected.txt` now says so on the rows
where the reading and the port disagreed.

The same correction went into two messages that were already served before this
phase: `NPPM_ENCODESCI` was answering the port's own encoding enum rather than the
reference's `Utf8_16_Read::getEncoding()` (`uni7Bit` is 5, `uniUTF8_NoBOM` 4,
`uni8Bit` 0 — `NppConstants.h:180-191`), and `NPPM_SAVECURRENTSESSION` was capturing
its document list with `includeUntitledDoc` true where the reference's
`fileSaveSession` uses the default argument and therefore drops every tab with no
file on disk (`NppIO.cpp:2921-2935`, `Notepad_plus.cpp:6616-6618`). The first is a
wrong number with no symptom; the second would have written a session file the
Windows program would not write.

## The steps

    probe   build the plugin, install it in the sandbox's plugin root, launch with
            two documents, let the plugin ask everything, compare all 199 rows
    menu    NPPM_TRIGGERTABBARCONTEXTMENU is modal on both programs. The proof is
            that the call never returns: the harness ends the process while the menu
            is up and fails if the plugin reports `TABMENU_RETURNED`. `sample` is
            run against the process to show the main thread inside
            `-[NppMenuPopupController _runLoop]`, so "it blocked" is measured rather
            than inferred from the absence of a line
    suite   the three suites, totals pinned at 199 / 159 / 3460 — this phase moved
            `NPPN_READY` in the boot, and the suite is what says nothing else moved

## Usage

    ./run.sh                  every step (~2 min)
    ./run.sh probe suite      only these
    ./run.sh --list
    KEEP=1 ./run.sh           leave /tmp/p86-qa (the sandbox, the report, the logs)

## What it does not check

* **the two messages this phase did not serve.** `NPPM_DMMREGASDCKDLG` and
  `NPPM_DMMVIEWOTHERTAB` are the gap, and they are the whole gap: a plugin cannot
  ask for a dockable panel here yet. `docs/PLATFORM_MAPPING.md`'s docking row
  carries the ⏳ and Phase 88 owns it.
* **the docked-panel appearance of a plugin's own window.** Five messages take an
  `HWND` the plugin created; there is no such window here, so there is nothing to
  pass in. `qa/phase83`'s audit lists them with the reference's own wording.
* **`NPPM_GETMENUHANDLE`.** It has a `case` and answers the reference's `-1`, which
  is why the audit counts it as recognised rather than served. Phase 87 owns it —
  and served it on 2026-12-12 with the `NSMenu` that *is* the menu, so the
  `recognised` bucket is empty now; see `qa/phase87/README.md`.
* **dark-mode colours as numbers.** `DARKMODE_COLORS_*` compares the twelve fields
  with each other and with the answer a null struct gets, so the rows hold in either
  appearance; the actual RGB values belong to the theme and are measured by
  `qa/phase82`.

## Hygiene

Every launch is a sandbox: its own `-settingsDir` (which doubles as the plugin root
the bundle is installed into), its own `NPP_QA_INSTANCE_DIR`, `NPP_QA_NO_DOCK=1`,
`NPP_QA_SKIP_SELFTEST=1` and `-nosession`. The user's settings tree, `session.xml`
and Dock are witnessed before and after, and a run that moves any of them is a
failing run even if every row compared. The `menu` step is the one thing here that
draws on the screen — the tab popup, at the pointer, for the two seconds the step
needs — and it never activates or raises anything. The only pattern anything kills
is `^[^ ]*/Contents/MacOS/Textoryx`, anchored at `argv[0]` so it cannot reach a
process that merely names the bundle, and it cannot reach the CrossOver reference.

One `NPPN_SHUTDOWN` latches the plugin host for the life of the process
(`PluginsManager.cpp:726-730`), after which no plugin receives anything; so the
`suite` step never runs in a launch that carried the probe.
