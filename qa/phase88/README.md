# Phase 88 — a plugin docks a panel (`qa/phase88`)

Six messages, one seam. `NppBigSwitch.cpp:3221-3282` answers `NPPM_DMMSHOW`,
`NPPM_DMMHIDE`, `NPPM_DMMUPDATEDISPINFO`, `NPPM_DMMREGASDCKDLG`,
`NPPM_DMMVIEWOTHERTAB` and `NPPM_DMMGETPLUGINHWNDBYNAME`, and every one of them names
the panel either by a handle the *plugin* created or by its name. That handle was the
reason the port had served none of them since Phase 64 wired the router up: on Windows
it is the `HWND` of a window the plugin made and the container re-parents
(`DockingCont.cpp:126-136`), and this port had nothing a plugin could hold on to.

It has one now. The plugin's side is an `NSView *` it created, handed over as
`DockedWidgetData.hClient`, and the container adopts it the way the reference
re-parents the window (`docs/PLATFORM_MAPPING.md` row 33 records that choice, and the
host-owned-bitmap alternative it was made over). `hIconTab` is an `NSImage *`. The
`DMN_*` notifications the reference `SendNotify`s at the plugin's window
(`DockingManager.cpp:741-749`) go to the object that *is* the window here: the plugin's
view, answering the optional `NppPluginDockNotifications` methods.

## Why a plugin has to be the one that asks

"The case returned TRUE" is not the claim. Nothing was docked, the view was adopted but
never laid out, the caption still shows the text the plugin replaced, and a float moved
the container's records and left the plugin's pixels behind — all of those return TRUE,
and a host logging its own switch cannot tell them apart. So the harness is a plugin:
the real loader finds it, the real `dlopen` maps it, `setInfo` hands it the real
`NppData`, and `NPPN_READY` tells it to dock two panels and read them back through every
one of the six messages.

The other half of the table is the host's, because a plugin cannot see its own caption
or its own tab. `NPP_QA_PHASE88=drive` (the `PluginPanelQA` category at the end of
`NppDockingManager.mm`) reports what the container sees, then double-clicks the caption
to float the container, double-clicks the float to dock it, and presses the close button
twice — once on the panel that allows the close, once on the one that vetoes
`DMN_CLOSE`. Both writers append one row at a time to the same file, so the report reads
as the drive's timeline: the plugin's notification rows land *between* the host's
before-and-after measurements, which is the point of asking the plugin to receive them.

## The probe

`probe/NppDockProbePlugin.mm` is built by `run.sh` with `xcrun clang++ -fobjc-arc` into
`NppDockProbePlugin.bundle` in the sandbox's plugin root. It is ordinary plugin source —
the six exports inside `extern "C"`, `NppData` kept from `setInfo`, every question
through `NppData::_sendMessage` — and it includes nothing but the published headers:
`NppPluginDocking.h` is the whole of the host interface it uses, and it reaches into
`Sources/App` for nothing. It is Objective-C++ with AppKit because the seam *is* an
`NSView`: a plugin that docks a panel here writes its view for the same reason it links
AppKit.

Two panels, both from `pszModuleName = L"NppDockProbePlugin.bundle"`. **A** is
`"Phase 88 Probe"` (`dlgID` 48001, `DWS_ICONTAB | DWS_ADDINFO`, `pszAddInfo` pointing at
a buffer the plugin edits mid-run). **B** is `"Phase 88 Probe B"` (48002, empty
addInfo, and it vetoes `DMN_CLOSE`).

