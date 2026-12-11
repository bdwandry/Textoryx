# Phase 72 — context-menu customization (`contextMenu.xml` + `tabContextMenu.xml`)

The port's counterparts of `PowerEditor/src/WinControls/ContextMenu/ContextMenu.cpp`
and of the two XML chapters around it. The algorithms stay where the reference keeps
them — `NppCore/src/Parameters.cpp` (`loadContextMenuXmls`, the two resolvers,
`getContextMenuFromXmlTree`) over the four positional menu questions of
`NppCore/include/NppMenuTree.h` — and only the drawing is native:
`Sources/App/NppContextMenuBuilder.mm` runs `ContextMenu::create` over `NSMenu`, and
`NppCommandDispatcher.mm` carries the tab popup's create → `changeLangTabContextMenu`
→ colour-swatch → enable/check order and the `WM_CONTEXTMENU` road. The Tier map is
in the headers and in `docs/PLATFORM_MAPPING.md`.

## What the suite already proves (in-app, 52 checks)

The two walkers (main menu and Plugins menu) row for row including the `&` split,
the `id=`/`MenuEntryName`/`PluginEntryName` branches of the resolver, `TranslateID`
and `ItemNameAs`, the folder-head rule and the "separators inside a folder are always
inserted" rule, the `c - 1` copyLink rewrite (the running count, so the Copy row
itself — not the popup's last row), the leading/trailing/consecutive separator rules
written against the *array index*, the language gate on both sides of
`hasCustomTabContextMenu()`, the boot's `SC_POPUP_NEVER` on both views, the shipped
file resolved against the port's own menus (37 rows, plugin rows dropped), the
ambient `contextMenu.xml` of whatever machine this runs on, and Settings ▸ Editing
Popup ContextMenu… through the pack's `ContextMenuXmlEditWarning` text.

## What this harness adds (between processes)

Every launch gets its own `-settingsDir` and `NPP_QA_INSTANCE_DIR`, so an instance
can neither hand a file to the user's running instance nor take the lock the user's
instance holds. Nothing here prints, and nothing here touches the network.

| mode | road | evidence |
|---|---|---|
| `selftest` | the suite | the `ALL … checks passed` lines, zero `FAIL: p72:` |
| `generate` | a fresh settings dir | the generated `contextMenu.xml` is **byte-identical** to `CONTEXTMENU_XML_CONTENT`, taken from the reference's `NppConstants.h` at run time (4688 bytes, CRLF), CRLF included; `state custom=1 tabcustom=0 items=37 tabitems=0`; no `tabContextMenu.xml` — it is optional and the reference generates nothing |
| `useredit` | a file the user wrote | 4 rows read as `Undo#42003;Redo#42004;-;Cut#42001`, and the file's bytes are untouched afterwards |
| `broken` | an unparseable file | `custom=0` with no crash and no box, and the file left alone |
| `dump` | the shipped file, drawn | the 23-row edit popup with the 5/5/6 style folders and the `Copy link#42082` rewrite, and the 17-row tab popup with its 5/6/3/7/6 folders |
| `tabctx` | the optional file | the user's `tabContextMenu.xml` drives the tab popup at boot *and* through the in-process resolve seam (`Close#41003;-;My Close[3];Save#41006`) |
| `editxml` | Settings ▸ Editing Popup ContextMenu… | the pack's box title and message, and the file opened in a new tab |

`./run.sh` runs all of them; `./run.sh dump tabctx` runs two. `KEEP=1` leaves
`/tmp/p72-qa` (logs and config trees) in place.

## Notes

- **`selftest` is sandboxed, since Phase 73.** It used to launch bare, with no
  `-settingsDir`, because `NppParameters::load()` re-applies the command-line settings
  dir to `_userPath` (`Parameters.cpp:347-362`) while the config-chapter tests redirect
  `_userPath` themselves: with a harness tree in the way, one of Phase 25's tests read
  back a file it had not written and threw an uncaught `std::out_of_range`. That was a
  limitation of running the suite against a redirected dir, not a Phase-72 result, and
  Phase 73 fixed it at the source — the suite saves the command-line dir, clears it for
  its own duration and restores it with the other pinned state
  (`-[AppDelegate _runEditorSelfTests]`), wraps the live phase blocks in one `try` so a
  throw is a failure rather than a stopped launch, and guards the two p25 blocks that
  fed an unchecked `find()` into `substr()`. `selftest` now runs against
  `/tmp/p72-qa/cfg/selftest` and is ended with SIGTERM, like every other mode here.
- **The file-shape checks run against redirected trees** (`npp-p72-suite`,
  `npp-p72-suite-shipped`) for the same reason, and a separate check covers the
  ambient file, which on this machine is a hand-written 9-row `contextMenu.xml`.
