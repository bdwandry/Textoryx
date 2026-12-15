# Phase 97 — the product's name, said the same way everywhere

## The request

> "rename the product from Notepad++ to Textoryx, and use the icon I sent"
> — owner, 2026-12-15.

The icon is [tools/make_textoryx_icon.py](../../tools/make_textoryx_icon.py) and
`Resources/AppIcon.master.png`, and it is a separate job. This phase is the name,
and the name is the part that needed a gate.

## A rename is a rule with an exception, applied about four hundred times

> a string that means **this application** says **Textoryx**;
> a string that names **the Windows program** keeps **Notepad++**'s name.

The rule and its exceptions are written down once, in
[NppCore/include/NppProductName.h](../../NppCore/include/NppProductName.h). Both
halves need a check, because each half fails quietly in the opposite direction:

* leave a row that means this application saying `Notepad++` and the product still
  introduces itself by another program's name — the visible half of the job, the
  one anyone would notice;
* rename a row that names the Windows program and `"Notepad++ Home"` becomes
  `"Textoryx Home"`, which promises Textoryx's own page and opens
  notepad-plus-plus.org. That is not a spelling mistake, it is a wrong claim, and a
  check that only looked for stray `Notepad++` strings would have cheered it on.

So the five rows that name the upstream project's destinations keep the upstream's
name — **Notepad++ Home**, **Notepad++ Project Page**, **Notepad++ Online User
Manual**, **Notepad++ Community (Forum)**, **Notepad++ User Defined Languages
Collection** — and `golden/keep.tsv` lists the thirty-seven literals in the port's
own sources that do the same, each with its reason: a key persisted in
`config.xml` (`L"Notepad++::InternalFunction"`, `@"notepad++"`), a fixture whose
whole point is that the Windows program wrote it (`notepad++.exe`), the
Authenticode publisher the updater compares (`L"NOTEPAD++"`), the `subMenuId` key
`edit-readonlyInNotepad++` that code looks a menu entry up by, and the prose that
describes Windows.

What changed instead is everything that means this application: the bundle, the
executable, the identifier, the app menu, the title bar, the About and Quit rows,
`"Read-Only in Textoryx"`, `"Update Textoryx"`, the Services verb
`"Edit with Textoryx"`, the session document type, the settings folder, the
artifact names, and the icon.

## The settings folder moved, and moving it has a trap

`~/Library/Application Support/Notepad++` becomes `.../Textoryx`
([Sources/App/NppSettingsMigration.mm](../../Sources/App/NppSettingsMigration.mm)),
once, on the first run under the new name. It is a **copy**, not a move: someone
who installs Textoryx and then goes back to an older build must not find their
settings gone.

The trap is that the destination's *name* can exist before anything lives there.
The editor creates its settings folder before it reads `-settingsDir=` — the
create-if-missing `nppDoesDirectoryExist`/`mkdir` at the top of
`NppParameters::load()` (`Parameters.cpp:286`), the reference's `CreateDirectory`
twin — so a harness launch leaves `.../Textoryx` standing there empty. If the
carry-over asked "does the destination exist?", the owner's first real run would
find that empty folder, conclude the migration had already happened, and open an
empty editor with their config.xml still sitting in the old folder. The test is
"does the destination exist at all", and case 4 of `migration` is that empty folder.

A second trap was found after the phase closed, in the owner's real folder, and the
first version walked straight into it. "Does the destination **hold files**" is also
the wrong question: a folder can hold `backup/`, `themes/`, `plugins/` and six
`session-*.xml` and still have no `config.xml`, because a carry-over stopped
halfway. Counting that as migrated means no later launch brings the missing six, and
the person opens on defaults with their own `config.xml` sitting under a name the
app has sworn off — while the log says "copied". So the test is the one the editor
itself makes: **is there a `config.xml`**, the file `load()` reads first
(`Parameters.cpp:404-409`). A destination that is not a settings tree keeps being
carried into; a destination that is not a settings tree but already holds every name
the old folder has has nothing left to bring (`skipped-nothing-to-carry`), which is
what stops a defaults-only install copying the tree again on every launch. Cases 11,
12 and 13 of `migration` are these three.

The same run found the loop's own bug: on a name collision it `break`ed, and the
staging folder was then deleted whole, so **one existing file cost every remaining
child its copy**. A collision now ends one file, the rest still come across, and the
names that stayed are printed instead of dropped.

The other guards are `_cmdSettingsDir` (the caller chose a tree:
`Parameters.cpp:1408-1424`) and the QA environment variables. They are best effort,
and `carryover` exists because best effort needed checking: an environment does not
survive `openApplicationAtURL:`, which is how the product relaunches itself after
Plugins Admin and for `-multiInst`, so a relaunch during a test run starts from
launchd with neither guard — and one did carry the owner's tree over mid-sweep. What
makes that survivable is the copy's own shape (it destroys nothing, and since the
destination test asks for `config.xml` it is re-runnable until finished), not the
guards.