| rows | what they hold |
|---|---|
| registration (17) | the record the plugin filled in is the record the host docks: the message's answer, then the state of the plugin's own view — adopted into the container, in a window, sized by the layout, visible or not, and told about it through `DMN_DOCK` with the container index in `HIWORD` |
| the handle (7) | `NPPM_DMMGETPLUGINHWNDBYNAME` answers the pointer the plugin handed over, for a named panel, for a module alone (the reference's `NULL windowName`), case-insensitively (both of its compares are `_wcsicmp`), and `NULL` for a name, a module, or a missing module name |
| show, hide, update (10) | `NPPM_DMMHIDE`/`NPPM_DMMSHOW` move the view the handle names and switch the other tab in behind it; a handle nothing registered is answered and changes nothing; `NPPM_DMMUPDATEDISPINFO` after editing `pszAddInfo` repaints from the plugin's live text |
| the other tab (4) | `NPPM_DMMVIEWOTHERTAB` raises a panel by name, and a name nobody registered raises nothing |
| the host's `at-*` (16) | container index, tab count, tab visibility, the caption the container composes (`Phase_88_Probe_-_second` — the edited `pszAddInfo`, and no ` - ` at all for B, because `DockingCont.cpp:1686` appends the suffix only when the string is non-empty), the tab icon, and where the plugin's view is and how big it is |
| float and re-dock (36) | the caption's double-click floats the whole container (`DMM_FLOATALL`), the same click docks it back (`DMM_DOCKALL`), and the plugin's view is in the float window and then back in the main one, sized both times, without the plugin being asked to do anything |
| `DMN_CLOSE` (10) | both branches: the panel that allows the close loses its tab and goes hidden while its **record stays** in the container (doClose only hides; the plugin destroys its own window), and the one that vetoes keeps everything |
| the second launch (54) | `expected-restore.txt`: the same sandbox, the plugin asking for a **different** default container, and both panels coming back where the `<PluginDlg>` chapter said they were |

## What the probe found, before it passed

**A float threw the plugin's pixels away — and every other panel's too.** The first run
reported `float-a-view-window none` and `redock-a-view-window none`: after one float or
dock, the panel's view had no window at all. `-removeDockedWidget:` was calling
`removeFromSuperview` on the content view. That is wrong for the same reason the
reference's `removeDockedWidget` (`DockingCont.cpp:148-165`) is not: it deletes the
*record*, and the client window was already re-parented into the target container by the
target's `createDockedWidget` (`:136`), because `toggleVisWidget` adds to the target
**before** it removes from the source (`DockingManager.cpp:836-853`). Detaching there
pulled the view out of the container it had just arrived in. It now detaches only while
this container still holds the view — the close, where the panel is going away rather
than moving. Nothing in the tree could have caught this: Phase 84's interact step drives
the same float and asserts the tab counts and the floating flag, and a panel whose view
was silently un-parented keeps both.

**The caption was being written into the panel's name.** `-updateCaption` kept the
record by storing the *composed* caption into `_data.name`. The reference's
`updateCaption` derives `"name - addInfo"` from `dwData->pszName` and never writes it
back (`DockingCont.cpp:1681-1688`). Two things read `pszName` legitimately —
`findDockedWidgetByName` (`:178`), which is `NPPM_DMMVIEWOTHERTAB`'s lookup, and the
name check the `<PluginDlg>` collector makes — so any panel with `DWS_ADDINFO` could not be raised by
name after a caption pass, and got its caption persisted as its name.

**One suite check had to move, because it was pinned to the un-answered.** The Phase-67
check that proves the broadcast tail relays an un-answered `NPPM_*` to every plugin's
`messageProc` was firing `NPPM_DMMREGASDCKDLG` as its un-answered message. Phase 88
answers it. It fires `NPPM_GETWINDOWSVERSION` now, which is one of the 14 messages the
audit keeps in its named buckets; the check and the total are unchanged.

**`DMN_FLOATDROPPED` is not about floats.** The first probe streamed every
notification and produced 153 rows, 30-odd of them `floatdropped`. `DockingCont.cpp:
1346-1366` sends it to every tab's client window from inside `onSize`, docked or not, so
the count is however many times the shell happened to resize. The view counts those three
kinds now and the plugin asks the counters around the actions it takes itself, where the
answer is a fact about the message rather than about the window; the streamed rows are
left for the notifications that mean something (`DOCK`, `FLOAT`, `CLOSE`).

## The steps

| step | what it runs |
|---|---|
| `panel` | build the plugin, launch with `NPP_QA_PHASE88=drive` and `NPP_QA_PHASE88_DOCK=left`, compare 101 rows against `expected.txt`, read the two `<PluginDlg>` rows `config.xml` was left with, then launch the same settings dir again with `=restore` and `DOCK=right` and compare 54 rows against `expected-restore.txt` |
| `suite` | the three suites, totals pinned at 199 / 159 / 3460 |

The second launch is the round trip. The chapter the first launch leaves behind is

```xml
<PluginDlg pluginName="NppDockProbePlugin.bundle" id="48002" curr="0" prev="4" isVisible="yes" />
<PluginDlg pluginName="NppDockProbePlugin.bundle" id="48001" curr="0" prev="4" isVisible="no" />
```

B visible in `CONT_LEFT`, A in `CONT_LEFT` and hidden because the close took its tab
away — and `prev="4"` because the float container is what they were last in. The second
launch asks for `CONT_RIGHT` and gets container 0 anyway: `getIntegralDockingData`
(`Notepad_plus.cpp:6562-6587`) consults the chapter first and the `DWS_DF_*` bits only
when it has nothing to say. A is restored hidden and the boot's own `<activeTabs>`
restore then makes B the visible one, which is the last piece of the layout applied and
the reason the restore table reads the opposite way round from the drive table.

## Hygiene

Every launch is a sandbox: its own `-settingsDir` (also the plugin root the bundle is
installed into), its own `NPP_QA_INSTANCE_DIR`, `NPP_QA_NO_DOCK=1`,
`NPP_QA_SKIP_SELFTEST=1`, and the suite step `cd`s to the port root first. The user's
settings tree, `session.xml` and Dock are witnessed before and after and a run that
moves any of them fails even if every row compared. Nothing here sends anything to the
network. The only processes any step kills are ones whose executable path is this build
tree's own (`^[^ ]*/Contents/MacOS/Textoryx`), so the CrossOver reference is out of
reach. `KEEP=1` leaves `/tmp/p88-qa` behind.

`run.sh` asks the loader's questions *before* launching: `nm -gU` for the six exports,
because a plugin missing one is refused with a modal alert that stops the boot, and a
harness has no click for a modal.

```
./run.sh            panel + suite
./run.sh panel      the plugin and the drive
./run.sh suite      the three suites
```
