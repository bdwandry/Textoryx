# Phase 101 — the extension a Save writes, the first-run offer, and the file that starts the app

The owner's three asks of 2026-12-15, in their words:

> 1. When I do a save as, it should add a default extension (e.g. .txt) and then it
>    will automatically enact a syntax highlighting depending on a language.
> 2. On a fresh install it should propose to be the default editor for .txt and the
>    other types it supports.
> 3. When I drag and drop a file on the dock icon, it should open it.

All three were gaps in the port, and the third was a defect rather than a missing
feature: a file handed to a **running** instance opened correctly, and that is the only
case the existing harnesses could reach, so the case where the application had to start
first had never been measured at all.

## Why each ask needs a different kind of proof

| Ask | Where it lives | What counts as proof |
|---|---|---|
| the extension | the Save dialog, and then the buffer's lexer | the name the panel **opens** with, the path the buffer ends up carrying, and the language that path selected |
| the offer | a first-run dialog, and Launch Services | the decision the production call computes **before** it draws anything — never the dialog itself, which is a window on a person's screen |
| the cold launch | between Launch Services and `applicationDidFinishLaunching:` | a real `open -a` with a document, and the road markers the port already prints |

The middle row is the reason this harness has a step that asserts nothing was drawn.
Every other harness here measures a window by opening it; this one measures a window by
proving it stayed closed.

## The steps

| Step | What it proves |
|---|---|
| `plan` | `run.sh`'s `ALL_STEPS` and this table are the same list — the convention every harness in `qa/` keeps. |
| `save-as` | The extension rule, read off a live Save As. `NppCommandDispatcher.fileSaveAs:isSaveCopy:` now applies the reference's own helpers (`hasExt`, `get1stExt`, `replaceExt`, `changeExt`, over the language's `ext=` list from `langs.model.xml`) twice: once to the name the panel opens with, once after the panel is confirmed. The seam (`NPP_QA_PHASE101`, `AppDelegate._qa101Act`) answers the panel from a block, because a harness cannot type into a real `NSSavePanel`; the block receives exactly the string the panel would have shown, so **the pre-fill is measured, not only the append**. Six cases: an untitled document becomes `p101 notes.txt`; `p101 python.py` is left alone and the buffer ends on **Python**; `p101 archive.tar` keeps `.tar` and stays on Normal text, because the reference's `hasExt` is *any* dot; a document put into Python by the Language menu proposes `.py`, which is what proves the extension comes from the language rather than from a hardcoded `txt`; a Cancel writes nothing and leaves the document untitled; and a document already named `p101 keep.txt` is offered exactly that name, not `p101 keep.txt.txt`. The run then requires exactly the five files it intended to write. |
| `offer` | The first-run offer to become the default text editor, **without asking anyone**. The seam reports `nppDefaultEditorOfferWorldDecision()` — the same decision the production call computes before it decides whether to draw — plus the decision table, the remembered-answer rule, and the four strings it would put in the dialog. The launch that runs it is a harness launch, so it must resolve to `skipped-qa-run`; that single assertion is what keeps a system consent dialog off the owner's screen, and it reads the production function rather than a copy, so the guard cannot be changed in one place and missed in the other. `real-defaults-touched=0` proves the run wrote nothing to the person's own preferences. The dialog is then read **as an object**: two buttons, the offer first, and the conservative choice — `Keep Using TextEdit` — as the default, because the default is what Return answers and the system's own consent dialog on the far side of this answer does the same. `alert-drawn=0` is this step's own safety net: the seam reads the alert without attaching it, and attaching is what orders a window in. That no dialog appeared is also proven by the seam's own `reported` line: the offer is a modal, so a launch that presented it would have blocked there forever. |
| `cold-open` | A file that **starts** the application, which is what a drop on the Dock tile, a double-click and "Open With…" all are. The harness runs a real `open -n -j -g -a Textoryx.app <file>` against a fresh instance and reads the `p68-qa-opened:` road markers. Before the fix the sequence was `road=openurls … current=-` followed by `p68-qa-frame: 0,0,0,0` — AppKit delivers `application:openURLs:` **before** `applicationDidFinishLaunching:`, so the open went to a nil dispatcher and the app launched showing an empty `new 1`. The step now requires `road=odoc-early … current=-` (the open really did arrive early, so the launch really was cold), then `road=odoc … current=<the file>` with a non-zero window frame (the replay opened it once, into a window). It also requires that `road=boot` stays silent: the file was passed as a document, not as an argv token, so a second road opening it would mean the file arrives twice. |
| `drift` | The breaking test, and the only step here that compiles. Both rules are broken in **one** build — the Save dialog's pre-fill (`nppChangeExt` on the name the panel opens with) and the cold-launch replay (`openEarlyDocuments`) — and the harness requires `save-as` **and** `cold-open` to fail against it. Then it restores both files from the bytes it found, checks their md5, rebuilds, and requires both steps green again. Each edit is applied only if its target string occurs **exactly once**, and the marker is grepped for afterwards: a sabotage that silently stops matching because somebody reworded a line is a gate that silently passes. The files come back from this step's own copies rather than from `git`, because the phase's own work lives in them and a "restore" from HEAD would delete a colleague's uncommitted fix. |
| `untouched` | The owner's machine, byte-for-byte where it was found: `Textoryx/config.xml`, `Textoryx/session.xml`, the legacy `Notepad++/session.xml`, and the remembered answer to the offer. The answer is compared as a **value**, not as an absence — a person who accepted the offer on their own machine has every right to find it there; what this harness must not do is put it there. |

