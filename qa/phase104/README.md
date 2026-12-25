# Phase 104 — the three special-view commands: Summary, Post-It, Distraction Free

`docs/USER_GUIDE.md`'s generated gap table carried exactly three menu commands
whose `case` body was a comment — the port offered the row and answered
nothing. This phase implements all three and measures each one at the place it
can actually be seen.

## What the reference does (and the port now does)

- **View ▸ Summary** (`NppCommands.cpp:2836-2912`) — one localised message
  box. For a saved file it leads with the full path, the created and modified
  times; always then the document's counts: characters without line endings,
  words, lines, document length, and the selection (characters, bytes, ranges).
  The counts are `Notepad_plus.cpp:4444-4598` — `getCurrentDocCharCount`,
  `wordCount` (the reference's regex through Count-All), `getSelectedCharNumber`,
  `getSelectedBytes`, `getSelectedAreas`, `commafyInt`.
- **View ▸ Post-It** (`postItToggle`, `Notepad_plus.cpp:6301-6410`) — hides the
  status bar, the tab bar, the menu and the toolbar, turns always-on-top on,
  makes the window borderless and topmost (`WS_POPUP` + `HWND_TOPMOST`), and
  floats a small restore button at the top-right corner. Pressing it, or the
  command again, puts every one of those back.
- **View ▸ Distraction Free** (`distractionFreeToggle`, `:6414-6496`) — the
  reference composes its own full-screen (maximise to the monitor) with Post-It,
  then hides the second view and every visible docked panel and sets the editor's
  left/right margins to `getDistractionFreePadding(width)` = `width / divPart`.
  The three guards (`NppCommands.cpp:2483/2490/2496-2502`) keep the three modes
  mutually exclusive: Full Screen and Post-It are inert while Distraction Free
  is on, and Distraction Free toggles only when all three states agree.

## The port

- `Sources/App/NppSpecialView.h` — `VisibleGUIConf` (`Notepad_plus.h:111-131`)
  and the restore button's status bitmask (`lesDlgs.h:28-31`), field for field.
- `Sources/App/NppRestoreButton.{h,mm}` — `ButtonDlg` (`lesDlgs.h:33-59`,
  `lesDlgs.cpp:24-97`, `IDD_BUTTON_DLG`): a borderless owned window holding the
  resource's `+` button, dispatching the command the status bits name.
- `Sources/App/NppCommandDispatcher.mm` — the two toggles, the Summary case and
  its five helpers, the now-live guards, and the `NPPM_INTERNAL_UPDATETEXTZONEPADDING`
  distraction-free branch (`NppBigSwitch.cpp:4078-4085`) that was unreachable
  while the command was a stub.
- `Sources/App/AppDelegate.mm` — `NppMainWindow` answers `canBecomeKeyWindow`
  / `canBecomeMainWindow` (a borderless window is not key by default, which would
  make the editor untypeable for the whole mode — the same two overrides
  `NppDockFloatWindow` carries).

### The two documented deviations

- **Distraction Free unwinds in one pass.** The reference opens with
  `fullScreenToggle(); postItToggle();` and lets their disable branches unwind
  the window. This port's Full Screen is `NSWindow`'s own (the Phase-45 mapping
  — a full-screen space), and a borderless Post-It popup cannot live inside one,
  so the port's Distraction Free owns the whole window state and restores it in
  one pass. Every end state is the reference's; the shape is not, and it is named
  in the method and in the phase entry.
- **Distraction Free maximises to `visibleFrame`, not the whole monitor.** The
  reference fills `rcMonitor`; its `HWND_TOP` already yields to the Windows
  taskbar, and this port's menu bar and Dock float above the window the same way,
  so `visibleFrame` is that yield. No macOS app covers the system menu bar outside
  true full-screen.

## Steps

| step | what it proves |
|---|---|
| `plan` | this table and `run.sh`'s step list are the same list |
| `summary` | the box, the mode-independent counts of the `"hello"` fixture (5 / 1 / 1 / 5, selection 5 / 5 / 1), and no path line on the unsaved road |
| `summary-saved` | a saved document adds the path / created / modified lines, naming the fixture, with the counts still right |
| `postit` | the four chrome bands hide, the window floats (`level 3`) and goes borderless, the restore button's owned window appears — and every one of them comes back |
| `df` | the margins become `width / divPart` (computed from the dumped maximised width, `divPart` pinned to the factory 4), the chrome hides, the frame equals the screen's `visibleFrame`, the button appears — and the margins, chrome and frame are restored |
| `guards` | Full Screen and Post-It are inert while Distraction Free is on, and Distraction Free then turns itself off |
| `untouched` | the owner's settings tree is byte-for-byte where it was found |

## The oracle, and what is not one

The Summary counts are checked against values derived by hand from the
reference's formulas for an **ASCII, single-line, no-trailing-newline** fixture
(`"hello"`), so a UTF-8 document and a 7-bit document agree on every one of them
and the expectation needs no encoding assumption. The Distraction Free margin is
checked against the reference's own `getDistractionFreePadding` formula applied
to the width the seam itself dumped — so it holds on any screen size — with
`divPart` pinned to the factory default 4. The Post-It and Distraction Free
window facts (chrome flags, level, borderless, frame, the owned button) are read
off the live window, not off the port's belief about it.

The created/modified **times** are the file's real timestamps and are not
compared — only that the lines are present and named.

## Known limits

- The full visual-parity sweep (`qa/phase58`) still needs the CrossOver reference
  captures, which are not on this machine; this harness measures state, not pixels.
- Post-It and Distraction Free are measured in the accessory (no-Dock) policy
  every harness carries; the window facts they change are the same ones a
  foreground launch changes.
