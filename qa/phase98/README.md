# Phase 98 — a port has two version numbers, and each has one home

The owner's request of 2026-12-15:

> re-compile a new production release, build a new .dmg file with that production,
> then create a new release on github … we are submitting port v1.0.0

**"port v1.0.0" is two facts in three words, and the port had been saying only one
of them.** The application reported `8.9.9.1` — the release of the Windows program
this code was ported *from* — so the About dialog, the bundle, the artifact file
names and the GitHub tag all carried a number that described somebody else's
release. A reader comparing the download with the dialog saw `8.9.9.1` against a tag
of `1.0.0` and could not tell which of the two was broken.

The fix was not to replace one number with the other. Both are true, and they answer
different questions:

| Axis | Its one home | Answers |
|---|---|---|
| **upstream** | `NppCore/src/NppCore.cpp`'s `version()` | which release of the Windows program this code was ported from |
| **port** | `NppCore/include/NppProductName.h`'s `NppPortVersion` | which release of *this repository* a person downloaded |

Neither number is written in this file. `python3 qa/phase98/version.py axes` prints
what both say right now, and this README naming them would make it a second home for
two numbers whose whole rule is that they have one home each.

The upstream axis is what plugins ask about: `NPPM_GETNPPVERSION` answers it in the
reference's own `X.YYY` notation, derived from the four digits by the reference's own
rule, because a plugin gating on that notation is asking about the code that was
ported. Bumping it to advertise
the port's release would tell a plugin it was running against a build of Notepad++
that has never existed. The port axis is what a person acts on: the bundle's two
version fields, both artifact file names, the mounted volume's name, the release
ledger and the GitHub tag.

**Both appear in the About dialog and the Debug Info line**, which
`NppCore::versionString()` builds from `portVersion()` plus `version()` plus the
seam's name:

```
Textoryx v<port> (port of Notepad++ <upstream>)
```

Neither number is a literal anywhere but its own home. That is what makes a rebase
(upstream moves) and a release cut (this project moves) two different edits, which is
the entire reason there are two numbers; it is also why this harness spends most of
its effort on *derived* values rather than on the values themselves.

`docs/PACKAGING.md`, "Two versions, because a port has two things to say", is the
rule. This folder is where the rule is checked.

## The steps

| Step | What it proves |
|---|---|
| `plan` | `run.sh`'s `ALL_STEPS` and this table are the same list — the convention every harness in `qa/` keeps. |
| `axes` | `golden/axes.tsv` names every consumer of a version number and which axis owns it: the bundle's `CFBundleVersion` and `CFBundleShortVersionString`, both artifact file names, the mounted volume's name, the release ledger's rows, the reference's counterpart column in `docs/PACKAGING.md`, and the number `NPPM_GETNPPVERSION` answers. Each is read from the live tree and the live build and compared with the axis that owns it. The table pins **which consumers are watched**, so re-recording it cannot bless a rename: the assertion is always `consumer == its axis`. |
| `panel` | The string the standard About panel actually **draws**. AppKit composes that line as `Version <application version> (<build version>)` from the two bundle fields, and this product carries the port's release in both, so left alone the panel reads `Version 1.0.0 (1.0.0)` — the owner's screenshot of 2026-12-15. The seam (`NPP_QA_PHASE98`, `AppDelegate._qa98Act`) opens the panel through the same road the Help menu's row takes, reads the text fields back out of the live window, and closes it again; the harness compares that with the line `version.py panel-line` derives from the two homes. **This step exists because the first fix was a no-op that looked correct**: the options were passed to `orderFrontStandardAboutPanel:`, which takes a *sender* — it compiled, ran, and changed nothing. A gate that read the source would have called that a fix. |
| `drift` | The breaking test. Move the port's number to `9.9.9` and require `qa/phase81/pkg.py plan` **and** `qa/phase83/release.py reference` to fail; bump the upstream block's last field and require the reference gate to fail *and* the plugin-facing notation to follow the block, which is what proves the notations are derived rather than typed. Then restore both files byte-for-byte and require both gates green again. A version check that has never failed is not a version check. **Both edits are found in the source by shape, not by name** — the first version of this step searched for the current release number and so broke the day v1.0.1 replaced v1.0.0, which is the clearest possible demonstration that a gate must not know the number it is checking. |

```sh
zsh qa/phase98/run.sh            # all four
zsh qa/phase98/run.sh panel      # just the About panel (needs a Debug build)
zsh qa/phase98/run.sh drift      # just the breaking test
python3 qa/phase98/version.py axes --write     # after adding a consumer
```

## Who watches what, and why that is a test

`qa/phase81/pkg.py plan` has no idea what the reference's `resource.h` says, so it
does **not** fail when the upstream number moves — and `drift` asserts that as
deliberately as it asserts the failures. The gate that watches the upstream axis is
`qa/phase83/release.py reference`, because that is the one that reads the reference.
Splitting the checks along the axis each one can actually see is what stopped the old
single check from being a wall: it demanded "the artifacts are named what the
reference releases", which made the port's number impossible to express at all.

The launch line is not re-checked here. It is pinned as data by
`qa/phase97/golden/identity.tsv` (`version-line`, kind `both`) and matched against a
real launch by `qa/phase81`'s `run` step, which greps the mounted image's own launch
for both numbers.

## What this phase changed

| File | Change |
|---|---|
| `NppCore/include/NppProductName.h` | `NppPortVersion` / `NppPortVersionUtf8` — the port's own release, with the reason both numbers must be shown. |
| `NppCore/include/NppCore.h`, `NppCore/src/NppCore.cpp` | `portVersion()`; `versionString()` now names both axes; `version()` untouched, because the plugin-facing notations derive from it. |
| `Sources/App/Info.plist` | both version fields carry the port's release. |
| `qa/phase81/pkg.py` | the version identity split into two axes, each checked against the source that owns it; the docs generator's counterpart column uses the **upstream** version, because that column names the reference's file. |
| `qa/phase83/release.py` | `reference` split the same way; `upstream_version()` and `port_version()` read the two homes; `manifest` now regenerates the two document blocks that quote the ledger, because a rebuilt image moves the digests and the recorder was leaving the documents describing a build that was no longer on disk. |
| `qa/phase81/run.sh`, `qa/phase91/run.sh`, `qa/phase92/run.sh` | the launch-line patterns, which matched the old single-number shape and would have stopped matching silently. |
| `docs/PACKAGING.md`, `docs/BUILD.md`, `docs/PLATFORM_MAPPING.md`, `docs/RELEASE_NOTES.md`, `qa/phase81/README.md`, `qa/phase92/README.md` | the prose that said one version. |