## Why there is no end-to-end first-run launch

`probe` measures it: macOS answers `NSSearchPathForDirectoriesInDomains` from the
real home whatever `$HOME` says —

```
with the real HOME : /Users/<user>/Library/Application Support
with HOME=/tmp/p97-qa/fake-home :
                                    /Users/<user>/Library/Application Support
```

— so a launch cannot be pointed at a temp tree, and a real first run would write
into the owner's `~/Library`. That is not a risk this harness takes on someone
else's machine, so the carry-over is proven by running the production file's
decision table against temp folders (`migration`, 39 checks in 13 cases) instead
of by launching, and the state of the one real folder is read from the outside
(`carryover`) rather than inferred. `probe` fails if the measurement ever changes,
because that would be the moment the end-to-end step becomes possible and this
excuse stops.

## The steps

| step | what it asks |
|---|---|
| `identity` | one launch reports what it calls itself — the seam, the bundle's own `Info.plist`, the Services verb, the title bar, the app menu, the two menu rows the rename touched and the five that name the upstream's pages — against `golden/identity.tsv`'s 27 rows, each tagged `product`, `upstream`, `both`, `absent` or `neutral`. The dump comes from the running app (`NPP_QA_P97_IDENTITY_DUMP`, `-[_qa97DumpIdentity]`), not from the source: the localization engine, the menu-init deletions and the boot-time Language pass all sit between a literal and the screen |
| `migration` | `NppSettingsMigration.mm` compiled into a tool with a driver, run over the decision table: no legacy folder; legacy and no destination; destination with settings; **destination that exists but is empty**; **destination that holds files but no `config.xml`** (the half-migrated tree — the missing files still come across); **destination that already has every name** (nothing left to carry, so no work at all); **a collision in the middle of the list** (three names kept, three brought, none abandoned); `-settingsDir=`; a QA run; a plain file named `Notepad++`; a symlinked plugin (it stays a symlink); no Application Support at all; and the eight result names, distinct and readable |
| `carryover` | the state of the **real** `~/Library/Application Support/Textoryx`, classified `fresh`, `empty`, `complete`, `defaults-only` or `partial` — and `partial` is a failure. The outside view of the same rule: the migration proves the rule on temp folders and the witnesses only prove a run changed nothing, and a half-built folder answers "unchanged" perfectly |
| `probe` | the HOME measurement above |
| `strings` | every product-naming literal in `Sources/`, `NppCore/`, `SamplePlugin/`, `TestPlugin/` and `Sources/App/Info.plist` against `golden/keep.tsv` — a new one fails, an entry that no longer matches fails, an entry whose count moved fails |
| `selectors` | how the harnesses address the **running** application. A port-side probe must select it by bundle identifier, never by process name — a process name is `CFBundleName`, which is what this phase changes. `golden/selectors.tsv` keeps the name-based selectors that are legitimate (the reference inside the owner's CrossOver bottle is a Wine process named `notepad++.exe`, with no macOS identity to name), each with its reason, and the expected identifier is read from `golden/identity.tsv` rather than typed again |
| `suite` | the three self-tests with their totals pinned (199 / 159 / 3460). This phase renames strings and adds a dump seam; it adds no checks, so a total that moved means it touched something it should not have |

## What the witnesses watch

Both spellings of the settings tree, before and after: the folder the product uses
now and the folder it used before. A run that created or filled either one has
leaked out of its sandbox — which is exactly the failure this phase could cause.
Plus the usual: `session.xml` by digest, the Dock — **our** tiles, not the Dock's
size, for the reason in `AGENTS.md` hard constraint 8 — and zero instances of this
build tree at the end.

These witnesses passed on the day the tree came back half-built, and that is worth
saying plainly: "nothing changed during this run" is not evidence that a folder is
whole, and this phase had no check for the difference until it needed one.

```
./run.sh                all seven steps (~40 s)
./run.sh migration      the carry-over's decision table (~10 s)
./run.sh --list         the step names
KEEP=1 ./run.sh         leave /tmp/p97-qa in place
```

## Related

* [docs/PLATFORM_MAPPING.md](../../docs/PLATFORM_MAPPING.md) — "Product name",
  "Settings location", "Application icon".
* [docs/PHASE_LOG.md](../../docs/PHASE_LOG.md) — the Phase 97 entry.
* [tools/product_name.py](../../tools/product_name.py) — the same rule for the
  generators that read the reference's files.
