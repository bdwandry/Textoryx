# Phase 94 — the text of a tab you left behind comes back

## The report

> "Alright here is the next issue I see, lets go to the tab section. When I open
> the app and let say make 4 new empty tabs. Then close the program. Then re-open
> the program. I would expect the same 4 tabs to be opened and restore whatever
> text I had in there. Even if I didn't actually save them to a specific file. The
> normal windows version does this just fine and does some sort of pre-caching or
> saving of a document, even if I didn't actually save it. So can you fix this
> please."
> — owner report, 2026-12-13 21:34, with a screenshot of one tab named **new 4**
> holding `sdadsda` and its red unsaved dot.

The report asks for two things, and they have different answers. The text of a
document you never saved **must** come back and did not — that part is a real
defect, and it was worse than "the text is missing". The four *empty* tabs coming
back is something the Windows source itself declines to do, and it is pinned here
rather than invented.

## What the "pre-caching" is

It has a name in the reference: **snapshot mode** (`NppGUI::_isSnapshotMode`,
`Parameters.h:871` — factory ON; `NppAppDefaults.h:233` here). A document you never
saved is written to `%USER%\backup\<name>@<timestamp>` and remembered in
`session.xml`'s `backupFilePath`, and the next launch reads its **content** from
that backup file (`NppIO.cpp:2540-2547`). The reference's own design note is
`Buffer.cpp:1249-1288`; the line that matters for untitled documents is
`Buffer.cpp:1280` — *"when a untitled document starts being modified, a backup file
will be created"*.

## What was missing: four of the six syncs

`backupCurrentBuffer()` writes **only the buffer you are standing on**. The
reference knows that and therefore calls it from six places:

| the reference | what it covers | the port had |
|---|---|---|
| `Notepad_plus.cpp:5070` | `switchEditViewTo` — the view is about to change | ✗ |
| `Notepad_plus.cpp:5271` | `activateBuffer` — the buffer is about to change | ✗ |
| `NppNotification.cpp:969` | a click on the other view's tab strip | ✗ |
| `NppNotification.cpp:983` | …the same, from the other strip | ✗ |
| `NppBigSwitch.cpp:1010` | the 7 s timer | ✓ |
| `NppBigSwitch.cpp:2960` | the exit path | ✓ |

The two the port kept both see only the tab you are on **now**. So the text of
every tab you had switched away from was saved by nothing. It still went into
`session.xml`, because `getCurrentOpenedFiles` counts any document with content
(`Notepad_plus.cpp:6615-6616`) — but with `backupFilePath=""`, and on the next
launch there is no file to read and no such file on disk, so **the tab does not
come back at all**.

Measured on the pre-fix build, four tabs holding a distinct text each:

```
p94: spread-tab1 name=new~1 len=13 dirty=1 mod=1 untitled=1 backup=none
p94: spread-tab2 name=new~2 len=13 dirty=1 mod=1 untitled=1 backup=none
p94: spread-tab3 name=new~3 len=13 dirty=1 mod=1 untitled=1 backup=none
p94: spread-tab4 name=new~4 len=13 dirty=1 mod=1 untitled=1 backup=none
p94: spread-quitting            ← and nothing after it
```

session.xml: four `<File>` entries, **three of them with an empty
`backupFilePath`**, one backup file on disk. The relaunch restored **one** tab.
And the last line above is the symptom the owner probably noticed first: the log
stops at the quit, because with four dirty-and-modified tabs the quit path reaches
`doSaveOrNot` and **the app sits there asking whether to save "new 1"**. The
pre-fix harness step reports exactly that, in those words.

## The fix

The reference's in-product syncs, at the reference's positions:

* `-[NppViewManager activateBuffer:whichOne:force:]`
  (`NppViewManager.mm:697`) — `Notepad_plus.cpp:5265-5272` verbatim. **This is the
  one that carries the text.**
* `-[NppViewManager switchEditViewTo:]` (`NppViewManager.mm:423`) —
  `Notepad_plus.cpp:5067-5072`. Phase 24 had left this as a comment reading
  *"snapshot mode backupCurrentBuffer() — Phase 24 (factory default off)"*. The
  flag is factory **ON**, and the owner's own `config.xml` asks for a 3000 ms
  `snapshotBackupTiming`. The wrong note is why the call was never wired up.
* `-[AppDelegate tabBar:clickedTab:selectionChanged:]`
  (`AppDelegate.mm:20467`) — `NppNotification.cpp:963-971` / `:977-985`. The
  reference gets two notifications here (`NM_CLICK`, then `TCN_SELCHANGE`) and this
  port gets one, because AppKit has no such pair; so the reference's condition —
  the active view is not the clicked bar's own — is what "before the switch" means
  on this road.

`switchEditViewTo`'s sync sits **after** the view swap, as in the reference, so it
reads the view being switched *to*. That looks wrong and is the reference's own
split of the work: the outgoing buffer is `activateBuffer`'s job. Keeping the
positions rather than "improving" them is what makes the two implementations answer
the same questions the same way.

