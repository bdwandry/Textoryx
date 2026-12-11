# Phase 79 — Accessibility (VoiceOver) and keyboard navigation, measured from outside

Phases 0–78 proved what the port *draws* and what its commands *do*. Phase 79 asks the two
questions a sighted person with a mouse never notice: **can a screen reader read this, and can
a person who never touches the trackpad get anywhere?**

On Windows both answers arrive from the operating system. Notepad++ contains no accessibility
code at all — `grep` the reference tree for `IAccessible`, `IRawElementProviderSimple` or
`UiaRaiseAutomationEvent` and there is not one hit — because Win32 controls answer the MSAA
bridge on their own, and `IsDialogMessageW` (`Notepad_plus_Window.cpp:469`, run for every
modeless dialog) gives a dialog its Tab order from the `WS_TABSTOP` bits in its template. The
port draws its chrome and builds its dialogs the way AppKit lets it, so neither answer arrives
by itself: it has to be implemented, and then measured.

It is measured **from outside the process**. Reading back what the port's own code set is
self-confirming — the trap Phase 76 wrote down — so the two oracles here are things the port
does not control:

```
qa/phase79/
  run.sh            the harness: 8 steps, sandboxed, witnessed (~35 s)
  checklist.py      the whole tool — 7 modes, one implementation per fact
  rcstops.py        the reference's dialog templates, parsed for their tab stops
  mkexceptions.py   writes golden/exceptions.tsv from a measurement, never from memory
  golden/
    exceptions.tsv  62 rows: every difference between the two Tab orders, with its reason
    join.tsv        20 windows × the join's verdict counts, blessed
    tree.tsv        55 chrome items as an AX client reads them, blessed
tools/nppax         the oracle: an AXUIElement client that dumps any pid's tree as TSV
```

## The oracle is `tools/nppax`, not the source

`nppax <pid> [--depth N] [--actions] [--menubar] [--status]` asks the Accessibility API the same
questions VoiceOver asks — role, title, value, enabled, children, actions — and writes TSV. It
runs as a separate process against a running port, so what it prints is what a client gets, not
what a method returned. `chrome` compares that against the port's dump and `tree` compares it
against `golden/tree.tsv`: **55 items — 16 `AXMenuBarItem`, 32 `AXButton`, 1 `AXRadioButton`
for the tab bar, 6 `AXStaticText` — with 0 problems.**

The rule the phase established, and what the outside tree checks:

| surface | the string the view draws is vended as | measured |
|---|---|---|
| menu bar (`NppMenuBarView`) | `AXTitle` | 16 items |
| toolbar (`NppToolbarView`) | `AXTitle`, and the same text again as `AXHelp` | 32 buttons, each with `AXPress` |
| tab bar (`NppTabBarView`) | `AXTitle` per item of an `AXTabGroup` | 1 group |
| status bar (`NppStatusBarView`) | **`AXValue`** — static text is where AppKit puts the string | 6 parts |

`drawn vs vended: 0 row(s) differ` is the `dump` step's line: the port's dump carries both
columns for every item, so the promise "the accessible name is the string we draw" is checked
row by row rather than asserted.

## The Tab order is joined on the reference's dialog templates

`rcstops.py` parses the `.rc` files the way the Windows dialog manager reads them and **pins**
what it finds: **61 dialogs, 956 controls, 360 tab stops.** It has to implement Microsoft's
actual rules, not a plausible summary of them:

* `WS_TABSTOP` **and** `NOT WS_TABSTOP` are a tri-state, and a template that says neither is
  the third case (no `WS_TABSTOP` anywhere ⇒ every control is a stop);
* `NOT WS_VISIBLE` and `NOT WS_DISABLED` are read too, because the dialog manager asks
  *visible* and *enabled* before it asks *tabstop*;
