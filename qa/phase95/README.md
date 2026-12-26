# Phase 95 — a submenu you can hover is a submenu you can select

## The report

> "in the Language tab, I will hover over C language, and then select sub-menu
> language. It will pop-up normally when the mouse is stationary and hovering over
> the language text. but as soon as I move the mouse to select a sub language (you
> know the option with C, C#, ... CMAKE, etc). The window keeps disapeering and
> therefore I cannot select it."
> — owner report, 2026-12-14 10:12, with a screenshot of the Language menu open,
> the letter row **E** highlighted and its submenu (Erlang, ErrorList, Escape
> Sequence (ANSI), ESCRIPT) beside it.

## Both halves of that sentence were load-bearing

*"It will pop-up normally when the mouse is stationary"* and *"as soon as I move
the mouse"* are two different measurements, and the defect is the difference
between them. A harness that only asked "is the submenu up after the hover" would
have passed; a harness that only asked "is it up after the move" would have failed
without knowing why the first half worked. `road` measures both, in that order, on
the same popup.

The Language menu is the worst case in the app, and the owner had found it: it is
the only menu whose rows are mostly **submenus** — 27 rows, of which the letters
(A…T, V) are submenu parents and `KIXtart`, `XML` and `YAML` are the single
languages that stay flat.

## The mechanism

`-[NppMenuPopupController _hoverAt:]` walks the level stack deepest-first, looking
for the level whose **window** contains the pointer. Finding a shallower one than
the top used to mean "go back a level", so it trimmed:

```objc
if (i < (NSInteger)_levels.count - 1)
    [self _trimToLevel:i];          // ← the defect
```

So the pointer travelling from the row's text toward the submenu — every step of
that journey is still inside the parent's window — tore the child down on the
first step. And because the row under the pointer had not changed,
`-[NppMenuLevel …] _setHoverInLevel:at:` returned at its `idx == lvl.hover` guard
and never re-armed the open. The submenu could not come back by itself: the
pointer had to leave the row and return to it. Open on the hover, gone on the
move, open again, gone again — *"keeps disappearing"*.

Windows asks one question that the port was not asking: **which row is the pointer
on.** That rule already lived in `-setHoverInLevel:at:` (a different row with a
submenu switches the child immediately; a row without one closes it). The trim in
`-hoverAt:` was pre-empting it.

## The fix

One call site and one helper, in `Sources/App/NppMenuPopupController.mm`:

```objc
if (i < (NSInteger)_levels.count - 1)
    [self _trimToLevel:i keepingRowChild:YES];
```

`-trimToLevel:keepingRowChild:` drops every level deeper than `i` **except** the
child that belongs to the row `i` is hovering — the child is the one whose `menu`
is that row's `-submenu`, which is the identity `-openChildOfLevel:row:` stored, so
no new state is needed to know whose child it is.

The two callers that really are Windows' "go back one" actions keep the plain
`-trimToLevel:`: a **press** inside a shallower level (which then re-opens the
child of the row pressed, as before) and the **Left** key, which in Windows closes
the submenu you came from.

Two consequences, both Windows' own behaviour and both measured:

* the submenu survives the pointer's journey into it (`cross lost=0`);
* moving between two submenu rows now **switches** the child immediately instead
  of closing it and waiting out `kSubShowDelay` again — `hadChild` is now still
  true when `-setHoverInLevel:at:` sees the row change, which is the sibling-switch
  branch that was already written for it (`close`'s `child-changed=1`).

## The second report (2026-12-25): the popup leaves with the application

> "whenever I click on any item in the App bar … the app-bar drop-downs options
> are always in the front of everything … I clicked on the terminal … You see
> how the app-bar item stays open over terminal?"
> — owner report, 2026-12-25, with two screenshots: the Language dropdown
> floating over the CrossOver reference's window, and the Encoding dropdown
> floating over a terminal.

Same controller, different defect. The popup windows sit at layer 101 — above
every normal window of every application — and the tracking loop did carry a
deactivation check:

```objc
if (!NSApp.isActive)     // clicked another app — the menu goes away
    [self _closeAll];
```

It never fired. A temporary probe put in the loop (reverted before the commit)
measured three signals while the popup was open and Finder frontmost:

| signal | answer | why |
|---|---|---|
| `NSApp.isActive` | `1` | frozen — AppKit's activation bookkeeping is starved while the modal loop runs |
| `NSApplicationDidResignActiveNotification` | never posted | the same starvation |
| `NSWorkspace.frontmostApplication` | `com.apple.finder` | live — a cross-process read, unaffected by the loop |

So the check was dead code, and a layer-101 window belonged to no application
at all: it could sit over anyone's windows until something inside the port
happened to dismiss it. The fix asks the workspace instead (`-_frontmostIsUs`,
throttled to ~10 Hz because the loop spins ~60×): when another application
takes the front, `-closeAll` runs — the way Windows' track menu is cancelled by
the system when focus leaves it. A nil answer (no front application yet) is not
evidence against us, so a gap in the query cannot close an open menu.

`deact` is that claim, with its negative control: `reopen shown=1` proves the
menu still opens after the popup has left with the application — the fix closed
the popup, not the road.

## The harness

`./run.sh` runs all four steps; `./run.sh road` is the report in 30 s.

| step | what it walks |
|---|---|
| `road` | real click on the **Language** title → the pointer to the **C** row → the submenu opens → the pointer **rests** (`stationary shown=2 same-child=1`) → the pointer **moves right into it**, 8 px at a time (`cross shown=2 lost=0`) → a real click on **C** → `select language=c`. The last row is the point: the claim is the model's own active-buffer language, not a picture of a menu. |
| `close` | the negative half. To the row after `C`, which also has a submenu: the child **switches** (its window number changes). Then to `KIXtart`, which has none: the child **closes** (`shown=1`). A fix that only ever keeps submenus open has not reproduced Windows, it has broken the menu. |
| `deact` | the owner's 2026-12-25 report. The menu opens (`open shown=1`), **Finder is activated**, and the popup must leave with the application (`deact shown=0`); then the application comes back and the menu opens again (`reopen shown=1`), so the fix closed the popup, not the road. |
| `suite` | the three self-tests, totals pinned at 199 / 159 / 3460. |

Nothing about this road can be driven from inside the app: the popup's tracking
loop is modal and polls the hardware pointer, so a seam cannot also be the pointer.
The pointer events come from outside through the HID tap (`qa/phase54/wclick.py`),
which needs the shell to be trusted for Accessibility — without it the menu never
opens and the step says so rather than reporting a pass it did not reach.

Row geometry comes from the port (`-[NppMenuPopupController _qaDumpLevel:]`,
`NPP_QA_POPUP_DUMP=1`): the level's frame and every row's rect, in the coordinate
space a pointer is posted in. And `frame dumped-vs-server=1` pins the check — the
popup's own answer about its frame against the window server's, every run.

## Red first, then green

With the original one-line trim put back into the same build:

```
stationary: child=3722 on screen now=3722   ← "it pops up normally when stationary"
the submenu left the screen at x=690, step 1 of 17 (on screen: 3721, looking for 3722)
stationary shown=2 same-child=1
cross shown=1 lost=1                        ← "as soon as I move the mouse"
cross-stayed shown=1 same-child=0
FAIL: road: the owner's road did not finish
```

The note is the report in one line: 8 px of travel, still inside the parent's window,
and the window server went from showing the child to showing only the root on the
first step of seventeen.

and `close` still passing, which is what makes `close` worth having: it measures
the half the defect does not touch, so the green run after the fix means both
halves hold rather than that one of them was never checked.

## Six things about the harness, recorded because each one nearly made it lie

1. **The window server's on-screen list is not a list of on-screen windows.**
   `CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, …)` returns
   ordered-out windows too, and their entries still carry a `kCGWindowIsOnscreen`
   key — whose value is `false`. The first version of `popup_windows.py` tested the
   key for *presence*, so every popup looked like it was still up and the harness
   told the owner the defect did not reproduce. It does, on the first pixel of the
   move, at every speed tried (1 px, 4 px, 12 px, a jump straight in). Read the
   boolean: `CFBooleanGetValue`, never "not None".
2. **Two windows are not "my window".** With the child closed, a re-open elsewhere
   also makes two. `same-child=` compares the window **number**, so the claim is
   that the submenu the pointer set out for is the one still on screen.
3. **The pointer is a shared resource.** A gate that warps it and walks away leaves
   the next gate measuring wherever it was left: Phase 90's `bands` step failed
   during this work because another harness had left the pointer on the content
   area, and its synthetic press is judged against where the hardware pointer is.
   It passed in 7 s with the pointer parked. `qa/phase95`, `qa/phase90` and
   `qa/phase93` now all park it, and `wclick.py`'s `park` says where.
4. **`CGDisplayBounds` and `CGDisplayPixelsHigh` are not the pointer's space.**
   This Mac answered 1117 for one and 982 for the other, and the seam reported two
   different screen heights in two runs. So the harness does not trust the flip:
   it compares the popup's own dumped frame with the window server's (`dx`/`dy` on
   stderr, `dumped-vs-server=1` in the table). A wrong flip puts every click on the
   desktop and still "passes" a test that only counts windows.
5. **The dump's own field names are load-bearing.** `p95lvl:` carries `rows=<count>`,
   and collecting the rows under the same key turned the list into that string; and
   a row's `title=` is last, so taking "the remainder" for a title parsed the seam's
   `begin` line as one giant title and threw every field after it away. Both are in
   the code with a comment, because both looked like working code while they were
   wrong.
6. **The first window in a front-to-back list is not the child.** `road` asks whether
   the submenu on screen is the *same* submenu, by window number — and it first read
   that number from `shown()[0]` the instant the port logged the open. The port logs
   `makeKeyAndOrderFront:` a frame before the window server marks the window
   on-screen, so in that gap the list holds one entry and the first entry is the
   **root**. The claim then compares the root against the child and reports
   `same-child=0` for a submenu that never moved: this harness failed a Debug build
   that had the fix in it, three times over, before the number was *waited for*
   (`wait_child`) and the child named positively as "the popup that is up and is not
   the root". `close` had the same trap pointing the other way, where it would have
   reported a *switch* that never happened — a false green, which is worse than a
   false red. Lesson 1 and this one are the same lesson twice: what the window server
   hands back is a list, and neither presence nor position is identity. Both roads
   now print the two numbers they compared, because `same-child=0` on its own cannot
   be told apart from a submenu that really did change.

## Files

| file | what it is |
|---|---|
| `run.sh` | the harness: four steps, sandboxed launches, the owner's settings tree, `session.xml` and Dock witnessed before and after |
| `road.py` | drives the roads with real pointer events, reads the port's own row dump, prints the claim rows |
| `popup_windows.py` | the port's popups as the window server sees them — with the on-screen **boolean**, which is the whole story |
| `expected.txt` | the pinned rows, with why each pin is a pin |