## The other half of the report: four empty tabs

Four tabs with nothing typed in them come back as **one fresh `new 1`** — on
Windows too:

```cpp
// Notepad_plus.cpp:6615-6616
if (buf->isUntitled() && buf->docLength() == 0)
    continue;
```

An empty untitled document is never written into `session.xml`, so there is nothing
for a relaunch to restore. The `empty` step pins that (0 `<File>` entries, 0 backup
files, one fresh tab), because it is the half of the expectation the port must not
quietly exceed: making it deviate would mean the two programs disagree about what a
session *is*, which is a bigger change than the one this phase made.

## How this gate was validated

The three syncs were replaced with `if (… && NO)`, the app rebuilt, and
`./qa/phase94/run.sh spread road empty` run against it:

```
FAIL: spread: the app did not exit from ⌘Q — a prompt about unsaved documents is
      on the owner's screen, which means snapshot mode did not cover the quit
all 6 rows: the make launch …      all 4 rows: the relaunch …   (road)
all 6 rows: the empty launch …     all 4 rows: the relaunch …   (empty)
Phase 94 QA: 1 failure(s) across 3 step(s).
```

The `road` and `empty` steps pass with the defect in the tree, and that is why the
gate owns a step the owner's report did not describe. The owner's own road puts the
text in the tab that is **active at quit** — the one tab the exit path can save — so
it passes either way. A harness built only from the report would have printed green
rows over a bug that still loses every tab you switch away from. `spread` is what
makes the gate tell the truth.

(One honest cost: during that pre-fix validation the broken build's save prompt sat
on the owner's screen for the 20 s the step waits before it ends the instance. That
is the defect, on screen; the wait is 20 s rather than 60 s so it is short.)

## Measured, with the fix in place

`./qa/phase94/run.sh` on the Debug bundle, 2026-12-13:

```
session.xml: 4 <File> entries, 4 with a backup file (new 1, new 2, new 3, new 4)
all 6 rows: the spread launch: the tabs, their text, and the quit
all 10 rows: the relaunch: four tabs back, the right text in each, …
session.xml: 1 <File> entries, 1 with a backup file (new 4)
all 6 rows / all 4 rows: the owner's road, and the tab back holding `sdadsda`
session.xml: 0 <File> entries, 0 with a backup file (none)
all 6 rows / all 4 rows: four empty tabs → one fresh document
totals pinned: 199 / 159 / 3457
user's settings tree: identical · user's session.xml: unchanged · Dock: 23 → 23
```

`check-tab1-text=text-in-tab-1` … `check-tab4-text=text-in-tab-4`, and
`check-active-index=4` — the tab that was active at the quit is the tab you land on.

The owner's own tree was the first test of this, before any fix: a copy of
`~/Library/Application Support/Notepad++` (whose `session.xml` their 21:33 quit had
written, with `new 4` and its backup) restored `new 4` holding `sdadsda`. So the
plain case was never broken — which is also why the report needed measuring before
it needed fixing.

## The steps

| step | what it drives | rows |
|---|---|---|
| `spread` | four tabs, a **different** text in each, walked in tab order with no wait for the timer, ⌘Q, then a second launch that reads every tab's text back | 6 + 10 |
| `road` | the owner's road as reported and screenshotted — four tabs, the text in the active one, ⌘Q | 6 + 4 |
| `empty` | four tabs, nothing typed in, ⌘Q — the reference's own skip, pinned | 6 + 4 |
| `suite` | the three suites, totals pinned | 199 / 159 / 3457 |

Each road is **two launches over one sandbox settings directory**: the quitting
launch, then the relaunch. `session.xml` is also read from disk (`session_check`),
not trusted from the log, because the file is what the relaunch actually reads: an
entry whose `backupFilePath` is empty is a tab that cannot come back, whatever the
log says.

## What this harness has to do differently

* **No `-nosession`.** That flag is `isSnapshotMode()`'s third term, so passing it
  would switch the mechanism under test off and every road would then "pass" by
  restoring nothing. Every launch still gets its own `-settingsDir`, so the owner's
  tree is never the one written to — and the harness witnesses that tree, their
  `session.xml` and their Dock before and after.
* **The quitting launch must exit by itself.** ⌘Q runs
  `applicationShouldTerminate:`, which is where the exit-time backup and the
  session write live. A process still alive after the quit marker is a process
  sitting on the owner's screen asking about unsaved documents, so the step says
  that in those words instead of reporting a timeout.
* **Reported strings are space-free.** The display name is reported with its spaces
  as `~` (`new~4`) and the backup path as `set`/`none`, because the harness compares
  `key=value` tokens: a space would split `new 4` into a claim about `new` and a
  stray token nothing compares. Phase 93 learned that the hard way, when an
  `app-alive` claim turned out to be unchecked.
