# Phase 64 QA — the plugin host (the Plugins menu with a plugin loaded)

`NPP_QA_PHASE64=<mode>` boots the port with the plugin host live, opens the
Plugins popup and logs its rows (`p64-qa:`: label, command id, check, native
accelerator). Both modes block in AppKit's menu-tracking loop, so the instance
is SIGKILLed after the shot.

Unlike the other screenshot hooks this one has **no temp-tree redirect**: the
shot has to show the plugin root the boot scan really reads
(`~/Library/Application Support/Notepad++/plugins`), so the fixture is staged
there for the run and removed afterwards. The suite never touches that root —
it stages its own copy under `$TMPDIR/npp-p64-host`.

## Usage

    # the fixture in the real plugin root, then the two shots
    cp -R build/DerivedData/Build/Products/Debug/NppTestPlugin.bundle \
          "$HOME/Library/Application Support/Notepad++/plugins/"
    NPP_QA_PHASE64=menu    .../Notepad++ &      # the whole popup
    NPP_QA_PHASE64=submenu .../Notepad++ &      # the plugin's own popup
    rm -rf "$HOME/Library/Application Support/Notepad++/plugins/NppTestPlugin.bundle"

`submenu` also logs the popup's own window frame (`p64-qa-window:`) from a
worker queue while the main thread is blocked in `popUpMenuPositioningItem:`,
so the crop is the menu's real bounds rather than a guess.

## The shots

| file | plugin root | what it shows |
| --- | --- | --- |
| `plugins-empty.png` | empty | `Open Plugins Folder...` alone — the state the Windows reference shows today (`Notepad_plus.rc:1325-1327`) |
| `plugins-loaded.png` | one plugin | `Test Plugin ▸`, the separator `initMenu` inserts, then `Open Plugins Folder...` — the reference's final order (`PluginsManager.cpp:614-641`) |
| `plugins-submenu.png` | one plugin | inside the popup: `✓ Test Command One   ⇧⌘J`, the separator (the `NULL` `_pFunc` row), `Test Command Two` |

The row dump the shots were taken with:

    p64-qa: mode=menu plugins=1 items=3 rows= Test Plugin[0] / Test Command
    One[22000][x]⇧⌘J / | / Test Command Two[22001] | Open Plugins
    Folder...[48014]

`Test Plugin` carries no id (a popup, not a command) and its rows carry
`ID_PLUGINS_CMD` + the index into the command list, 22000 and 22001. The
first row's check is the plugin's own `_init2Check`; the `⇧⌘J` is the
plugin's `Ctrl+Shift+J` `ShortcutKey` rendered as a native key equivalent —
the port drops the reference's `"\tCtrl+Shift+J"` suffix, because AppKit
draws that column itself (docs/PLATFORM_MAPPING.md).

## Installing a plugin in the *reference* is not allowed

The Windows baseline therefore has one row. The port's two-plugin-states are
proved by the suite (`-runPhase64SelfTests:`, 45 checks) against the same
fixture the loader suite uses; the shots above only show that the model
renders as the reference orders it.
