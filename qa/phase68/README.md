# Phase 68 QA — the command line, the single instance, and the four roads a file takes in

Phase 68's suite proves the parser (`winmain.cpp`'s tokenizer and flag table) and the
handoff protocol (framing, digest challenge, the three ways of dying) inside one
process. This harness proves the parts that only exist **across** processes: that a
second copy of the app really hands its files to the first and disappears, that Launch
Services reaches the instance that is already up, that a peer which is not another copy
of the binary gets nothing, and that the two silent modes really quit by themselves.

Every road ends in the same function the reference uses (`loadCommandlineParams`), so
each mode asserts the `p68-qa-opened:` line that names the road and the document the
run ends on:

    p68-qa-opened: road=boot names="/private/tmp/p68-qa/p68 a.txt" "/private/tmp/p68-qa/p68 b.txt"  current=/private/tmp/p68-qa/p68 b.txt
    p68-qa-frame: 364,117,1000,672
    p68-qa-window: layer=8 area=190240 rect=659,131,410,464

The markers are behind `NPP_QA_PHASE68` (any value), so an ordinary launch logs nothing
extra. `p68-qa-frame:` is the main window in screencapture's top-left space and
`p68-qa-window:` is every window of the process, dumped 0.9 s later from another thread
— the `-loadingTime` box and the `--help` dialog block the main thread, exactly like the
menu tracking that made Phase 66 and 67 do it this way, and `shoot_dialog` crops the
smallest of those rectangles that is not the main window.

Read the paths as canonical (`/private/tmp`, not `/tmp`), and read `seed_files` before
any assertion: it rebuilds `$WORK` with `pwd -P`, because `/tmp` is a symlink and the two
roads would otherwise disagree about one and the same file. Road 1 echoes the token the
process was given, and `nppGetFullPathName` is lexical — it does not resolve symlinks, any
more than `GetFullPathName` does; road 3 gets its path from Launch Services, which answers
the physical one. Canonical on both sides is the only way a `grep` can compare them.

That is also why finding 1 of this phase (`nppGetFullPathName` answering a relative name
without its leading `/`) mattered: `GetFullPathName` always answers an absolute path, and
the reference's file-open path assumes the answer it gives is one.

## Usage

    ./run.sh                      every mode, in the order below
    ./run.sh boot handoff         only these modes
    KEEP=1 ./run.sh handoff       leave /tmp/p68-qa (logs, seeded files) in place

`run.sh` refuses to start while a port instance is running. What it does:

1. snapshot the user's plugin tree (`md5` of every file) and `session.xml`;
2. seed `/tmp/p68-qa` with names that contain spaces — quoting is half of what
   `winmain.cpp:871-887` is about — and point `NPP_QA_INSTANCE_DIR` at a folder of its
   own, so its instances can neither hand a file to the Notepad++ the user has open nor
   take the lock that instance holds;
3. run each mode against its own log, asserting the markers;
4. `kill -9` every instance (no session save, no prompt), except the two modes that
   must exit by themselves;
5. re-snapshot and refuse to call the run good unless both snapshots match.

## The modes

| mode | what it proves | shot |
| --- | --- | --- |
| `selftest` | the Phase-68 block of the suite runs in a real launch, and no `p68:` check fails | — |
| `boot` | road 1: two files on the command line, the **last** one ends up shown (`Notepad_plus.cpp:7184-7197`) | `port-boot.png` |
| `handoff` | road 2: the second process logs `NppInstance: handed 1 file(s)`, exits 0 and opens **no** window; the first logs `road=handoff` and shows the file | `port-handoff.png` |
| `openurls` | road 3: `open -a` on the running instance reaches `openFileNamesViaCmdLinePath:`, not a second process | `port-openurls.png` |
| `reopen` | a bare relaunch restores and raises, and opens nothing (`p68-qa-reopen:`, and no `road=openurls` line) | `port-reopen.png` |
| `foreign` | `foreign_peer.c`, compiled as its own binary, writes a **well-formed** frame to the real socket: the receiver answers nothing and logs `NppIpc: reject:` naming both paths — `isSenderTrusted` before the digest, per message | — |
| `funclist` | `-export=functionList` writes `<source>.result.json` with the file's functions and exits by itself | — |
| `quickprint` | `-quickPrint` as shipped: the print step is **declined and logged**, and the exit still runs | — |
| `quickprintpdf` | the same flag with the seam redirected: the chain runs end to end and renders a PDF instead of putting paper through the default printer | — |
| `loadingtime` | `-loadingTime` shows the reference's five-line box, caption included | `port-loadingtime.png` |
| `help` | `--help` runs the Command Line Arguments dialog and the launch **continues** (`--help` never exits) | `port-help.png` |
| `nosession` | `-nosession <file>`: the file is the only document, whatever the user's session holds | `port-nosession.png` |
| `assoc` | the built `Info.plist` declares every extension of `defExtArray` (`regExtDlg.cpp:32-69`) and owns exactly one type (`.npp`) | — |

## Nothing here prints

The machine's default printer is a real device. `-quickPrint`'s print step is the
reference's `IDM_FILE_PRINTNOW` — no dialog, straight to the default printer — and this
port refuses that on a flag's word, so the dispatcher's `printNowHandler` **declines and
logs** unless a host installs a handler. `quickprintpdf` is that handler: it renders
through `NppPrinter`'s `CGPDFContext` seam (`NPP_QA_PHASE68_PDF=<file>`), the same route
every print QA of this port takes. `quickprint` asserts the shipped default, so the
harness proves both halves without ever asking the printer for anything.

## Notes on the two roads that are not the reference's

Roads 3 and 4 have no Windows twin: on Windows a double-clicked document starts
`notepad++.exe`, which parses its own command line and then either opens the file or
hands it to the running instance. macOS starts no second process for a running app, so
`openURLs:` and the drop entry points feed the same `loadCommandlineParams` by hand —
including the DTO's `-1/-1/-1` answers, which is what "no `-n`/`-c`/`-p` was given"
means (`winmain.cpp:295`). A DTO built from its own defaults would say "jump to position
0" and move the caret of every double-clicked file. See `docs/PLATFORM_MAPPING.md`.