* a `STATIC`/`LTEXT` carrying `WS_TABSTOP` is a stop (the Style Configurator's two links);
* a control line continues onto the next line after a trailing `,` **or** `|`, and
  `L"SysListView32"` is a control whose kind is a window class.

One launch of the port reports **20 dialogs, 496 controls, 165 Tab stops**; the join then walks
each window's reference template and each window's installed chain and prints one verdict per
reference stop:

```
stops=100 hidden=18 disabled=5 other-page=31 not-a-stop=0 not-installed=0 missing=0
reach=0 kind=2 extra=2 not-rc-stop=55 order=6 explained=65 gap=0
```

`reach=0` and `missing=0` are the two that matter: **there is no control the reference lets you
Tab to that the port cannot reach.** Everything else in that line is a difference with a row in
`golden/exceptions.tsv`, and `gap=0` means the two halves have no slack: `join` fails while any
difference has no row, and `stale` fails while any row describes a difference that no longer
exists. That pair is why the file cannot rot.

The 62 rows are `52 not-rc-stop`, `6 order`, `2 kind`, `2 extra` — and the big one is a delta in
how the two products were written, not a list of 52 bugs:

* **`not-rc-stop` (52).** Notepad++'s templates follow the Windows convention that a push button
  is not a tab stop — `PUSHBUTTON "OK",IDOK,…` carries no `WS_TABSTOP`, because Enter activates
  the default button. AppKit makes every enabled control a stop. So the port's Tab order is a
  **superset**: the reference's route is intact and Tab additionally reaches what Windows expects
  you to click. Every one of these rows is cited to the template line that keeps the control out
  (e.g. `PowerEditor/src/WinControls/shortcut/shortcut.rc:53`).
* **`order` (6).** Same control, met at a different point of the walk, because the port builds in
  the order the user reads the window and the reference's dialog manager walks the order the
  template declares — plus macOS putting the default button right of Cancel.
* **`kind`/`extra` (2+2).** The Style Configurator's two clickable labels are `LTEXT` in the
  template (`WordStyleDlg.rc:75-76`, with `WS_TABSTOP`) and borderless `NSButton`s here, because
  AppKit has no clickable static. Same label, same stop-ness, different role.

Where the reference builds a control in C++ instead of a template — its tab strips, the Plugins
Admin list, the Shortcut Mapper grid — `CODE_STOPS` in `checklist.py` records the created style
and the citation (`TabBar.cpp:66-67`, `ControlsTab.h:40/48`, `pluginsAdmin.h:113-116` →
`ListView.cpp:41-47`, `BabyGridWrapper.cpp:31-34`), because a `.rc` parser cannot see them and a
join that read only templates would call the port's control unexplained.

## The port's side: three rules and one loop

`Sources/App/NppChromeAccessibility.{h,mm}` implements the dialog manager's questions, and the
harness's two halves (the key loop and the dump's control walk) call **the same functions**, so
they cannot disagree with each other:

* **is it on the screen the window shows** — `NppViewIsOnScreen`: nothing hidden or transparent
  in the ancestor chain, and the view has a window. That second half is how a control on a tab
  page nobody selected is answered: an `NSTabView` keeps only the page it is showing, and
  `-selectTabViewItemAtIndex:` **detaches** the other one (`isHidden=NO`, `window=nil`,
  measured in `tabpage.mm`). Win32's dialog manager says the same thing about a property page
  that is not displayed.
* **is it a control at all** — `NppViewIsAppKitOwnView`: AppKit's shared field editor (a subview
  *of the field being edited*, `NSTextView.h:429`) and an `NSTabView`'s own strip and page holder
  are machinery, not controls. The reference has no line for either: an `EDITTEXT` edits itself,
  and its tab strip is one control and therefore one stop.
* **does it take focus** — `acceptsFirstResponder`, plus the two roles (`AXTable`, `AXOutline`)
  that take focus through a child. A control whose template line has no `WS_TABSTOP` but which
  is clickable — the UDL dialog's *User Defined Languages online help*, the Plugins Admin's repo
  link, both `URLCtrl`s that only add `SS_NOTIFY` (`URLCtrl.cpp:33`) — keeps the reference's
  non-stop-ness by `setRefusesFirstResponder:YES`, and the suite proves it still fires its action
  when clicked.
* **the loop** — `NppInstallDialogKeyLoop` strings the stops into a closed chain and
  `NppDialogKeyLoopIsClosed` walks it requiring the last link to arrive back at the first.
  Counting links was the first version's mistake: a chain that leaks out through an
  `NSTabView`'s internal view is the same length as a closed loop. The installer now also points
  the relay, because an `NSTabView` answers a `nextKeyView` of its own and ignores the one set on
  it, and the two dialogs with a tab view re-install on `didSelectTabViewItem:`.

