# Phase 66 QA — the example plugin, installed the way an author installs it (`SamplePlugin/`)

`NPP_QA_PHASE66=<mode>` boots the port on its **real** user tree (no config
redirect: the plugin has to be found by the boot's own scan of
`<userPath>/plugins` and its `.ini` has to land in the folder
`NPPM_GETPLUGINSCONFIGDIR` really answers), loads `NppSamplePlugin.bundle`, runs
the mode's command through the same id the menu item carries, and logs what the
checks read (`p66-qa:` lines: the popup's rows with their ids, accelerators and
ticks; the document text; the status-bar parts; the marker and the margin mask;
the plugin's own settings file). `menu`, `submenu`, `watchcheck` and `restored`
drive the popup itself — the menu tracking loop blocks the main thread, so the
runner SIGKILLs the instance after the shot and the popup's own window rect comes
from a `p66-qa-window:` line logged from another thread.

## Usage

    ./run.sh                    every mode, in the order below
    ./run.sh menu submenu       only these modes (the install/uninstall dance
                                still runs, so the tree ends up clean)
    KEEP=1 ./run.sh watch       leave the plugin installed and the logs in /tmp/p66-qa

`run.sh` refuses to start while a port instance is running. What it does:

1. snapshot the user's plugin tree (`md5` of every file) and `session.xml`;
2. `cp -R` the built `NppSamplePlugin.bundle` into `<userPath>/plugins` — the
   install an author does, not a test-staged throwaway root;
3. launch once per mode, screenshot what the mode leaves on screen, `kill -9`
   (no session save, no prompt);
4. check the plugin's own settings file round-trips **across** launches;
5. remove the package and the settings file;
6. re-snapshot and refuse to call the run good unless both snapshots match.

The launches carry `NPP_QA_SKIP_SELFTEST=1` (the suite is opt-in since Phase 73 —
`NPP_QA_SELFTEST=1` asks for it — but this harness says so explicitly, because it
also wants the plugin host left alone). The suite exercises the exit path,
`NPPN_SHUTDOWN` sets the reference's one-way `_noMoreNotification` latch
(`PluginsManager.cpp:726-730`), and from that moment the process delivers nothing
to any plugin — including the `SCN_UPDATEUI` the caret watcher is built on. A
real user's session has no such history, and the shots are meant to show a real
session; the suite is verified by the plain launches instead (199 / 159 / 3089).
The QA hook also stops the periodic snapshot backup timer: the shot documents are
dirty, and the ~7 s snapshot tick (`Notepad_plus.cpp:8985-9005`) would otherwise
write them into the user's `backup/` and `session.xml`.

## The modes and the shots

| Mode | Shot | What it pins |
|---|---|---|
| `menu` | `port-plugins-menu.png` | the Plugins popup's reference order with a real plugin in it: **`Notepad++ Sample Plugin ▸`**, separator, `Plugins Admin...`, separator, `Open Plugins Folder...` (`PluginsManager.cpp:596-601` + the two Settings items) |
| `submenu` | `port-submenu.png` | the five rows in table order, the separator after the template's two demo commands, and **⌥⇧⌘D / ⌥⇧⌘C / ⌥⇧⌘W** as native key equivalents — the accelerators only appear because the shortcuts chapter's re-run seam no longer drops `_pluginCommands` (`Parameters.cpp:1675-1729`, `PluginsManager.cpp:596-600`) |
| `hello` | `port-hello.png` | the template's `hello()`: a new document, `Hello, Notepad++!` through `SCI_SETTEXT` on the view `NPPM_GETCURRENTSCINTILLA` names, and the host's own caret part still in place (the plugin did not touch the bar) |
| `docinfo` | `port-docinfo.png` | `&Document Info`'s summary in `STATUSBAR_DOC_TYPE`: `NppSamplePlugin - C++, 24 lines, 127 chars, Notepad++ 8.991` — the language name, `SCI_GETLINECOUNT`, the byte count and `NPPM_GETNPPVERSION` |
| `watch` | `port-watch.png` | `&Caret Watcher` on: the `SCI_MARKERDEFINE`/`SCI_SETMARGINMASKN` pair (`marginMask=1835010`, marker 2 shown) and the `SCN_UPDATEUI` readout `NppSamplePlugin - Ln 1, Col 1` in the caret part — **on top of** the host's `Ln: 1 Col: 1 Pos: 1`, which is the reference's `WM_NOTIFY` tail order (`NppBigSwitch.cpp:2468-2481`, `NppNotification.cpp:499-502`) |
| `watchcheck` | `port-watchcheck.png` | the same submenu with the tick drawn by `NPPM_SETMENUITEMCHECK` (`Caret Watcher[22003][x]`) |
| `dialog` | `port-dialog.png` | `Hello (with dialog)` — the one platform call, `MessageBox(NULL, text, caption, MB_OK)` → `NSAlert`: the app icon, the caption as the bold line (`Notepad++ Sample Plugin`), the text as the body (`Hello, Notepad++!`) and `MB_OK` as the single **OK**. `runModal` blocks the hook, so the shot is taken over the live box and the runner ends the instance with `kill -9` — the same way the popup modes end theirs |
| `config` | `port-config.png` | `&Write Config File` with the watcher off: the two-call `NPPM_GETPLUGINSCONFIGDIR` answered with the real folder, and the status line naming it — `wrote NppSamplePlugin.ini (run 1) to …/plugins/Config` |
| `watchconfig` | `port-watchconfig.png` | the same command with the watcher on — `runs` incremented to 2 and `watcher=1`, i.e. both keys written from a state the plugin did not create |
| `restored` | `port-restored-check.png` | a **fresh launch** with nothing but the `.ini` on disk: the `Caret Watcher` row comes back ticked, because `setInfo` → `loadSettings()` → `_init2Check` is the reference's restore path |

## The row dump every mode logs

    p66-qa: mode=submenu plugins=1 items=5 rows= Notepad++ Sample Plugin[0] /
      Hello Notepad++[22000] / Hello (with dialog)[22001] / | /
      Document Info[22002]⌥⇧⌘D / Caret Watcher[22003][x]⌥⇧⌘C /
      Write Config File[22004]⌥⇧⌘W | Plugins Admin...[48015] |
      Open Plugins Folder...[48014]

`plugins=1`, `items=5` (`commandCount()`, separator excluded) out of `nbFunc = 6`,
the ids `ID_PLUGINS_CMD+0..4` = 22000…22004, and the separator at index 2 — the
table `SamplePlugin/PluginDefinition.h` STEP 2 declares, as the host renders it.
`[x]` is the check store, which only exists while the plugin that asked for it is
loaded: `-setPluginsManager:` and `-runPluginsMenuModelPass` empty it, because on
Windows the tick is a bit in the plugin's own submenu and the submenu dies with
the plugin (`NppBigSwitch.cpp:3301-3306`).

## The settings file the two `config` modes prove

`<userPath>/plugins/Config/NppSamplePlugin.ini`, written by the plugin, never by
the host:

    # NppSamplePlugin — the Notepad++ macOS port's example plugin.
    # Written by the plugin into the folder NPPM_GETPLUGINSCONFIGDIR names.
    # config dir : /Users/<user>/Library/Application Support/Notepad++/plugins/Config
    # plugin home: /Users/<user>/Library/Application Support/Notepad++/plugins
    runs=2
    watcher=1

The harness asserts `runs=1, watcher=0` after `config`, `runs=2, watcher=1` after
`watchconfig`, and the restored tick on the next launch. The plugin writes the
file from the command, from `NPPN_SHUTDOWN` and from the bundle's destructor, in
that order-independent trio: the host's shutdown notification and its unload path
have no guaranteed order.

## Parity basis

**No reference install is possible.** The reference's plugins are `.dll`s; the
Windows instance under CrossOver cannot load a Mach-O bundle, and installing
anything into it would break the rule that the reference's documents and data stay
untouched. So the reference shots for this phase are the two the popup allows —
its order and its row set, taken live from the Windows instance — and everything
else is proved against the reference's **source**: `PluginsManager.cpp` for the
table → menu path and the two config-dir messages, `NppBigSwitch.cpp` for
`NPPM_SETMENUITEMCHECK`, `NPPM_SETSTATUSBAR`, `NPPM_GETCURRENTSCINTILLA` and the
`WM_NOTIFY` tail, `Parameters.cpp` for the shortcut chapters, and
`github.com/npp-plugins/plugintemplate` for what the four steps and the two demo
commands are supposed to do. Nothing here prints, and no mode can reach
`IDM_FILE_PRINTNOW`.
