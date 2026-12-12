# Phase 83 — Release polish and handover

The last of the original 84 phases, and the only one whose deliverable is a **claim a stranger can
check**. Eighty-two phases of porting leave two kinds of debt: the artifacts, which
somebody has to hash and sign and describe, and the prose, which everybody has been
believing. This harness stops the believing.

Two rules make its output worth reading:

**Nothing in the two new documents is typed.** `docs/RELEASE_NOTES.md` and
`docs/HANDOVER.md` carry six generated blocks between them, and every number in them —
version, artifact names, byte sizes, checksums, signing identity, architecture, suite
totals, the open-issue list, the plugin-API gap — is rewritten from `build/pkg/`, the
built bundle, `docs/PLATFORM_MAPPING.md` and the dispatcher's `switch`. `docs`
regenerates and diffs: a document that has rotted cannot be committed, in either
direction — a gap that got fixed but is still advertised fails as hard as one that grew
in silence.

**A gap is stated with its size.** "The port is 1:1 with Windows" is not printed
anywhere, because it is not true in every corner. The ledger says 8 of its 548 rows are
not simply ported; the plugin surface says 97 of the reference's 118 published
`NPPM_*` messages are served, 1 is recognised and answers nothing, and 20 are not served
for four different reasons the audit keeps apart. Those numbers are in the documents, and
the gate fails if the documents and the measurements disagree.

## The audit, and the number it got wrong first

`audit.py` counts two things that had only ever been asserted in prose. Its first draft
reported that the port answered **70** of the 118 messages, and that number was wrong
in the most convincing possible way: it counted a message as answered if the port's
source mentioned it anywhere, and 21 of those mentions were comments describing what
the port does *instead* of the message. The real number is 49 — which is what
`docs/PLUGIN_API.md` had always said, because `qa/phase80` parses the dispatcher
instead of grep-ing it.

So the audit now asks Phase 80's parser who answers, and adds the state that grep could
never see: **recognised**, a `case` that exists and answers nothing
(`NPPM_GETMENUHANDLE`). A plugin author reading a `case` reads an implementation. That
state is the reason to keep this audit rather than a sentence in a README. Phase 87
emptied that bucket on 2026-12-12 by serving the message, and the bucket stays in the
partition: an empty bucket a gate still checks is what tells "no `case` answers
nothing" apart from "nobody looked", which is the difference this audit exists to make.

Phase 86 moved the surface — 48 messages landed, so 49 served became 97 — and the residue
split into kinds a keyword scan cannot write. `bucket()` answers six ways now: `served`,
`recognised`, `to-implement`, `deprecated`, `no-counterpart` (the message hands the host a
window handle, and this platform has none to hand back), and `port-impossible`: decisions
**this repository** made that the reference's own comment does not state, held in
`PORT_IMPOSSIBLE` with the sentence that says why. That sentence becomes the `reason`
column of `golden/plugin-api.tsv` and a section of the handover's api-gap table, because a
scan of `Notepad_plus_msgs.h` cannot produce it — `NPPM_GETWINDOWSVERSION`'s comment says
nothing a scan would catch, and `NPPM_GETEXTERNALLEXERAUTOINDENTMODE`'s is a paragraph
about a lexer. The table is guarded rather than trusted: a message listed there that the
dispatcher **does** serve fails the `messages` step, because a decision that outlived the
code that made it keeps a working message in the "cannot be done" column forever.
`NPPM_GETDARKMODECOLORS` is the proof the guard is not hypothetical — it joined the switch
in Phase 86 while `NPPM_DARKMODESUBCLASSANDTHEME` beside it stays impossible, and an entry
that had been written for the pair would have been stale the day it shipped.

The same lesson ran the other way in the ledger: ten rows said `🔜 planned` about work
that had shipped in Phases 6 to 67 — the `config.xml` bootstrap, the plugin router, the
`CRITICAL_SECTION` replacement, GDI printing. `🔜` is now retired from the legend, and
`mapping` fails the file if a row still carries it, or if a `⏳`/`🚫` row does not say
where its gap is written down.

## Commands

```sh
python3 qa/phase83/audit.py all --bless      # re-measure both ledgers into golden/
python3 qa/phase83/audit.py messages         # the gate: the surface has not moved
python3 qa/phase83/audit.py mapping          # the gate: no planned row, every gap pointed at
python3 qa/phase83/release.py manifest       # hash the artifacts of record
python3 qa/phase83/release.py reference      # our version vs the reference's own header
python3 qa/phase83/release.py docs --write   # regenerate the six blocks
python3 qa/phase83/release.py blocks         # every block present and non-empty
python3 qa/phase83/release.py check          # documents, manifest and artifacts agree
zsh qa/phase83/run.sh                        # everything, about six minutes
zsh qa/phase83/run.sh audit docs handover    # the fast half
```

## Steps