**30 install sites in 19 dialog files**, and the dump reports `cycle` for all 20 windows, with
0 stops the chain cannot reach and 2 deliberate declines (the two links above).

## What this phase found

Five defects, all invisible to a feature test, because in every case the feature worked:

1. **Every drawn chrome item answered `AXEnabled=false`.** VoiceOver therefore refused to press
   the menu bar, the toolbar and the tab bar — 49 controls that work. The cause is a method name:
   AppKit asks `-isAccessibilityEnabled` (`NSAccessibilityProtocols.h:382`), and a custom
   `NSView`'s default is `NO`. Measured with `enabledprobe.m`: overriding `-isEnabled` alone
   answers nothing at all.
2. **No dialog had a Tab order.** AppKit's default chain visits everything, chrome included (the
   main window has 88 key-view edges), so Tab in a dialog walked out of it. The fix is the loop
   above, installed where each dialog is shown.
3. **The chain leaked through tab views.** Three controls on the UDL dialog's visible page had
   nothing pointing at them: the loop was the right length and was not the loop that had been
   installed. Hence the closure check and the relay fix.
4. **The loop walked controls on pages the user could not see** — the UDL's three keyword edits
   and their Styler buttons, which is how Tab could land twice on controls off-screen.
5. **The tab strip was two stops.** The `NSTabView` *and* the `NSTabViewSegmentedControl` inside
   it, so one Tab press visited the same strip twice and the harness reported a control the
   reference's templates have no line for.

## What this phase does *not* prove

* **It does not prove VoiceOver speaks well.** It proves what the API answers: role, name, value,
  enabled, actions, and the order Tab takes. How a given VoiceOver version phrases that is not the
  port's code.
* **Mnemonics are not ported** (the delta documented since Phase 72). The route to the menu bar is
  macOS's own — `Ctrl+F2` — then Windows' arrow/Return/Escape navigation, which works on the tree
  this phase exposes.
* **`reach=0` is measured on what a fresh launch can build.** The 20 windows are the ones the
  application can construct without a plugin, a second document or a saved macro; `dump` prints
  the totals so a window that failed to build is visible, and the phases that ported those
  dialogs pin their behaviour.
* **`kind` parity is per-role, not per-implementation.** `AXButton` for a clickable `LTEXT` is a
  documented delta, not a match; the join says so in the exceptions table rather than accepting
  it silently.
* **The suite is the other half.** 31 assertions live in `_runPhase79SelfTests` (`AppDelegate.mm`)
  for what an outside client cannot construct: a scratch window with a hidden ancestor, a detached
  tab page, a field editor mid-edit, a link that refuses focus and must still fire, and the fact
  that the main window has **no** loop installed — Win32's main window has no dialog manager, so
  Tab in the editor types a tab. The totals moved from **199 / 159 / 3426** to
  **199 / 159 / 3457** (**3556** with the Phase 76/77 corpora), and `qa/phase78`…`qa/phase73`
  still pass.

## Re-deriving

```
./qa/phase79/run.sh                    # all 8 steps
./qa/phase79/run.sh --list             # the step names
./qa/phase79/run.sh rc dump chrome     # only these
```

`rc` needs no launch (it reads the reference's templates). `dump`, `chrome`, `join`, `stale` and
`golden` need one: the harness launches the port with `NPP_QA_NO_DOCK=1`, its own
`-settingsDir` and `NPP_QA_INSTANCE_DIR`, and `NPP_QA_P79_AX_DUMP` pointing at a scratch file,
reads the tree with `tools/nppax` while it is up, and ends the instance it started. It refuses to
start when a port instance is already running, because the dump and the AX read must describe the
same launch. The user's settings tree, `session.xml` and Dock are witnessed before and after: a
run that moved any of them fails even if every check above passed.

To bless a deliberate change: `NPP_QA_P79_BLESS=1 python3 qa/phase79/checklist.py join`, then
`python3 qa/phase79/mkexceptions.py > qa/phase79/golden/exceptions.tsv`, then **read the file** —
the script takes each citation from the template line it parsed, but the reasons are prose, and
prose that stopped being true is exactly what `stale` is for.
