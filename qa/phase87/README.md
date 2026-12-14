# Phase 87 — `NPPM_GETMENUHANDLE` answers the menu (`qa/phase87`)

One message. `NppBigSwitch.cpp:1899-1907` answers it three ways: `NPPMAINMENU` gets
`_mainMenuHandle` (`::GetMenu(hwnd)`, taken at `Notepad_plus.cpp:278`),
`NPPPLUGINMENU` gets `_pluginsManager.getMenuHandle()`, which *is*
`GetSubMenu(hMenu, MENUINDEX_PLUGINS)` (`PluginsManager.cpp:617-640`), and anything
else gets `NULL`. The port answered `0` for all three, which is the reference's answer
for a `menuChoice` it does not recognise — so for twenty-two phases this host told
every plugin that it had no Plugins menu and no menu bar.

It answers the menus now: the live Plugins `NSMenu` for `NPPPLUGINMENU`, one durable
`NSMenu` whose thirteen items carry the thirteen live popups for `NPPMAINMENU`, and the
reference's `NULL` otherwise. `-tag` on a row is the `IDM_`/`ID_PLUGINS_CMD` command id
`GetMenuItemID` answers on Windows, because this platform ships no Win32 menu function
for a plugin to call on a handle.

## Why a plugin has to be the one that asks

"Answers non-zero" is not the claim. A fresh `NSMenu` with nothing in it, a copy made on
the spot, and a bar wired to a popup the user no longer sees all answer non-zero, and a
host logging its own switch cannot tell those four apart. So the harness is a plugin:
the real loader finds it, the real `dlopen` maps it, `setInfo` hands it the real
`NppData`, and `NPPN_READY` tells it to read the host's menu **through the value the
message handed back**. `expected.txt` is the reading of the reference that every row is
compared against.

## The probe

`probe/NppMenuProbePlugin.mm` is built by `run.sh` with `xcrun clang++` into
`NppMenuProbePlugin.bundle/Contents/MacOS/NppMenuProbePlugin` and installed into the
sandbox's plugin root. It is ordinary plugin source — the six exports inside
`extern "C"`, `NppData` kept from `setInfo`, every question through
`NppData::_sendMessage` — except that it is Objective-C++ and links AppKit, which is
the point rather than an inconvenience: the value this message answers *is* an `NSMenu`,
and reading it is messaging it. It writes `KEY VALUE` lines to the file
`NPP_QA_PHASE87_REPORT` names and prints one log line when it is done, which is what the
harness waits for.

The 30 rows come in four groups, and each group is a different kind of promise:

| rows | what they hold |
|---|---|
| liveness (6) | both answers are non-zero, both are the **same object** on a second call (a plugin caches this value the way it caches an `HMENU`), and the bar's eleventh submenu **is** the `NPPPLUGINMENU` answer — the reference's own invariant, because `initMenu` takes `_hPluginsMenu` out of the bar with `GetSubMenu` |
| content (14) | the Plugins popup carries what `PluginsManager.cpp:620-645` builds — five rows with one plugin and the admin index loaded, `Open Plugins Folder...` last with `IDM_SETTING_OPENPLUGINSDIR`, the probe's own row found by the command id the host assigned it, its `⌥⇧⌘K` chord, and the `_pFunc == NULL` row seen as a separator rather than as a command with an empty name |
| structure (8) | thirteen top-level titles in `MENUINDEX_*` order, every submenu a real menu with rows, `File ▸ New` reachable with `IDM_FILE_NEW`, the last one titled `?` |
| the failure branch (2) | a `menuChoice` that is neither constant answers `NULL`. Two rows, because the port's old behaviour was indistinguishable from this branch for the two real choices too |

## What the probe found, before it passed