```sh
zsh qa/phase101/run.sh                 # all six
zsh qa/phase101/run.sh cold-open       # just the cold launch (needs a Debug build)
zsh qa/phase101/run.sh save-as offer   # one launch, both readings of its log
zsh qa/phase101/run.sh drift           # the breaking test (two incremental builds)
KEEP=1 zsh qa/phase101/run.sh          # leave /private/tmp/tx101 behind
```

`save-as` and `offer` share one seam launch on purpose: one log, two readings, and one
chance to fail instead of two. `drift` is the slow step — two incremental builds — and
the other four are cheap, so a session that only wants to know whether the three
features still work runs the first four.

## Why the offer claims one extension

The system asks for consent **once per content type**. Measured on 2026-12-15, three
calls produced three separate dialogs — so an offer that claimed all 77 extensions the
bundle declares would be a wall of dialogs, which is not an offer but an ambush. The
offer therefore takes `public.plain-text` (what `.txt` is), the one type the owner named,
and points at Settings ▸ Preferences ▸ File Association for every other type, which is
the reference's own page where each takeover is one deliberate click. The harness pins
`offer-extension=.txt` so the prose cannot quietly grow past what the code does.

The mechanism itself is not new: `NppFileAssociationStore` has driven
`setDefaultApplicationAtURL:toOpenContentType:completionHandler:` since Phase 56. What
was missing was the *moment* — a DMG drag-to-Applications install runs no setup program,
so nothing ever asked a new user the question the Windows installer's components page
asks, and the bundle sat in `LSHandlerRank = Alternate`: offered in "Open With…", never
the default.

That Phase-56 write had also never been reached by a real click, and reaching it found a
bug: the completion was collected behind a semaphore, while the system answers only
**after** its own consent dialog is answered. A click on the File Association page's Add
button would have frozen the application with that dialog on screen and no run loop left
to answer it. The synchronous form now refuses on the main thread and the page uses the
completion pair; `qa/phase101` never enables the write, so no harness can produce a
prompt.

## What this phase changed

| File | Change |
|---|---|
| `Sources/App/AppDelegate.mm` | `application:openURLs:` parks an open that arrives before the documents have a home, and `openEarlyDocuments` replays it where the reference opens a cold launch's file names (`Notepad_plus_Window.cpp:326`, right after `consumeBootCmdLineFileList`, before `NPPN_READY`); the first-run offer is scheduled on the next turn of the run loop; the `NPP_QA_PHASE101` seam. |
| `Sources/App/NppCommandDispatcher.mm`, `.h` | the reference's extension rule (`exts2Filters`, `get1stExt`, `hasExt`, `replaceExt`, `changeExt`) and the buffer's language extension list, applied in `fileSaveAs:isSaveCopy:` before the panel opens and again after it is confirmed; `saveAsPanelHandler`, the seam that answers the panel. |
| `Sources/App/NppDefaultEditorOffer.h`, `.mm` | the first-run offer: the decision, the remembered answer, the wording, and the QA guard. |
| `Sources/App/NppPreferenceDialog.mm`, `.h` | `handlerURLForExtension:`; the asynchronous register/unregister pair, and the synchronous pair's refusal to block the main thread. |
| `docs/PLATFORM_MAPPING.md` | the File Association row, which claimed the page was a read-only Tier-3 stand-in; the Save-side row, which had no extension rule; the launch-with-document row, which described only a running instance; and the Phase-56 row, whose "behind a `dispatch_semaphore`" is no longer true on the main thread. |
| `docs/USER_GUIDE.md` | what **Save As…** puts in the name field, that the highlighting follows that name, that a Dock drop on an application that is not running starts it, and a Windows-to-macOS row for the installer's file-type question. |