| Step | What it proves |
|---|---|
| `plan` | The artifacts exist, and the version is one fact in five notations: the reference's `VERSION_PRODUCT_VALUE`, the bundle, the two file names, and the running app. And the step list in this file is the step list in `run.sh` — a step nobody documented is a step nobody runs |
| `audit` | Both ledgers, re-measured against `golden/`. The message surface may not drift without the documents changing; the mechanism ledger may not carry a `🔜 planned` row, an unmarked row, or a `⏳`/`🚫` row that does not name where its gap is written |
| `manifest` | The artifacts on disk hash to what `golden/release.tsv` recorded. An artifact that moved after the manifest was written is not the artifact the release notes describe. Note what this step is **not**: it is not a reproducibility check, because `tools/package.py all` is not reproducible — two runs on an unchanged tree give different images (the ad-hoc CDHash and the volume's timestamps are inside the image), so the recorded digests describe ONE packaging run and every repackage must be followed by `release.py manifest` and `release.py docs --write` |
| `provenance` | The DMG and the zip carry **the same program**: the same file list, the same executable digest, both verifying under `codesign --strict`, both with the two entitlements, the bundle's `CFBundleVersion` equal to the version in the file names |
| `docs` | The six generated blocks agree with the data, and the six `qa/phase80` gates pass over the whole corpus — which now includes the two documents this phase wrote |
| `suite` | The suite runs in the **packaged Debug** bundle — staged and signed by the same tool with the same flags as the artifact — at 199 / 159 / 3457. The Release artifact cannot run it at all: the suite is `#if DEBUG`, because its ~30 activations would each buy a Dock tile. The totals are written to `golden/suite.tsv`, which is what the handover's state table reads. Three of its checks (`p45`'s focus trio) need the app to hold the foreground for 0.6 s, so a `p45` failure is a question about the machine first: check `active=` and `key=` in the log before suspecting the code |
| `artifact` | The thing a user actually runs: launched from the mounted read-only image with a settings directory that did not exist, reporting the version its file name claims, ending cleanly, leaving no Dock tile and no instance |
| `regression` | Phase 82's accepted numbers, still its numbers: `sweep.py show`'s pinned totals, both report generators, and its `evidence` step — run by Phase 82's own script, because that script is the only statement of what that evidence set is |
| `handover` | Both documents exist, carry every block the generator promises, and none of the blocks is empty; `docs/PHASE_LOG.md`'s progress line carries the count its own tables give (asked of `docs.py log`, never written down here) and keeps its Phase 83 row and entry; and the log and the handover agree about what the next phase is — 87 since 2026-12-11 |
| `evidence` | The golden set is complete (`plugin-api.tsv`, `mapping.tsv`, `release.tsv`, `suite.tsv`) and no kept log is empty |
| `clean` | The user is untouched: the Dock holds what it held when the run **started** (a delta, not a fixed count — see below), their settings tree and `session.xml` byte-identical, no instance of the port left running. The tree is snapshotted **inside** the step — a first version diffed against a file written after the step loop, which compared the tree with the *previous run's* state and so could both invent and forgive damage |

## What it found while it was being written

Five claims — four in the existing documents, one in the audit's own classifier — did not
survive being measured, and all five were plausible, which is the problem with claims
written by people who were there. A sixth finding arrived after the run was accepted, and
it was not a claim at all but a gate measuring the wrong thing:

- **`PLATFORM_MAPPING.md` line 58 said the updater's publisher gate uses
  `SecStaticCode`.** It does not: the port's `checkModule` is the reference's Debug
  behaviour with the Release arm compiled out under `NDEBUG`, and no Security
  framework call exists in `Sources/`. The row now says which arm is live and why the
  other cannot be exercised on an ad-hoc-signed host.
- **Line 33 said the docking messages were answered by the router,** citing
  `NppCommandDispatcher.mm:16459` — a comment. The dispatcher has no `case` for any of
  the four `NPPM_DMM*` messages; the panels reach the docking manager by direct calls.
  The row now says the mechanism is ported and the messages are not served, which is
  what a plugin author needs to know.
- **The audit's own 70-vs-49** (above).
- **The audit's `deprecated` rule said seven where the reference has six.** It tested
  whether the word `DEPRECATED` appeared in a message's description, and
  `NPPM_ADDTOOLBARICON_FORDARKMODE`'s description contains it while describing *another*
  message ("Use …FORDARKMODE instead obsolete `NPPM_ADDTOOLBARICON` (DEPRECATED)"). The
  migration target was therefore counted as deprecated and dropped out of the gap list.
  The rule now matches the name's `_DEPRECATED` suffix or a marker on that message's own
  signature, and the split is 6 deprecated / 56 to implement. Nothing was arithmetically
  wrong — the rows summed to 118 either way; what exposed it was that the surface is
  counted twice, by what the dispatcher does and by why, and the two disagreed.
- **The release notes' first draft told a user to run the suite from the DMG.** The
  Release bundle cannot: `#if DEBUG`. That is now stated as a limitation, with the
  command that does work and the citation for why.
- **And a sixth, after the run was accepted: a gate that measured the user's
  applications instead of the port.** `clean` asserted the Dock held 23 items. It held 23
  at the accepted run and 24 an hour later, because the user opened Xcode — so the step
  failed a run that had touched nothing of theirs. The Dock's contents are a property of
  which of *their* applications are open; the only thing the port can be asked about is
  whether the count moved while it ran, which is how `phase73`, `77`, `78`, `81` and `82`
  already measure it. `clean` now does the same and prints the accepted number as a
  witness. The general shape is worth keeping: a baseline that is really a snapshot of a
  Tuesday is a gate that goes red for reasons nobody can act on, and gates like that get
  ignored, which is worse than not having them.

The pattern is the one Phase 82 reported, from the other direction: *the least tested
code is the code that runs when something is wrong* — and the least tested prose is the
prose that describes something going wrong.

## Files

| File | What it is |
|---|---|
| `audit.py` | the two ledgers: the plugin-facing message surface, and `PLATFORM_MAPPING.md`'s mechanism rows, with their golden tables and their gates |
| `release.py` | the artifact manifest, the signing and architecture facts as the bundle reports them, and the six generated blocks |
| `run.sh` | the eleven steps above |
| `golden/plugin-api.tsv` | every published `NPPM_*`, whether the port defines it, whether the dispatcher serves it, and the verdict for the ones it does not |
| `golden/mapping.tsv` | every ledger row that is not simply done, with the ledger's own reason — the source of the handover's open-issues table |
| `golden/release.tsv` | the artifacts of record: bytes and full SHA-256 |
| `golden/suite.tsv` | the suite totals, and the bundle that reported them |
