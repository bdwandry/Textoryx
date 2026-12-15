# Phase 81 — Packaging: a signed `.app`, a DMG, a portable zip

Phases 0–80 built an application and proved what it does. Phase 81 makes it the
thing a user **downloads**. That sounds like a build step and it is not: it is a
different kind of claim, because an artifact is not source. "The bundle carries
what the installer lays down", "the seal is real", "the entitlement is why plugins
load", "the app runs from a read-only image" — none of those can be read out of a
`.cpp` file. They are asked of the artifact, from outside, with tools that are not
this project's.

Windows packages an application with three files:

| Windows | What it does |
|---|---|
| `installer/packageAll.bat` | assembles the package folders, zips them, runs the installer builds, renames, signs |
| `installer/nppSetup.nsi` + `nsisInclude/*.nsh` | the installer: components, registry, uninstaller, and the **file list** |
| `installer/sign-installers.bat` | `signtool sign /fd SHA256 /tr …` on every artifact |

macOS has no installer and no `signtool`. A Mac application *is* its directory;
installing it is moving it. In exchange, macOS adds three things the reference has
no counterpart for: the signature is a **seal** over every byte of the bundle, the
**hardened runtime** switches capabilities off unless the bundle asks, and
**notarization** is Apple's opinion of the download, checked at first launch. Most
of this phase is what those three do to behaviour the reference takes for granted.

```
tools/package.py                the tool: plan · stage · sign · verify · dmg · zip · notarize · report · all
Resources/Textoryx.entitlements  what the bundle asks the operating system for, each key with a reason
Resources/userDefineLangs/      the two preinstalled Markdown UDLs, verbatim from the reference
Resources/LICENSE, *_example.xml  the installer's data files, verbatim
qa/phase81/
  run.sh            the harness: 12 steps, sandboxed, witnessed (~15 min; `suite` and
                    `baseline` are full editor suites and dominate the clock)
  pkg.py            the gate: 3 modes — plan, bundle, docs
  README.md         this file
docs/PACKAGING.md   the documentation, with 4 generated tables
```

## The oracles are not the source

Every number in the harness comes from a tool the port does not control:

| claim | asked of | the tool |
|---|---|---|
| the artifact names follow the reference | `installer/nppSetup.nsi:42-46` and `packageAll.bat` | `qa/phase81/pkg.py plan` |
| the version is one fact | `NppCore/src/NppCore.cpp`, the built `Info.plist`, the file names | `pkg.py plan` |
| the bundle ships what the installer lays down | the `SetOutPath`/`File` pairs of `nppSetup.nsi` and `nsisInclude/*.nsh` | `pkg.py bundle` |
| the seal holds | the staged bundle | `codesign --verify --strict` |
| the seal means something | two tampered copies | the same, expecting failure |
| the entitlement is needed | two signings of one bundle | the port's own loader, launched |
| the image is read-only | the mounted volume | `touch`, answered by the system |
| the app runs from the image | the mounted volume | the port's own instance receiver |
| the zip preserved the signature | the unpacked bundle | `codesign --verify --strict` |
| the architecture is one slice | the built executable | `lipo -archs` |

## Two versions, and the four notations of one of them

`NppCore::version()` returns `{8, 9, 9, 1}` — the **upstream** release this code was
ported from — and nothing else is written down. The reference keeps one version in
its `VERSIONINFO` resource and spells it four ways (`resource.h:20-30`); the port
derives the same four from the same four numbers, including the internal notation's
odd rule (`8, 9, 9, 1` → `8.991`, because the reference's own comment says "if
VERSION_DIGITALVALUE == 4, 7, 1, 0, then X = 4, Y = 71"). `pkg.py plan` re-derives
the notations in Python and fails if the version block's own notations disagree.

A port then has a second number to carry, and Phase 98 split the axes: the bundle
and the artifact file names carry **this project's** release (`NppPortVersion`,
`1.0.0`), while the upstream number stays what plugins are told. `pkg.py plan`
checks each axis against the source that owns it, so neither number can be renamed
by editing the other. `docs/PACKAGING.md`, "Two versions, because a port has two
things to say", is the rule; this section only records what the gate reads. Before
Phase 81 the bundle said `1.0` while the app reported `8.991`; between Phase 81 and
Phase 98 both sides agreed on the *upstream* number, which was the same kind of
mistake seen from the other side.

