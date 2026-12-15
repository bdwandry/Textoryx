# Phase 65 QA — Plugins Admin (`WinControls/PluginsAdmin/`, the index, the gate, the importer)

`NPP_QA_PHASE65=<mode>` boots the port on its **real** user tree (no config
redirect — the Available tab has to show the real index and the Installed tab the
real plugin root), opens `IDM_SETTING_PLUGINADM`, switches to the mode's tab and
logs what the checks read (`p65-qa:` lines: the rows, the list version, the
repository link, every button's visible/enabled pair, the description panel, the
window frame). `menu` opens the Plugins popup instead (the tracking loop, so the
runner SIGKILLs the instance after the shot).

## Usage

    for m in menu available updates installed installed:tick incompatible disabled disabled:tick search; do
      NPP_QA_PHASE65=$m …/Notepad++ &  sleep 16
      screencapture -x -o -R489,177,750,430 qa/phase65/port-${m/:/-}.png
      pkill -9 -f "^[^ ]*/Contents/MacOS/Textoryx"
    done

The window sits at `489,177 750x430` — `IDD_PLUGINSADMIN_DLG`'s 500x265 dialog
units × the port's one 1.5 factor, plus the title bar (`pluginsAdmin.rc:22`).

## The shots

| Shot | What it pins |
|---|---|
| `port-plugins-menu.png` | the Plugins popup's reference order: `Test Plugin ▸`, separator, **`Plugins Admin...`**, separator, `Open Plugins Folder...` (`PluginsManager.cpp:596-601`'s `NULL _pFunc` separator + `NppCommands.cpp`'s two Settings items) |
| `port-available.png` | 183 rows from the 186-record index — the three records whose `npp-compatible-versions` exclude 8.991 (`Npp Highlighter` `[,8.5]`, `Save as admin` `[,8.6.4]`, `TagLEET` `[,8.2.1]`) stay out, an independent recomputation of `isCompatibleTo`'s open-low case that lands on the same 183, ordinal-alphabetical (`Alpha` before `beta`), the version column through `NppVersion::toString()` (`AutoSave` shows **`2`**, not `2.0`), row 2 selected → the `describe()` panel with description + `Author:` + `Homepage:` (`:1296-1299`), **Install** visible-but-disabled, **Next** enabled, `Plugin list version: 1.9.8`, the repository link |
| `port-search.png` | `Search: Compare` + **Next** → `searchInPlugins`' names-then-descriptions walk with the two-character floor and the `+1`/wrap rule (`:102-145`, `:1237-1280`) lands on the Compare row |
| `port-updates.png` | the empty Updates tab: nothing installed is older than the index. **Update** visible-disabled, its tab's other buttons hidden (`switchDialog`'s matrix, `:1376-1409`) |
| `port-installed.png` | the loaded `NppTestPlugin.bundle`: the file name as the display name (the `(path, name)` ctor, `:772-785`) and the version `toString()` gives (`1` for a stamped `1.0`); **Deactivate** + **Remove** visible-disabled, **Install/Update** hidden |
| `port-installed-tick.png` | the same row ticked → `LVN_ITEMCHANGED`'s enable pass (`:1624-1646`) enables **exactly the two buttons the Installed tab names** — Deactivate + Remove — while **Activate** stays hidden *and* disabled |
| `port-incompatible.png` | the empty Incompatible tab: every fixture on this machine passes the gate. **Remove** visible-disabled (the tab's single button, `:1614-1617`) |
| `port-disabled.png` | `disabled/ZetaTool.bundle` → the Deactivated tab, with the reference's fallback description for a plugin the index does not know (`:1004`, doubled period included) — the panel is empty here because nothing is **selected**, which is what the reference shows too (`:1341-1344` needs `getSelectedIndex() != -1`) |
| `port-disabled-tick.png` | ticked → **Activate** + **Remove** enabled, **Deactivate** hidden — the tab's own left/right pair (`:1605-1609`) |

## Parity basis

The reference instance's window was closed during this QA run, so the layout
authority is `pluginsAdmin.rc` + `pluginsAdmin.cpp`, and the port's control rects
are the `.rc`'s dialog units through the single 1.5 factor — every one of them,
`RTEXT "&Search:"` at `16,20,50,8` through `PUSHBUTTON "Close"` at
`220,245,60,14` (`NppPluginsAdminDialog.mm:264-332`). The tab titles are the
five literals of `:159-168` (`Available`, `Updates`, `Installed`, `Incompatible`,
`Deactivated`), the buttons' visible/enabled pairs are `switchDialog`'s matrix,
and the data (descriptions, the two incompatibility warnings, the
`NeedToRestartToLoadPlugins` text) keeps the reference's bytes; the dialog
converts `\r\n` → `\n` only when displaying.

## Fixtures

Two QA-only packages were staged for the Installed/Deactivated shots (the tabs
show what is really installed and really parked in `disabled/`, so the shots have
to be taken **while they are staged**) and **removed afterwards** — `plugins/NppTestPlugin.bundle` (stamped
`CFBundleShortVersionString 1.0`) and `plugins/disabled/ZetaTool.bundle`
(`0.4`). The plugin tree was verified identical to its pre-QA listing
(`/tmp/p65-plugins-before.txt`), and the only file the phase leaves in the user's
tree is the boot's index copy `plugins/Config/nppPluginList.json`
(md5 `bcedd8514db0893d9cf0cbc4db82628d`).
