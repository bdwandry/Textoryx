# Phase 78 — the full-feature checklist, item by item, against the Windows version

Phases 0–77 each asked "does this feature work the way the Windows version does", and each
one answered it for its own feature. Phase 78 asks the question nobody has been able to
answer by construction: **is everything the Windows version offers either offered here, or
written down as a decision?**

That question cannot be answered by a checklist a person writes, because a checklist a person
writes is a checklist of the things that person remembered. So the checklist here is
**generated** from the thing the Windows application itself loads:

```
qa/phase78/
  run.sh            the harness: 12 steps, sandboxed, witnessed (~30 s)
  checklist.py      the whole tool — 9 modes, one implementation per fact
  golden/
    decisions.tsv   4 rows the port answers differently, each with the reference's reason
    checklist.tsv   716 rows, derived: every resource row with its verdict
```

and the document it produces is generated too: [`docs/FEATURE_CHECKLIST.md`](../../docs/FEATURE_CHECKLIST.md)
is regenerated on every run and the harness fails if the committed copy differs from what the
data says.

## The spine is the resource, not a list of features

`IDR_M30_MENU` in `PowerEditor/src/Notepad_plus.rc` (lines 443–1372) is the menu the
application loads — `Notepad_plus_Window.cpp:77` — and a menu resource *is* the feature
surface as Notepad++ ships it:

| | |
|---|---|
| rows below the menu bar | **699** (90 `POPUP`, 581 `MENUITEM`, 45 `SEPARATOR`) |
| of them distinct command ids | **481** (100 ids appear twice — the reference reuses `IDM_FILE_CLOSE`, `IDM_LANG_ADA` and friends in two menus) |
| top-level rows | 17 — 15 popups (the 14 named ones, both `&Language` popups among them, plus `▼`) and the `＋` / `✕` |
| the tray popup | `IDR_SYSTRAYPOPUP_MENU` (:1374), 8 rows, compared as its own spine |
| the default keys | `winKeyDefs` 369 rows + `scintKeyDefs` 100 rows (`Parameters.cpp:103`, `:535`) |

`ref` parses it and **pins those counts**, so when Notepad++ upstream changes the surface this
phase notices instead of quietly redrawing a smaller checklist.

## The join is on the command *number*

The port builds several menus by arithmetic — `IDM_LANG + i`, `IDM_VIEW_FOLD_1 + i`, the tab
colour swatches — so comparing the two products by macro *name* reported 149 gaps that do not
exist (`IDM_LANG_ADA` is `IDM_LANG + 42`, and a name diff cannot see that). The join is
therefore on the number, and `idmap` is what licenses it: **531 `IDM_*` names carry identical
numbers** in both trees, the `IDCMD` block the reference keeps in `resource.h:491-506` agrees
7/7 with the port's copy in `menuCmdID.h`, digest `9a9134e65de05361…`, range 22..50011. Those
numbers are the contract, not a convenience: `shortcuts.xml`, `contextMenu.xml`, the toolbar
and the plugin API all carry them.

## The port's side is a dump, not a grep

`NPP_QA_P78_MENU_DUMP` asks the running application to write its own menu tree. It walks
`nppMainMenuTree()` through `NppMenuNode` — the four positional questions
(`GetMenuItemCount`, `GetMenuString`, `GetSubMenu`, `GetMenuItemID`) that
`NppParameters::getCmdIdFromMenuEntryItemName` asks a menu when it resolves `contextMenu.xml`
— plus a fifth question this phase added, `itemMnemonic(pos)`.

That fifth question is documented as **not a Win32 question**, and it exists for one reason:
Windows keeps the access key inside the label (`GetMenuString` returns `"Cu&t"`, which is why
the reference needs `purgeMenuItemString`), while the port displays the label the way Windows
*displays* it and carries the underline position out-of-band in `NppMenuMnemonics.h`. Without
the position, the join could compare `Cut` against `Cut` and never notice a wrong mnemonic.
With it, the access key becomes part of what `parity` means: the **568 rows that reached parity
each matched its underlined letter** — 480 items and 88 popups, the 13 live menu-bar titles and
the `＋`/`✕` among them — which validates `NppMenuMnemonics.h` against the resource by a second,
independent implementation.