| | value | read from |
|---|---|---|
| artifact | `textoryx.1.0.0.Installer.arm64.dmg`, `textoryx.1.0.0.portable.arm64.zip` | the port's release |
| `CFBundleVersion` / `CFBundleShortVersionString` | `1.0.0` / `1.0.0` | the port's release |
| the version line | `Textoryx v1.0.0 (port of Notepad++ 8.9.9.1)` | both |
| `NPPM_GETNPPVERSION` | `8.991` | the upstream release |

## The install map: 26 destinations, 12 in the bundle, 14 Tier-4

`_nppPath` is `Contents/Resources`, so the bundle *is* the install directory and
every file the Windows installer puts beside `notepad++.exe` has a claim in the
bundle. `pkg.py bundle` parses the `SetOutPath`/`File` pairs out of the
reference's own installer scripts and requires a row for each of the 26
destinations — and a row for something the installer no longer writes is a failure
too. Then each `shipped` row is checked against the built bundle:

* in the bundle: `LICENSE`, `langs.model.xml`, `stylers.model.xml`,
  `notepad++.exe` → `Contents/MacOS/Textoryx`, `autoCompletion/` (34),
  `functionList/` (48), `themes/` (22), `localization/`, the two `_example.xml`,
  and the two preinstalled Markdown UDLs.
* Tier-4, each with a reason: the three bundled plugin DLLs, `nppPluginList.dll`,
  the five `updater/` files, the two `contextMenu/` files, `change.log`,
  `readme.txt`, and `doLocalConf.xml`.

**The one gap, stated rather than hidden**: the reference's *installer* copies the
preinstalled Markdown UDL into the user's `userDefineLangs` directory, so a fresh
Windows install has one user-defined language. The port ships the two files inside
the bundle and does not seed the user's directory, so a fresh launch has an empty
UDL list. Seeding is the small half; the large half is that it changes the Language
menu's dynamic tail, which `qa/phase78`'s golden table cannot see. It needs its own
adjudicated phase, and it is written in `docs/PACKAGING.md`, in the phase log, and
in `pkg.py`'s output.

## The seal, and the three behaviours it costs

`codesign` hashes the executable and every resource into a `CodeDirectory`. The
harness proves the seal is real by **breaking it** in exactly the two ways a user
would:

| tampered bundle | `codesign --verify --strict` |
|---|---|
| an untouched copy (the control) | passes |
| one line appended to `Contents/Resources/langs.model.xml` | fails |
| a new `Contents/Resources/asNotepad.xml` | fails |

That third row is the phase's central fact. Three of the reference's behaviours are
"put a file next to the exe", and an installed bundle cannot have a file added to
it — not "should not", cannot: the seal breaks and the app does not launch.

| marker | the reference | the port |
|---|---|---|
| `asNotepad.xml` | install directory | install directory **or** settings directory |
| `disableNppAutoUpdate.xml` | install directory | install directory **or** settings directory |
| `doLocalConf.xml` | install directory | **Tier-4** — its whole meaning is "settings live beside the exe" |

The reading rule was kept, not moved: the install directory is still tried first,
so a build tree and a portable `.app` behave exactly as before. `run.sh`'s
`markers` step measures the consequence instead of asserting it: with the marker in
the settings directory a second launch keeps its own window; without it the same
second launch hands its file to the first instance and exits.

## The entitlement that is not optional

Two keys, and the gate fails if either loses its reason:

| entitlement | why |
|---|---|
| `com.apple.security.cs.disable-library-validation` | the plugin ABI |
| `com.apple.security.get-task-allow` = `false` | a distributed bundle is not debuggable, and cannot be notarized if it is |

The first is load-bearing and `run.sh` proves it by signing one staged bundle twice
and launching both with the example plugin installed:

| arm | library validation | the launch |
|---|---|---|
| with the entitlements file | off | 42 log lines, `NppPluginsManager: 1 plugin(s) loaded …`, the receiver is listening |
| resigned without them | on | 4 log lines, no window, no receiver, no plugin, and the system's own `sandbox_extension_issue_file_to_process failed … Operation not permitted` |