- **No run of this harness touches the user's `config.xml` any more — and that is a
  checked claim, not a hope.** The bare `selftest` launch used to write the user's tree,
  and the Phase-21 `<History>` tests leave the in-memory user document with a rebuilt
  empty node, so the exit save persisted `<History />` and the user's
  `nbMaxFile`/`inSubMenu`/`customLength` attributes disappeared; they had to be restored
  after every run (on this machine: `nbMaxFile="30" inSubMenu="no" customLength="-1"`).
  A suite side effect, not a production one — `writeHistory` is verbatim and never drops
  attributes — and it is gone with the sandbox. `qa/phase73/run.sh` witnesses the user's
  `config.xml` by md5 before and after every step precisely so this cannot come back
  unnoticed: it is what found that this file's `selftest` was the last bare launch left in
  the harness family.
- **No launch of this harness can put a tile in the user's Dock**, because every
  one of them carries `NPP_QA_NO_DOCK=1`: the instance runs as an accessory app,
  the one activation policy with no Dock tile (`main.mm`, AGENTS.md hard
  constraint 8). Both modes that need a popup still get one — the edit zone's
  through a real CGEvent right-click, and the tab's through a real right-click too
  (which is the more faithful road anyway: `NppTabBarView -rightMouseDown:` →
  `tabBar:wantContextMenuForTab:atScreenPoint:`). A popup the app tracks *itself*
  would not show, since an accessory app is not the active one.
  `kill_graceful` still prefers SIGTERM, but only for the state's sake, and only
  for a process whose own command line carries `-settingsDir`: a clean exit
  *without* it writes the user's `session.xml`. That was measured twice —
  `9ddb06b8… → 517ab4e1…` and `… → 34731010…`, both undone from the port's own
  `session.xml.inCaseOfCorruption.bak`, together with `<History nbMaxFile>` in
  `config.xml`, which a clean exit reset from the user's 30 to the built-in 10.
- The menu rows carry no icons on purpose: `ContextMenu::create`'s
  `GetMenuItemState`/`MIIM_CHECKMARKS` copy is a Tier-2 no-op here, because the
  port's single source of enablement and checking is `validateMenuItem:` at display
  time (see the header note in `NppContextMenuBuilder.mm`).

## The two port shots (`shots.sh`)

| file | what it shows |
|---|---|
| `port-edit-popup.png` | the edit zone's popup, put up by a **real right-click** (a posted CGEvent, nothing inside the app asked to cooperate): `SCI_USEPOPUP` has been `SC_POPUP_NEVER` since the boot seam, so the view's `rightMouseDown:` posts the notification and the `WM_CONTEXTMENU` port answers with the shipped file's 23 rows. The caret sits on a URL with nothing selected, so the second row reads **Copy link** — the `SetMenuItemInfo(_hMenu, c - 1, TRUE)` rewrite, in a picture. |
| `port-tab-popup.png` | the tab popup, also put up by a **real right-click on the tab**: `WM_RBUTTONDOWN` (TabBar.cpp:1230-1240, select the tab under the cursor) + `NM_RCLICK` (NppNotification.cpp:1037, the menu at the cursor) → `NppTabBarView -rightMouseDown:` → `tabBar:wantContextMenuForTab:atScreenPoint:`. The 17 rows, the five folders, the `Ctrl+W`/`Ctrl+S`/`Ctrl+Alt+S` labels, and the disabled rows of a document that has no file. The `tabpopup` mode only prints the tab's offset now; the harness posts the click. |

The window is parked at the screen's **right** edge and the crop is the popup's own
rectangle: the user works on this machine, and a centred window means the shot crops
whatever happens to be centred. Every process is addressed by its unix id — the
user's own Windows Notepad++ runs here under CrossOver and is *also* named
"Notepad++" to the accessibility API.

No reference shots were taken for this phase: the popup *chrome* is Phase 18's
(`NppMenuPopupController`, compared against the reference then), and what changed
here is the popup's *content*, which the `dump` mode and the suite settle row by
row. The user was working at the machine, so their running Notepad++ was not
clicked into.

## Known gaps found here

- **`-hitTest:` in `NppEditorView.mm`.** The frontend sizes the editor's content
  view to the document's own extent (`ScintillaCocoa.mm:2033`), so for a document
  whose lines are shorter than the view the area to the right belonged to the
  `NSClipView` behind it and swallowed clicks — a left click there moved nothing and
  a right click produced no popup at all, while the reference shows its popup
  anywhere in the Scintilla window. Measured with a document whose only line is
  `hello`, fixed by handing the clip view's own hits to the content view, and pinned
  by two suite checks (the fixture's shape, and the hit test itself).