**An `NSMenu` call that raises instead of answering `nil`.** The first version of the
bar asked `[bar itemAtIndex:i]` on a bar it had not filled yet. `-[NSMenu itemAtIndex:]`
does not return `nil` past the end — it raises
`NSInternalInconsistencyException ("index < [_itemArray count]")`. The suite died with
that exception and the probe's report came back **empty**, because the throw unwound out
of the plugin's `beNotified` into the host's `catch (...)` guard around it
(`NppPluginsManager.cpp:636-657`, the reference's own guard), so the walk stopped mid
sentence and the host carried on as if nothing had happened. That is the shape of a
plugin bug in this host: silent. Both the bar and the probe now ask the count first.

**A plugin's own `ShortcutKey` never reached its row.** The probe's row came back with
no key equivalent at all, while Windows draws `Ctrl+Alt+Shift+K` into that row's text
(`PluginsManager.cpp:600-601`). `rebuildAccelTable` puts the plugin block into the
accelerator table but had left it out of `shortcutRowCmds()`, the set that says which
commands *have* a shortcut row — so `refreshMenuAcceleratorsIn` never asked about the
plugin rows and they kept the empty key `insertRow` gave them while the table was still
the one the boot had built. `updateShortcuts` (`shortcut.cpp:709-838`) fills the array
from all four lists and `updateFullMenu` (`:840-868`) writes the chord of every entry in
it, plugin rows included, so the set now covers the plugin block too. The row answers
`k` with `⌘⌥⇧` since — the port's documented mapping of a Windows `Ctrl` chord onto `⌘`.

## The steps

| step | what it does |
|---|---|
| `probe` | builds the plugin — **and checks its exports first**, because the loader looks them up with `dlsym` and a missing one is refused through the reference's modal alert, which stops the boot waiting for a click no harness will give — installs it, launches, compares all 30 rows, and confirms the bundle did not appear in the user's plugin root |
| `suite` | the three suites, totals pinned at **199 / 159 / 3460**. Phase 87 replaces one `p64` check that had been asserting the old `0` answer with one compound check asserting the served answer, so the count is deliberately unchanged: a total that moved would mean the phase grew the suite while it was at it |

## Usage

```sh
./run.sh            # both steps, ~1 min
./run.sh probe      # the plugin only
./run.sh suite      # the three suites only
./run.sh --list     # the step names
KEEP=1 ./run.sh     # leave /tmp/p87-qa (sandbox, report, logs) in place
```

The app bundle is not built by this harness: it uses
`build/Products/Debug/Notepad++.app`, so run `xcodebuild` first. Run it from the port
root — `run.sh` cds there itself, and the reason is the suite: `NppSelfTest.cpp` opens
`Resources/localization/english.xml` through a path relative to the cwd and skips its four
english.xml checks when that open fails, so a suite launched from anywhere else reports
195 rather than 199. That is a wrong cwd, not a smaller suite, and it is the difference
this harness's first runs could not explain.

## What it does not check

* **What the user sees when the menu opens.** The probe reads the menu objects; it never
  opens them. Opening a menu is modal (`qa/phase86` proved that with `sample` inside
  `-[NppMenuPopupController _runLoop]`), and a harness that opens a menu cannot be
  trusted to finish. `qa/phase11`/`phase12`/`phase13` and `qa/phase78`/`phase79` cover
  the bar as drawn.
* **Rows a plugin inserts.** They are deliberately *not* promised to survive: the port
  rebuilds the popup from the model before every open (`-rebuildPluginsMenuRegion:`),
  where the reference builds its plugin rows once per process. The difference is
  documented in `docs/PLUGIN_API.md` §7.5 rather than tested, because the honest test
  would be of AppKit.
* **The bar as `NSApp.mainMenu`.** It is not: the system menu bar is the minimal
  `_installMinimalSystemMenuBar` (`AppDelegate.mm:20101-20130`), and the port's real
  bar is the in-window `NppMenuBarView`. The bar object this message answers exists to
  be walked, and its submenus are the same `NSMenu` objects that bar tracks.
* **`NPPM_SETMENUITEMCHECK` through the walked row.** Ticking a row is the check store's
  job (`_pluginMenuChecks`, drawn by `validateMenuItem:`), and `qa/phase86` plus the
  `p64`/`p65` checks cover it there.

## Hygiene

Every launch is a sandbox: its own `-settingsDir` (which is also the plugin root the
bundle is installed into), its own `NPP_QA_INSTANCE_DIR`, `NPP_QA_NO_DOCK=1` and
`NPP_QA_SKIP_SELFTEST=1`. The user's settings tree, `session.xml` and Dock are witnessed
before and after, and a run that moves any of them is a failing run even if every row
compared. Nothing here reaches the network, and nothing here touches the CrossOver
reference: the only pattern any step kills by is
`^[^ ]*/Contents/MacOS/Notepad`, an instance's own executable path.