The prediction was a plugin-load error in the log. The measurement is worse than
that: with library validation on and no entitlement, the **application** does not
start. So the key is not a convenience for plugin authors, it is the difference
between a working app and one that never opens — which is also why the build tree
is deliberately left unhardened (`qa/phase*` harnesses launch the build product,
whose plugin bundles are unsigned, and the Debug bundle is a launcher for its own
`@rpath` dylib).

## What the harness measures

```
plan bundle docs sign seal dmg run zip markers plugins suite baseline
```

| step | what it can say no to |
|---|---|
| `plan` | an artifact name that does not follow `npp.<ver>.<kind>.<arch>`; a bundle version that is not `NppCore::version()`; an entitlement with no recorded reason |
| `bundle` | a wrong `Info.plist` identity; a document-type table that is not defExtArray's 76 + `.npp`; an install-map row with no destination, or a destination with no row |
| `docs` | a byte of drift in the four generated tables |
| `sign` | a missing artifact, a missing `runtime` flag, a signature whose entitlements differ from the file, `get-task-allow` not false |
| `seal` | a tampered bundle that still verifies |
| `dmg` | a writable volume, a missing root entry, an app that does not verify inside the image |
| `run` | a launch from the image that never reaches its receiver, or reports a version that is not the bundle's |
| `zip` | an unpacked bundle that fails verification or whose `CDHash` moved |
| `markers` | a marker in the settings directory that changes nothing |
| `plugins` | a plugin that loads without the entitlement, or fails with it |
| `suite` | 199 / 159 / 3460 not holding in the staged, hardened, entitled bundle |
| `baseline` | 199 / 159 / 3460 not holding in the build tree |

`spctl --assess` is run and reported, never trusted blindly: on a machine with
"allow apps from anywhere" set, it answers *accepted* for everything and puts
`override=security disabled` in its reason, and the tool calls that inconclusive.
A build machine with assessment disabled cannot tell a good signature from a bad
one; the seal, the flags and the entitlements are the checks that mean something
there.

## Notarization is not faked

`notarize` refuses to run without a real identity and an explicit `--notarize`, and
says what is missing. The reference has no counterpart: `signtool` is a local
operation against a certificate, and nobody inspects the binary. Apple does, over
the network, and the artifact set here is ad-hoc-signed unless `NPP_SIGN_IDENTITY`
names a `Developer ID Application:` identity. The order the tool implements is
sign → zip → submit → staple → rebuild the DMG, because stapling after the image is
built would change the bundle and invalidate the image.

## What is deliberately not here

* **No MSI, no minimalist package, no uninstaller.** A `.app` is installed by
  moving it, so there is nothing for an installer database to install; a bundle's
  resources are sealed, so it cannot be shipped half-empty; and an uninstaller
  exists because Windows keeps registry keys and a Start-Menu group.
* **No x86_64 slice.** AGENTS.md fixes the port to Apple Silicon, and the second
  slice is not a build flag: `ARCHS="arm64 x86_64"` fails at the first
  Objective-C++ translation unit, because the SDK's `BOOL` is `signed char` on
  x86_64 and `bool` on arm64 while `NppPluginInterface.h:34` typedefs it as `bool`
  (measured 2026-12-10). Reconciling that is a plugin-ABI audit, which is a phase.
* **No sandbox.** The reference's behaviour depends on not having one: registry
  file associations, writing into the install directory, the Run menu, shell
  handoffs, and a settings tree outside any container.
* **No new in-app suite checks.** Twelve files across `qa/phase75`–`qa/phase80`
  pin 3460 and 3559; packaging behaviour is proven here instead, so the totals
  stay what every earlier harness expects.

## Run it

```
cd /Users/bwandrych/Desktop/notepad-plus-plus-macos
python3 tools/package.py all
python3 qa/phase81/pkg.py plan && python3 qa/phase81/pkg.py bundle
zsh qa/phase81/run.sh
```

The harness refuses to start while an instance of the port is running, detaches the
image and kills what it launched on the way out, and witnesses the user's Dock,
settings tree and `session.xml` before and after: a run that moves any of them
fails whatever the checks said.