A fresh sandbox launch reports **624 rows** (487 items, 88 popups, 46 separators, 3 menu-bar
glyphs), and the arithmetic closes exactly:

```
716 resource rows − 101 (the &Language popup the boot removes) − 1 (the ▼ placeholder child)
                  − 2 (the updater rows Notepad_plus.cpp:572-581 deletes) + 1 (Plugins Admin)
                  + 8 (the tray popup) = 621
```

That 621 is the pin of 2026-12-15, when no helper shipped and _buildHelpMenu deleted the
updater's rows. Phase 103 ships the helper, so the trio comes back live — the two rows
(Update Textoryx, Set Updater Proxy...) and the separator they leave behind, the same
three p71's menu9=9 / menu12=12 counts — and the pin moves by exactly that three to 624.

`run.sh dump` pins that number, so the surface changing shape is said out loud before the
join tries to explain it.

## The verdicts, and the gate

`join` gives every resource row one of five verdicts, and **a `gap` fails the run**:

| verdict | rows | meaning |
|---|---|---|
| `parity` | **568** | same command, same place, same label, same access key |
| `delta` | **4** | answered differently, with a decision on record |
| `refused` | 0 | not offered, with a decision on record |
| **`gap`** | **0** | nobody decided — **this is the failure the phase exists to catch** |
| `variant-inactive` | 101 | the other `&Language` popup, derived not typed (below) |
| `structural` | 43 | separators, compared as shape per menu |

Only a non-parity row needs a human entry, and `golden/decisions.tsv` has four. `stale` is the
other half of an honest decisions table: an entry whose difference has *gone* is a lie by
omission, so `stale` fails too — which is what will tell whoever ships an updater that two of
these four rows are parity now.

## `shape` is the strongest check here

The resource's row sequence and the port's are walked together and must match element for
element — kind, label, command, access key — for all 17 top-level menus. Only two kinds of row
may appear on one side alone:

* a **port** row belonging to a **named runtime region** the reference itself fills — Plugins
  Admin (`PluginsManager.cpp:626-632`), a submenu per plugin (`:579-610`), the recent-files
  list (`lastRecentFileList.cpp:87-135`), the window list and ▼ drop list (`menuCmdID.h:657-664`),
  saved macros and user commands (`Notepad_plus.cpp:557`, `:568`, `:5973` — inserted with
  `static_cast<UINT_PTR>(-1)`, because they are dispatched by *position*), the external-lexer
  and user-defined languages (`:633`, `:674`);
* a **resource** row that a decision accounts for — plus a separator it took with it, because
  that is exactly what the reference's own `DeleteMenu` calls do.

Two rules keep this from becoming a rubber stamp. A row is only excused as *runtime* when the
resource does not list that command in that menu at all — otherwise `IDM_WINDOW_MRU_FIRST`,
which is both the resource's GRAYED placeholder and the runtime list's first id, would excuse
a misplaced static row. And a separator may only be skipped immediately after a runtime or
decided row, and only where the other side has no separator of its own — otherwise a *missing*
separator would be waved through.

The dump's own rows that belong to no resource row are attributed too: **7, all in 2 regions**
(Plugins Admin, the tray popup). An unattributed one fails: it would mean the port shows
something no part of the reference adds.

## The 101 `variant-inactive` rows are the reference's own duplicate

The resource carries **two** `&Language` popups — position 5 is the flat list (98 items),
position 6 the A–Z compact one (20 submenus) — and `Notepad_plus.cpp:280-287` deletes one at
boot. The port builds only the live one. So 101 rows are not gaps and not deltas: they are the
popup neither product shows. Which one is live is *derived* from the dump's own header
(`# langMenuCompact yes`), which is the reference's default (`Parameters.h:812`
`_isLangMenuCompact = true`), and `run.sh dump` pins it.

