# Phase 60 QA — the Run dialog (RunDlg.cpp / RunDlg.rc)

`NPP_QA_PHASE60=<mode>` boots the port on the seeded QA config
(`_qa34Prepare`), performs the mode's action and logs the geometry the
checks read (`p60-qa:` lines). `dlg` and `typed` return to the event loop;
`var`, `menu` and `err` block in a menu-tracking loop or a modal box, so
`shoot.sh` SIGKILLs the instance after the shot — nothing else is touched.

## Usage

    ./shoot.sh 1 dlg    dlg                    # the dialog as IDM_EXECUTE opens it
    ./shoot.sh 2 typed  typed                  # with a command line in the field
    ./shoot.sh 3 var    var   320 220          # the Variables popup open (padded shot)
    ./shoot.sh 4 menu   menu                   # the Run menu with one saved user command
    ./shoot.sh 5 err    err                    # the ShellExecute - ERROR box
    python3 parity.py /tmp /tmp/p60-qa

Logs land in `/tmp/p60_<mode>.log`, shots in `/tmp/p60-qa/` (override with
`NPP_QA_PHASE60_OUT`). The `ref-*.png` files here are the live Windows
reference captured through CrossOver (window-scoped, guarded — see
`wref.py`); `parity.py` compares the port's numbers against them.

## What parity.py asserts

* the dialog: `client` and the five control rectangles equal
  `IDD_RUN_DLG`'s dialog units times the port's one 1.5 factor
  (RunDlg.rc:27-39); the pixels agree with the log — the default Run
  button's blue ring spans the logged rect, the Save/Cancel labels sit at
  their rect centres.
* the reference: the same x edges (group box, combo, three buttons) measured
  from the reference's 2x pixels agree within the 2 pt border-inset drift
  (a wine button draws its border ~1 pt inside its logical rect, the port's
  NSButton bezel ~0.5 pt outside its frame).
* the Variables popup: eleven rows in rc order; the rows' text column sits
  at the + button's right edge + the Win32 menu gutter (11.5 pt) and the
  first row at the button's top edge — the screen mapping of
  `TrackPopupMenu(TPM_LEFTALIGN, rcButton.right, rcButton.top)`
  (RunDlg.cpp:491). `popUpMenuPositioningItem:inView:nil` anchors the first
  item's *text* at the point (pixel-verified, `NPP_QA_P60_ANCHOR=1` probe),
  so `variablesClicked:` gains that gutter back.
* the Run menu: three rc rows (`Notepad_plus.rc:1318-1323`), the
  `posBase - 1` separator, the user-command rows and the bare tail
  separator the reference's failed `MF_BYCOMMAND` insert leaves
  (`Parameters.cpp:1031-1035`).
* the failure box: its own, narrower window with text (`ShellExecute -
  ERROR` / `General failure.` / `Error Code: 31` — NSAlert chrome, the
  Tier-1 mapping of the reference's 300x182 MessageBox).

## Reference-capture notes

Two wine lessons from the recon (they cost a stray click each): menu items
must be driven with `press` **and** `release` (a bare `press` traps the
mouse inside the tracking loop), and combo text must be typed as key-code
taps (`wref.py type_keys`), not `unicode` payloads — wine's combo edit
control ignores the latter.
