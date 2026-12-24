# Phase 102 — the ghost-typing easter eggs

The owner's report: highlight a name, **? ▸ About Notepad++**, and the port
should open a new tab and type a quote, the way Windows does. It did not — the
whole quote mechanism was absent and the ledger carried it as a Tier-4 "no
counterpart" row. This phase ports it and measures every road.

## What the reference does (and the port now does)

The mechanism is `Notepad_plus.cpp:8039-8686` plus its two call sites:

- **The table** — 281 rows (`Notepad_plus.cpp:8039-8322`), every one
  `SC_CP_UTF8`; the lookup `getQuoteIndexFrom` (`:8640-8661`) is a
  case-insensitive scan with two sentinels: `-2` for `Get them all!!!` (which
  answers the reference's *empty* `showAllQuotes`) and `-1` for anything the
  table does not carry. The trigger word is **`random`** in any case — not
  `Randome`, which names nothing and gets the About dialog.
- **The player** (`threadTextPlayer`, `:8365-8514`) — opens a new document,
  sets the encoding and the language, then types the quote one character at a
  time with randomized delays, stopping the moment the typed-into buffer stops
  being current. A row whose author is not `Anonymous`-ish gets a `\n- author`
  suffix typed after it.
- **The troll** (`threadTextTroller`, `:8517-8597`) — a trolling row now and
  then (1 draw in 30, past character 20, after a space) types one of five wtf
  texts and deletes it again in one of four ways, all before the quote
  continues.
- **The selection road** (`NppCommands.cpp:3749-3789`) — `IDM_ABOUT` with a
  selection that names a quote types it instead of opening the About dialog;
  `noEasterEggs.xml` suppresses the typing but not the return.
- **The boot roads** (`Notepad_plus_Window.cpp:361-417`) — `-qn=` names a row,
  `-qt=` is the quote, `-qf=` is a file whose content is the quote, `-qSpeed`
  (1/2/3 → slow/rapid/speedOfLight) sets the speed on the two user-quote roads
  only.

## The port

- `NppCore/include/NppQuotes.h` + `NppCore/src/NppQuotes.cpp` — the table, the
  lookup, the trolling constants (the data half; platform-independent).
- `Sources/App/NppGhostTyping.{h,mm}` — the player (the App half; it drives
  Scintilla and the menu commands). Tier-2: the reference's dedicated thread +
  `Sleep` + `SendMessage` becomes a chain of scheduled main-queue blocks — the
  same characters, order, delay shapes, buffer-switch abort and
  troll-then-resume serialization, delivered on the thread AppKit requires.
- `NppCommandDispatcher.mm` — the `IDM_ABOUT` selection road.
- `AppDelegate.mm` — the `-qn`/`-qt`/`-qf`/`-qSpeed` boot consumption.

Three reference races are closed rather than ported (each deletes or stalls
real work; none is an observable behaviour): the stale buffer-id reads in
`deleteBack`/`deleteForward`/`selectBack`, method 2's final `DELETEBACK` running
after its loop broke, and method 3's mutex-leaking early return. See the
`.mm` header.

## Steps

| step | what it proves |
|---|---|
| `plan` | this table and `run.sh`'s step list are the same list |
| `lookup` | the 281-row table and the case-insensitive lookup, read back fact for fact (count, case, `random`'s range, the `-2` sentinel, the `#103` the table skips, the one `speedOfLight` row, the trolling constants) |
| `boot-qn` | `-qn=Notepad++` types the row **and** the `- Notepad++` author suffix |
| `boot-qt` | `-qt` types the text; the boot roads' `Anonymous #999` author stays silent |
| `boot-qf` | `-qf` types a file's content |
| `speed` | `-qSpeed1/2/3` → slow/rapid/speedOfLight on `-qt`, and `-qn` keeps the row's own speed |
| `about-quote` | select a name, About, and a **new tab** types the quote |
| `about-dialog` | select an unknown name and the About panel is the answer |
| `about-all` | `Get them all!!!` does nothing visible (the reference's empty `showAllQuotes`) |
| `about-suppressed` | `noEasterEggs.xml` present: a known name does nothing at all — no typing, no dialog |
| `cancel` | the view switches away before the first character and the player's own check stops it |
| `troll` | the forced gag types a wtf text, deletes it, and the document comes back as the bare quote |
| `untouched` | the owner's settings tree is byte-for-byte where it was found |

Every launch is sandboxed (`-settingsDir`, `NPP_QA_INSTANCE_DIR`, `-nosession`,
accessory, `NPP_QA_SKIP_SELFTEST=1`) and killed by the harness.
`NPP_QA_PHASE102_QUICK=1` collapses the per-character delays to zero so a quote
finishes in well under a second — the transport of the timing, never its shape.

```sh
zsh qa/phase102/run.sh            # every step
zsh qa/phase102/run.sh lookup     # one step
zsh qa/phase102/run.sh --list     # the step names
```