## The keyboard half

`keys` compares the two hard-coded default tables in `Parameters.cpp` against the port's
copies, row for row: same key, same command, same Ctrl/Alt/Shift triple, same display name,
same order. **369 + 100 rows, all agreeing.** That matters more than a menu label does:
`shortcuts.xml` stores only the rows the user changed, so the shipped defaults are part of the
file format, and the Shortcut Editor's grid displays the tables' own row order.

* **470 distinct command ids** in the two tables resolve to the same number in both products —
  including the three `IDC_*` ones (`IDC_PREV_DOC`, `IDC_NEXT_DOC`, `IDC_EDIT_TOGGLEMACRORECORDING`)
  that the reference keeps in `resource.h`'s `IDCMD` block and the port moved into `menuCmdID.h`.
* **74 `VK_*` tokens**, and the port's `WindowsVKCodes.h` + `keys.h` give Microsoft's published
  `winuser.h` numbers for every one. The reference's side of this cannot be parsed — it takes
  those codes from the SDK, which is not in its tree — so the check is against the published
  values, and the tool says so.
* **10 rows** name a command the menu resource does not list, and all 10 carry the `specialName`
  the struct's own comment prescribes for exactly that case (`Parameters.cpp:93`): *Open
  containing folder in Explorer*, *Switch to previous document*, the three project-panel
  switches. `IDM_FILE_RESTORELASTCLOSEDFILE` is there because the reference `InsertMenu`s it at
  runtime (`lastRecentFileList.cpp:112`) — the two halves agree about a row neither resource has.
* **19 commented rows** (13 + 6) are disabled in both products and counted, so re-enabling one
  silently fails the harness. The 6 Scintilla ones are Ctrl+X / Ctrl+C / Ctrl+V and their Shift
  variants, which the reference leaves to the system rather than intercepting.

## What this phase found

One real defect, in the 581: `NppCommandDispatcher.mm` displayed

```
Select All In-betw&een {} [] or ()
```

the only label of 581 where the RC mnemonic marker had leaked into the *string* rather than
being lifted out of it — so the port drew an ampersand in the menu where Windows draws an
underline under `e`. Fixed to `Select All In-between {} [] or ()` with the underline at index
18, and the suite assertion at `AppDelegate.mm:4596`, which had been **pinning the defect**,
now pins the stripped label plus `NppMenuItemMnemonic(selBraces) == 18`.

That is the kind of thing this phase is for: it is invisible to any single-feature test,
because the feature works — the command runs, the label is right, only one character is wrong.

## What this phase does *not* prove

* **The runtime regions that were empty in the launch are not exercised.** A fresh sandbox has
  no saved macros, no user commands, no recent files, no external lexers, no UDL languages, one
  document (so no window list) and no plugins. `shape` prints exactly which regions were empty
  rather than reporting a green run that checked nothing. Those regions are pinned by the
  phases that ported them (39/40/45/46).
* **`parity` means the menu offers the same command in the same place with the same label and
  access key.** It does not re-prove the command works — Phases 22–73 do that, and the suite's
  **199 / 159 / 3559** is the regression proof that this phase's one label change broke nothing.
* **Wine is never measured.** The reference *source* is the 1:1 authority; a second
  `notepad++.exe` would steal focus and add windows, and its pixels are not the authority
  anyway. Both sides here are data the two applications write about themselves.
* **The 43 `structural` rows** (separators) are compared as shape per menu, not as commands:
  a separator has no command to join on. That is why `shape` exists — it is where a separator
  in the wrong place would fail.

## Re-deriving

```
./qa/phase78/run.sh                    # all 12 steps
./qa/phase78/run.sh --list             # the step names
./qa/phase78/run.sh keys shape         # only these
```

Every launch carries `NPP_QA_NO_DOCK=1` and its own `-settingsDir` and `NPP_QA_INSTANCE_DIR`,
the harness ends every instance it starts, and the user's settings tree, `session.xml` and
Dock are witnessed before and after: a run that moved any of them fails even if every check
above passed.
