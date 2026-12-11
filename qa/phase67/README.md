# Phase 67 QA — the migrated Windows-style plugin, installed for real (`TestFixtures/plugins-winstyle/`)

`NPP_QA_PHASE67=<mode>` boots the port on its **real** user tree (no config
redirect: the package has to be found by the boot's own scan of
`<userPath>/plugins`, and the settings file has to land in the folder
`NPPM_GETPLUGINSCONFIGDIR` really answers), loads `NppWinStylePlugin.bundle` — a
plugin written in Windows idiom and migrated with only the edits
`docs/PLUGIN_MIGRATION.md` lists — runs the mode's command **by module name and
the plugin's own row number** (`NppPluginsManager::runPluginCommand(name, row)`,
the addressing `NPPM_MSGTOPLUGIN` and `<PluginCommands>` use), and logs what the
checks read (`p67-qa:` lines: the popup's rows with their ids and accelerators,
whether the other plugin package is present, the document text, the status-bar
part, the settings file's contents on disk). `menu` and `submenu` drive the popup
itself — the menu tracking loop blocks the main thread, so the runner SIGKILLs the
instance after the shot and the popup's own window rect comes from a
`p67-qa-window:` line logged from another thread.

The plugin has **no test-only exports and reads no test seam**: every line below
is the app reporting what the plugin did to it, which is what makes the same list
work when a person installs the package and drives it from the menu.

## Usage

    ./run.sh                    every mode, in the order below
    ./run.sh menu submenu       only these modes (the install/uninstall dance
                                still runs, so the tree ends up clean)
    KEEP=1 ./run.sh config      leave the plugin installed and the logs in /tmp/p67-qa

`run.sh` refuses to start while a port instance is running. What it does:

1. snapshot the user's plugin tree (`md5` of every file) and `session.xml`;
2. `cp -R` the built `NppWinStylePlugin.bundle` into `<userPath>/plugins` — the
   install the migration guide tells an author to do, not a staged throwaway root;
3. launch once per mode, screenshot what the mode leaves on screen, `kill -9`
   (no session save, no prompt);
4. check the migrated plugin's settings file round-trips **across** launches and
   names both folders the host answered, over the user's real paths;
5. remove the package and the settings file;
6. re-snapshot and refuse to call the run good unless both snapshots match.

The launches carry `NPP_QA_SKIP_SELFTEST=1` (the suite is opt-in since Phase 73 —
`NPP_QA_SELFTEST=1` asks for it — but this harness says so explicitly): the suite
exercises the exit path,
`NPPN_SHUTDOWN` sets the reference's one-way `_noMoreNotification` latch
(`PluginsManager.cpp:726-730`), and from that moment the process delivers nothing
to any plugin. The shots are meant to show a real session; the suite is verified
by the plain launches instead (199 / 159 / 3124). The hook also stops the periodic
snapshot backup timer: the shot documents are dirty, and the snapshot tick
(`Notepad_plus.cpp:8985-9005`) would otherwise write them into the user's `backup/`
and `session.xml` — the exact accident an early Phase-66 run had.

## The modes and the shots

| Mode | Shot | What it pins |
|---|---|---|
| `menu` | `port-plugins-menu.png` | the Plugins popup with a **migrated** package in it: `NppWinStyle Migrated ▸` (the `getName()` title, `&` consumed), separator, `Plugins Admin...`, `Open Plugins Folder...` — the reference's order, unchanged by where the package came from |
| `submenu` | `port-submenu.png` | the fixture's own popup: `Migrated Hello`, separator, `Ping Peer ⌥⇧⌘K`, `Write Config File ⌥⇧⌘Q` — the `TEXT()` captions, the `NULL`-`_pFunc` separator row, and Windows `Ctrl+Alt+Shift` rendered ⌘⌥⇧ (§9 of the guide). The ids in the log are `22000`/`22001`/`22002`: `ID_PLUGINS_CMD`-based, and the separator costs no id |
| `ready` | `port-ready.png` | the plugin's `NPPN_READY` reaction, delivered through the host's broadcast: `NppWinStylePlugin 2.0.0 is ready` — `%ls` in a wide format string (§8), written to `STATUSBAR_DOC_TYPE` |
| `hello` | `port-hello.png` | the template's demo command in Windows idiom: `NPPM_MENUCOMMAND IDM_FILE_NEW`, then `SCI_SETTEXT` **from a UTF-8 buffer** on the view `NPPM_GETCURRENTSCINTILLA` names (§5.7), then the same sentence into the document-type part — clipped at the part's divider, which is `DrawText`'s behaviour and this phase's fix (§11) |
| `ping` | `port-ping.png` | `NPPM_MSGTOPLUGIN` to **itself**: `delivered=1 answer=2.0.0` — the host matched the module name and did not skip the sender, and the `CommunicationInfo::info` `void*` came back filled (§6) |
| `config` | `port-config.png` | the settings command: the two-call `NPPM_GETPLUGINSCONFIGDIR` answered with the real folder, named in the status line — `wrote NppWinStylePlugin.ini (run 1) to …/plugins/Config` |
| `config2` | `port-config2.png` | the same command in a **new process**: `(run 2)`, because the bundle's constructor + `setInfo` read the file the previous run wrote — the `DllMain` pair's twin (§5.1) |

## The row dump every mode logs

    p67-qa: mode=submenu plugins=1 sample=0 winstyle=1 items=5 rows=
      NppWinStyle Migrated[0] / Migrated Hello[22000] / | /
      Ping Peer[22001]⌥⇧⌘K / Write Config File[22002]⌥⇧⌘Q |
      Plugins Admin...[48015] | Open Plugins Folder...[48014]

`sample=0` is the Phase-66 package: the harness runs with only the fixture
installed, so the status-bar reads above have exactly one writer. Install both
packages and the same line reads `sample=1 winstyle=1`, with both submenus in the
popup in load order — the fixture is an ordinary citizen of the same host, which is
the point of the migration.

## The settings file

Written by Windows-idiom code — the two-call `NPPM_GETPLUGINSCONFIGDIR`, a
`wchar_t` → UTF-8 conversion, `/` separators, `fopen` (§5.3) — into the user's real
plugin Config dir, and checked by `run.sh` for both host paths and the counter.
This is the file after `./run.sh ready hello ping config` (with `KEEP=1`):

    # NppWinStylePlugin - the migrated Windows-style fixture.
    # config dir : /Users/bwandrych/Library/Application Support/Notepad++/plugins/Config
    # plugin home: /Users/bwandrych/Library/Application Support/Notepad++/plugins
    runs=1
    ready=1
    activated=4
    msgtoplugin=0
    relay=0
    wmcommand=0

`ready` / `activated` / `msgtoplugin` / `relay` / `wmcommand` are the fixture's
notification and `messageProc` counters, and the file is the only channel they have
to the runner — the app never links the plugin, so it cannot read the globals. Read
it with two facts in mind, both of which are the plugin's normal life rather than a
harness artefact:

* **the counters are per-process, and only the write command writes the file.** Each
  mode is its own launch, so a mode's counter reaches disk only if that same process
  also ran `Write Config File` — which is why `msgtoplugin` reads `0` even though the
  `ping` mode's status line proved delivery (`delivered=1 answer=2.0.0`). The suite's
  `p67:` block, which drives all three `messageProc` sources **and** the write command
  in one process, is what pins those counters (`relay=1`, `wmcommand=1`,
  `msgtoplugin=2`).
* **`ready=1` and `activated=4` are the host, not the harness.** The boot broadcasts
  `NPPN_READY` once and `NPPN_BUFFERACTIVATED` for every restored document — the
  same stream a plugin sees on Windows, and the reason the suite asserts the *delta*
  two explicit broadcasts add rather than an absolute count.

## What the run must not touch

Both snapshots at the end are compared with the ones taken before the install:

* the plugin tree, `md5` per file — the run ends with only
  `plugins/config/nppPluginList.json` in it, as it started;
* `session.xml` — `9ddb06b81f20904cfaf38951420fadd9` on this machine, and any
  change means a snapshot tick wrote a shot's document into the user's session.

Nothing here prints: no mode reaches `IDM_FILE_PRINTNOW`, and the Brother printer
stays untouched.
