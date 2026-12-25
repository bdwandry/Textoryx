# Packaging

Phase 81. How the port becomes the things a user downloads: a signed `.app`, a
disk image, and a portable zip — and what changes, in the reference's behaviour,
because of it.

The Windows counterpart of this whole document is three files:

| Windows | What it does | Here |
|---|---|---|
| `PowerEditor/installer/packageAll.bat` | builds, assembles the package folders, zips them, runs the installer builds, renames the artifacts, signs them | `tools/package.py` |
| `PowerEditor/installer/nppSetup.nsi` (+ `nsisInclude/*.nsh`) | the installer: components, registry, uninstaller, file list | the `.app` directory itself plus the DMG |
| `PowerEditor/installer/sign-installers.bat` | `signtool sign /fd SHA256 /tr … /p7 /as` on every artifact | `codesign` with an identity |

Everything below is either the macOS form of one of those, or a behaviour the
reader should know the port can no longer have.

## The short version

```
python3 tools/package.py all          # stage, sign, verify, dmg, zip, report
python3 tools/package.py plan         # what it would do, nothing else
python3 qa/phase81/run.sh             # the gate
```

A Release build of the app target runs that same recipe as its last build phase, so
the artifacts cannot drift behind the program you just built; `NPP_QA_NO_PACKAGE=1`
suppresses it for a scripted build, and a Debug build never packages. Everything below
describes the steps either way, because the hook calls the same tool.

Artifacts land in `build/pkg/<version>/`. Set `NPP_SIGN_IDENTITY` to a
`Developer ID Application: …` identity to get a distributable bundle; without it
the bundle is signed ad-hoc, which means "this machine only".

## Two versions, because a port has two things to say

Windows keeps its version in one place — `notepad++.exe`'s `VERSIONINFO`
resource — and everything reads it from there: Explorer's properties sheet, the
About dialog, the installer's file list, and the plugin index's compatibility
arithmetic, which the reference performs on the file version of the exe it found
(`PluginsManager.cpp:345-348`, `pluginsAdmin.cpp:895-899`).

The reference spells that one number four ways (`PowerEditor/src/resource.h:20-30`):

| Notation | Value | Where it is used |
|---|---|---|
| `NOTEPAD_PLUS_VERSION` | `Notepad++ v8.9.9.1` | the About dialog's Debug Info, first line (`AboutDlg.cpp:272`) |
| `VERSION_INTERNAL_VALUE` | `8.991` | `NPPM_GETNPPVERSION`, the plugin index's gate |
| `VERSION_PRODUCT_VALUE` | `8.9.9.1` | the file-version resource, the package name |
| `VERSION_DIGITALVALUE` | `8, 9, 9, 1` | the four fields the other three are made of |

The port has the same single source for all four: `NppCore::version()` returns the
four numbers, and the three strings are derived from them by the rules the
reference writes above its own defines — including the rule for the internal
notation ("should be X.Y : ie. if VERSION_DIGITALVALUE == 4, 7, 1, 0, then X = 4,
Y = 71"), which is why 8, 9, 9, 1 is `8.991` and not `8.9910`.

**A port then has to answer a question the reference never asks: which product is
this number about?** So there are two numbers, on two axes, and conflating them is
a real error in either direction:

| Axis | Value | Lives in | Answers |
|---|---|---|---|
| **upstream** | `8.9.9.1` | `NppCore::version()` (the four digits) | which release of the Windows program this code was ported from |
| **port** | `1.0.2` | `NppProductName.h`'s `NppPortVersion` | which release of *this repository* a person downloaded |

The upstream number is the one plugins and compatibility questions use.
`NPPM_GETNPPVERSION` still answers `8.991`, because a plugin gating on `8.991` is
asking about the code that was ported, and telling it otherwise would advertise a
build of Notepad++ that has never existed. The port number is the one a person
acts on: it is what the bundle declares, what the artifact files are named after,
what the mounted volume is called and what the GitHub release is tagged.

Both appear in the About dialog and the Debug Info line, which
`NppCore::versionString()` builds from `portVersion()` plus `version()` plus
`NppProductName` — so it reads **`Textoryx v1.0.2 (port of Notepad++ 8.9.9.1)`**.
Neither number is a literal, which is what keeps a rebase (upstream moves) and a
release cut (this project moves) from being the same edit. Showing only the
upstream number was the old behaviour, and it meant a reader comparing the About
dialog with the release they had downloaded saw `8.9.9.1` against a tag of `1.0.0`
and could not tell which of the two was broken.

The bundle has exactly two version fields and both carry the **port's** version:

| Info.plist key | Value | Why that form |
|---|---|---|
| `CFBundleShortVersionString` | `1.0.2` | the user-visible version; macOS takes at most three integers, and the port's number fits |
| `CFBundleVersion` | `1.0.2` | the field the artifacts and the mounted volume are named after, the counterpart of the reference naming its own `npp.8.9.9.1.Installer.x64.exe` |

`qa/phase81/pkg.py plan` reads the four numbers out of `NppCore/src/NppCore.cpp`,
derives the notations itself, and fails if the built bundle, the artifact file
names, or the Debug Info dialog's version line disagree. `qa/phase83/release.py
reference` checks each axis against the source that owns it: the reference's
`VERSION_PRODUCT_VALUE` against `NppCore::version()`, and the artifact names
against `NppPortVersion`. Before Phase 81 the bundle said `1.0` while the
application reported `8.991` — the disagreement a user finds in Finder; before the
port began numbering its own releases, both sides agreed on the *upstream* number,
which was the same kind of mistake seen from the other side.

## What a release consists of

<!-- BEGIN GENERATED: artifacts -->
<!-- generated by qa/phase81/pkg.py artifacts — do not edit this block; run `python3 qa/phase81/pkg.py docs --write` -->
| Artifact | Kind | The reference's counterpart |
|---|---|---|
| `textoryx.1.2.0.Installer.arm64.dmg` | Installer | `npp.8.9.9.1.Installer.x64.exe` |
| `textoryx.1.2.0.portable.arm64.zip` | portable | `npp.8.9.9.1.portable.x64.zip` |

| Not shipped | Why not |
|---|---|
| `msi` | no installer database on macOS — a `.app` is installed by moving it, so there is nothing for an MSI to install |
| `minimalist` | the reference's minimalist package is the portable package minus the optional folders; a bundle cannot be partially shipped — its resources are sealed |
| `uninstaller` | the uninstaller exists because Windows keeps registry entries and a Start-Menu group; deleting the bundle and the settings folder is the whole uninstall here |

Identity of this run: the port's own release **1.2.0** (short `1.2.0`, bundle id `org.textoryx.macos`), ported from the upstream release **8.9.9.1**, architecture **arm64**, signing identity **-** (ad-hoc: it runs where it was built, and Gatekeeper will not accept it elsewhere), hardened runtime **on**, volume name `Textoryx 1.2.0`. `tools/package.py plan --json` is the source of this table, so the document and the tool cannot disagree about what a release consists of.
<!-- END GENERATED: artifacts -->

The reference's four artifact kinds answer four different questions, and two of
them have no macOS form. An **installer** exists because Windows installs are
stateful: the NSIS script writes registry keys, a Start-Menu group, an uninstaller
entry, and offers per-component selection. A Mac application is a directory, and
installing it is moving it; there is nothing for an installer to do, so the DMG
does the whole job. A **minimalist** package exists because the reference's
optional folders (localization, autocompletion, themes) are files sitting beside
the exe, and a user may want none of them. A bundle's resources are hashed by its
code signature, so "ship me half of them" is not a thing a bundle can be.

## The install map

The bundle is the install directory. `_nppPath` is `Contents/Resources` — the
Phase-35 mapping that `langs.model.xml`, `themes/`, `localization/` and
`autoCompletion/` already resolve through — so every file the Windows installer
puts next to `notepad++.exe` has a counterpart claim in the bundle, and every one
of those claims is checked.

<!-- BEGIN GENERATED: installmap -->
<!-- generated by qa/phase81/pkg.py installmap — do not edit this block; run `python3 qa/phase81/pkg.py docs --write` -->
| Where the Windows installer puts it | The port's home | Status | Why |
|---|---|---|---|
| `$INSTDIR\LICENSE` | Contents/Resources/LICENSE, plus a copy at the DMG's root where Finder shows it | ✅ in the bundle | `mainSectionFuncs.nsh:92` writes `<INSTDIR>\LICENSE`; the bundle is the install directory, and a GPL-3.0 app must ship its license where a user can find it |
| `$INSTDIR\autoCompletion\` | Contents/Resources/autoCompletion/ (34 files) | ✅ in the bundle | Phase 40: `AutoCompletion::setLanguage` opens `<nppPath>/autoCompletion/<api>.xml`, the reference's `<INSTDIR>\autoCompletion` |
| `$INSTDIR\change.log` | not shipped | Tier-4 | the Windows changelog: it describes Windows releases of the reference, and the port's history is docs/PHASE_LOG.md, which qa/phase80 checks against the code |
| `$INSTDIR\contextMenu\NppShell.dll` | not shipped | Tier-4 | an in-process shell extension has no macOS counterpart (Phase 70); the verb is a Services entry in Info.plist, which installs no file |
| `$INSTDIR\contextMenu\NppShell.msix` | not shipped | Tier-4 | the Windows 11 sparse package of the same extension, and `NppShell` was deleted upstream in `2bcc32cb9` anyway |
| `$INSTDIR\doLocalConf.xml` | not shipped | Tier-4 | the installer writes it when the user chooses "not using %APPDATA%", and its presence switches the app to install-directory settings (Parameters.cpp:1329-1330). A signed bundle cannot hold a file the user adds afterwards, so the port's settings directory is always the writable one — the same reason `asNotepad.xml` needed a second home |
| `$INSTDIR\functionList\` | Contents/Resources/functionList/ (48 files) | ✅ in the bundle | Phase 41: the parser definitions the Function List reads |
| `$INSTDIR\langs.model.xml` | Contents/Resources/langs.model.xml | ✅ in the bundle | Phase 35: the read-only template `loadLangsXml` copies to the user's `langs.xml`, the same bootstrap the reference does with CopyFile (Parameters.cpp:1427) |
| `$INSTDIR\localization\` | Contents/Resources/localization/ (95 files) | ✅ in the bundle | Phase 61 shipped one bottle; Phase 105 ships the full set — 94 packs copied verbatim from the reference installer's nativeLang plus the generated english.xml, and the boot scan adds every pack its 96-entry name table knows |
| `$INSTDIR\notepad++.exe` | Contents/MacOS/Textoryx | ✅ in the bundle | the executable; `_nppPath` is Contents/Resources, the Phase-35 mapping that every file beside the exe resolves through |
| `$INSTDIR\plugins\Config\nppPluginList.dll` | not shipped | Tier-4 | the plugin catalogue the reference ships as a DLL resource of JSON; the port reads the same catalogue as JSON over the network (Phase 65), so there is no file to install |
| `$INSTDIR\plugins\NppConverter\NppConverter.dll` | not shipped | Tier-4 | a Windows binary, as mimeTools |
| `$INSTDIR\plugins\NppExport\NppExport.dll` | not shipped | Tier-4 | a Windows binary, as mimeTools |
| `$INSTDIR\plugins\mimeTools\mimeTools.dll` | not shipped | Tier-4 | a Windows binary; the port ships no plugins of its own and the plugin root is the user's directory (docs/PLUGIN_DEVELOPMENT.md) |
| `$INSTDIR\readme.txt` | not shipped | Tier-4 | the Windows readme (how to build, the Windows shortcut list); the port's equivalent is README.md and docs/USER_GUIDE.md |
| `$INSTDIR\stylers.model.xml` | Contents/Resources/stylers.model.xml | ✅ in the bundle | Phase 37, the same bootstrap (Parameters.cpp:1520) |
| `$INSTDIR\themes\` | Contents/Resources/themes/ (22 files) | ✅ in the bundle | Phase 38: the theme scan reads the bundle's themes directory |
| `$INSTDIR\updater\GUP.exe` | not shipped | Tier-4 | the reference's Windows helper binary — a PE image cannot sit in a Mach-O bundle. Phase 103 ended the other half of this row's story: the port implements the helper itself and ships its own native build as `Contents/Resources/updater/gup` (the bundle check pins the directory's membership), so what is Tier-4 here is the reference's file, not the mechanism. Its translations go to `$PLUGINSDIR`, not to the install directory, so they are not even an installed file |
| `$INSTDIR\updater\LICENSE` | not shipped | Tier-4 | the helper's license |
| `$INSTDIR\updater\README.md` | not shipped | Tier-4 | the helper's readme |
| `$INSTDIR\updater\gup.xml` | Contents/Resources/updater/gup.xml | ✅ in the bundle | Phase 103: the helper's own configuration — the port's counterpart of the file wingup lays beside gup.exe (wingup/src/ConfigFiles/gup.xml, the <GUPInput> document). The Windows install fills four slots in <install>\updater\ (gup.exe, gup.xml, nativeLang.xml, gupOptions.xml); the bundle carries the two this port has — gup and this file — and the file's own header records the two roads it does not (the helper speaks English alone; the proxy document is the IDM_CONFUPDATERPROXY road) |
| `$INSTDIR\updater\updater.ico` | not shipped | Tier-4 | the helper's icon |
| `$UPDATE_PATH\tabContextMenu_example.xml` | Contents/Resources/, plus a copy at the DMG's root | ✅ in the bundle | `mainSectionFuncs.nsh:80-82` copies it into the user's directory with `SetOverwrite off`, so the user's edit survives an upgrade; the port ships it beside the app instead, because a signed bundle cannot be written into after the fact — the user copies it out |
| `$UPDATE_PATH\toolbarButtonsConf_example.xml` | Contents/Resources/, plus a copy at the DMG's root | ✅ in the bundle | the same example mechanism as the tab-context menu |
| `$UPDATE_PATH\userDefineLangs\markdown._preinstalled.udl.xml` | Contents/Resources/userDefineLangs/ | ✅ in the bundle | shipped as data, not seeded: the reference's *installer* puts it in the user's userDefineLangs directory, where the UDL loader then reads it. The port ships the file inside the bundle and leaves the user's directory alone — see the gap note below |
| `$UPDATE_PATH\userDefineLangs\markdown._preinstalled_DM.udl.xml` | Contents/Resources/userDefineLangs/ | ✅ in the bundle | the dark-mode twin of the preinstalled Markdown UDL |

`$INSTDIR` is the install directory and `$UPDATE_PATH` is the user's directory — `%APPDATA%\Notepad++` (`mainSectionFuncs.nsh:59`), unless the user chose `doLocalConf.xml`, when it is the install directory again (`mainSectionFuncs.nsh:35`). **13 of the 26 destinations the Windows installer writes are in the bundle; 13 are Tier-4 with a reason.** Every row is a row in the reference's own installer: `qa/phase81/pkg.py` reads the `SetOutPath`/`File` pairs out of `nppSetup.nsi` and `nsisInclude/*.nsh`, and the gate fails in both directions — a destination the installer writes and the table has no row for, a row whose destination the installer no longer writes, and a `shipped` row whose file the built bundle does not contain.

**The one gap.** The reference's installer puts the preinstalled Markdown UDL into the user's `userDefineLangs` folder, so a fresh Windows install has one user-defined language. The port ships the two files inside the bundle but does not copy them into the user's folder, so a fresh launch has an empty UDL list. The seeding itself is the small half — the reference's own app never writes there, its installer does, and the port has no installer. The large half is that seeding changes the Language menu's dynamic tail, which is the one part of the menu `qa/phase78`'s golden table cannot see, so it needs its own adjudicated phase rather than a packaging phase that quietly changes a menu.
<!-- END GENERATED: installmap -->

## Signing

Windows signs a file. `signtool` puts a signature inside the PE, the installer
checks nothing else, and the file can be edited afterwards as long as nobody
looks. macOS signs a seal: `codesign` hashes the executable and every resource in
the bundle into a `CodeDirectory`, and a bundle whose contents do not match its
own seal does not launch at all — not "launches with a warning", does not start.

That single difference is where most of this phase's behaviour comes from.

```
codesign --force --sign "<identity>" \
         --entitlements Resources/Textoryx.entitlements \
         --options runtime --timestamp \
         build/pkg/<ver>/stage/Textoryx.app
```

| Flag | What it does | The reference's counterpart |
|---|---|---|
| `--sign <identity>` | a certificate from the keychain | `signtool sign /n <name>` (`sign-installers.bat`) |
| `--sign -` | an ad-hoc signature: no certificate, no identity | none — Windows has no "unsigned but valid" state |
| `--options runtime` | the hardened runtime, a list of capabilities turned off | none; Windows has no per-app capability set |
| `--entitlements` | which of those capabilities to turn back on | none |
| `--timestamp` | a secure timestamp, so the signature outlives the certificate | `signtool /tr <tsa-url>` |
| `--verify --strict` | check the seal, the resources, the plist, the permissions | `signtool verify /pa /v` |

`tools/package.py` never signs in place: it `ditto`s the build product into
`build/pkg/<version>/stage/` first, so a running instance of the app and a
packaging run cannot make each other's measurements wrong.

### Three tiers, and which one is real

| Tier | Identity | What it proves |
|---|---|---|
| Ad-hoc | `-` | the seal is intact and the entitlements are the ones asked for. Runs on the machine that built it. Gatekeeper rejects it everywhere else, and there is no notarizing it |
| Developer ID | `Developer ID Application: …` | a distributable bundle: notarizable, and Gatekeeper accepts it after the ticket |
| Mac App Store | a provisioning profile, plus a sandbox | not this project's shape: the sandbox is the one thing the reference's behaviour cannot survive (see the entitlements) |

The default is ad-hoc, and `tools/package.py` says so out loud rather than
letting a green run imply a distributable artifact. `spctl --assess -t install`
is run as part of `verify`, and one trap is worth recording: if Gatekeeper has
been turned off globally on the build machine (the "allow apps from anywhere"
setting), `spctl` answers *accepted* for everything and writes
`override=security disabled` in its reason. The tool checks for that string and
calls the verdict inconclusive. A machine with assessment disabled cannot tell a
good signature from a bad one, and a script that pretended otherwise would be
reporting a green light that means nothing.

## Entitlements

<!-- BEGIN GENERATED: entitlements -->
<!-- generated by qa/phase81/pkg.py entitlements — do not edit this block; run `python3 qa/phase81/pkg.py docs --write` -->
| Entitlement | Value | Why it is here |
|---|---|---|
| `com.apple.security.cs.disable-library-validation` | `true` | The plugin ABI. The reference loads any DLL in the plugins folder with no publisher check (PluginsManager.cpp:141-172); the hardened runtime's library validation would refuse every image that is not signed by the same team as the host, and the port ships no plugins of its own, so with validation on the plugin subsystem would load nothing at all. Measured: qa/phase81's `plugins` step. |
| `com.apple.security.get-task-allow` | `false` | Off. A distributed bundle must not be attachable by a debugger; a bundle that carries this key cannot be notarized. The reference draws the same Debug/Release line in its own code (verifySignedfile.cpp:33-40). |

**Not asked for, and that is deliberate:** `com.apple.security.app-sandbox` — the reference is unsandboxed and its behaviour depends on it: registry file associations, writing into the install directory, the Run menu, shell handoffs. `doLocalConf.xml`'s mode is Tier-4 for the same reason; `com.apple.security.network.client` — sandbox-only key; the updater's download-URL query is unrestricted for an unsandboxed app, as the reference's is; `com.apple.security.cs.allow-jit` — no JIT, no generated code: Scintilla, Boost.Regex and the ported core are ordinary compiled code; `com.apple.security.cs.allow-dyld-environment-variables` — nothing in the port sets a DYLD_ variable.
<!-- END GENERATED: entitlements -->

The one key that changes behaviour is
`com.apple.security.cs.disable-library-validation`, and `qa/phase81`'s `plugins`
step measures it instead of asserting it: the same staged bundle is signed twice,
once with the file and once without, the example plugin is installed into both,
and the two launches are compared.

| Bundle | Library validation | What the launch does |
|---|---|---|
| with the entitlements file | off | 42 log lines, `NppPluginsManager: 1 plugin(s) loaded from …/plugins`, the instance receiver is listening |
| without it | on | 4 log lines and no more: no window, no receiver, no plugin, and the system adds `sandbox_extension_issue_file_to_process failed for …/Textoryx.app: 1 (Operation not permitted)` |

The second row is the interesting one, and it is not what a prediction would
guess. The expectation was a plugin-load error in the log — `dlopen` returns NULL,
the loader logs a refusal, the app carries on without plugins. What happens
instead is that the launch never gets that far: with the hardened runtime's
library validation in force and no entitlement to relax it, the process stops
after its first handful of lines, the system prints the sandbox-extension
failure above, and there is no window, no `NppInstance` receiver and no plugin.
Measured on this machine on 2026-12-10, and the harness asserts the load-bearing
half of it — the plugin line and the receiver line are present in one arm and
absent in the other — while printing the system's own words rather than pinning
them, because that string is the OS's, not the project's.

So the entitlement is not a convenience: without it the plugin subsystem is not
merely broken, the *application* does not start.

The build tree is deliberately left unhardened (`ENABLE_HARDENED_RUNTIME: NO` in
`project.yml`, ad-hoc signing by Xcode). The reason is measured: every `qa/phase*`
harness launches the build product, whose plugin bundles are unsigned, and the
hardened runtime's library validation refuses them. The hardened runtime is a
property of the *artifact*, and the artifact is what `tools/package.py` builds and
`qa/phase81` tests.

A second reason lived here until Phase 92: the Debug bundle's executable was a
launcher for `Textoryx.debug.dylib` (Xcode's previews/incremental mode), and the
hardened runtime sealed the rpath so a staged Debug bundle died with
`Library not loaded: @rpath/Textoryx.debug.dylib`. `ENABLE_DEBUG_DYLIB: NO`
removed that dylib — `Contents/MacOS` holds one Mach-O now — so the only reason
the build tree stays unhardened is the one above.

## Two kinds of user directory

The reference has two writable places and one read-only one:

| Windows | Content | Port |
|---|---|---|
| `%APPDATA%\Notepad++` (or the install directory with `doLocalConf.xml`) | `config.xml`, `langs.xml`, `session.xml`, `plugins\`, `userDefineLangs\`, the two `_example.xml` copies | `~/Library/Application Support/Textoryx` |
| `%APPDATA%\Notepad++\plugins\<name>\` | a plugin's own state | same, under the settings directory |
| the install directory | the exe, the model XMLs, the themes, the updater, the bundled plugins | `Contents/Resources` — **read-only and sealed** |

The third row is the one that costs behaviour, and the port pays it in three
specific places.

**Files a signed bundle cannot carry.** Anything the reference expects the user to
put next to the exe cannot work from a bundle, because adding a file to
`Contents/Resources` invalidates the seal and Gatekeeper then refuses the app
outright. Three things in the reference are that kind of file:

| Marker | Reference | Port |
|---|---|---|
| `asNotepad.xml` | read from the install directory (`Parameters.cpp:393-395`) to switch to the "Notepad-style" single-buffer mode | read from the install directory **or** the settings directory (`nppUserMarkerExists`, `Parameters.cpp`) |
| `disableNppAutoUpdate.xml` | read from the install directory (`Parameters.cpp:1933-1941`) to switch the update check off | same two homes |
| `doLocalConf.xml` | read from the install directory (`Parameters.cpp:1329-1330`) to keep settings there instead of `%APPDATA%` | **Tier-4** — the whole point of the file is "settings live next to the exe", and a sealed bundle has no such place |

The first two are the port's only deviation from the reference's *reading rule*,
and the rule was kept rather than moved: the install directory is still tried
**first**, so a build tree or a portable `.app` that does have the file behaves
exactly as it did before, and the settings directory is only a second place a
user who installed the app can actually put a file. The comment in
`Parameters.cpp` that used to say "only from there … the user settings folder is
not consulted" was wrong for a packaged app and has been replaced with the rule
that is actually implemented.

**The preinstalled Markdown UDL** is the installer's, not the application's: the
reference's app never writes `userDefineLangs/`, its installer copies the two
files there. The port ships the files inside the bundle and does not seed the
user's directory, because seeding changes the Language menu's dynamic tail — the
one part of that menu `qa/phase78`'s golden table cannot see — and that deserves
its own adjudicated phase rather than a packaging phase that quietly edits a menu.
The gap is in the install map above, in `docs/PHASE_LOG.md`, and in
`qa/phase81`'s output, so it cannot be missed.

**The two `_example.xml` files** are the reference's "copy me and edit me"
mechanism: the installer puts them in the user's directory with `SetOverwrite off`
(`mainSectionFuncs.nsh:80-82`), so the user's edited copy survives an upgrade. The
port ships them in `Contents/Resources` and at the DMG's root. The user copies one
out rather than having it copied in, which loses nothing except the automatic copy.

## The disk image

```
/Volumes/Textoryx 8.9.9/
    Textoryx.app
    Applications -> /Applications
    LICENSE
    tabContextMenu_example.xml
    toolbarButtonsConf_example.xml
```

`hdiutil create -format UDZO` produces a compressed, **read-only** image — and the
read-only part is load-bearing, because it is the proof that the application never
needs to write inside itself. `qa/phase81`'s `run` step mounts the image, launches
the app from the mounted volume with a settings directory that has never existed,
and requires the launch to reach the point where a window and an instance socket
exist. Everything the app writes goes to `~/Library/Application Support/Textoryx`
or to `-settingsDir=`, exactly as the reference writes to `%APPDATA%\Notepad++`.

The `Applications` symlink is resolved by Finder at the moment the user
double-clicks it, which is why the copy works from a read-only volume. The
license and the two examples sit beside the app because inside the bundle nobody
would find them.

## The portable zip

`npp.<ver>.portable.arm64.zip` is the counterpart of `npp.<ver>.portable.x64.zip`:
the same app, unzipped and run from wherever the user put it, with no installer
and no Launch Services registration. It is also the format Apple's notarization
service accepts for a signed bundle, so it is built first and submitted first.

It is packed with `ditto -c -k --sequesterRsrc --keepParent`, not with `zip`.
`qa/phase81`'s `zip` step unzips the artifact and runs `codesign --verify --strict`
on the *extracted* bundle, because that is the bug this step exists to catch: an
archive that does not preserve permission bits and symlinks produces a bundle that
verifies before it is packed and fails after it is unpacked.

## First launch

| Situation | What happens |
|---|---|
| built here, run here (ad-hoc) | runs; the quarantine bit is not set on files this machine made |
| downloaded, Developer ID + notarized ticket | runs; Gatekeeper checks the ticket, finds no reason to complain |
| downloaded, Developer ID, no ticket | the first launch is refused; right-click ▸ Open overrides it once |
| downloaded, ad-hoc or unsigned | refused, and the override does not help: the seal is not the problem, the identity is |
| downloaded, then a resource is edited | does not launch at all: `codesign` fails, and the system log says the code signature is invalid |

The quarantine bit is a property of the file, not of the packaging: `ditto` and
the DMG do not add it, a browser does. `qa/phase81` does not test these rows — a
harness cannot download its own artifact from a server it does not have, and
`xattr -w com.apple.quarantine …` on a locally built bundle tests the *system's*
policy, not this project's. `spctl --assess`, which the tool does run, is the part
that can be checked honestly on a local machine.

## Architecture

<!-- BEGIN GENERATED: arch -->
<!-- generated by qa/phase81/pkg.py arch — do not edit this block; run `python3 qa/phase81/pkg.py docs --write` -->
| Reference (Windows) | Port (macOS) |
|---|---|
| `npp.<ver>.Installer.exe` (x86) | no counterpart: macOS ran no 32-bit code after Catalina, so there is no 32-bit user to build for |
| `npp.<ver>.Installer.x64.exe` | no slice yet — see the note below |
| `npp.<ver>.Installer.arm64.exe` | `npp.<ver>.Installer.arm64.dmg` — the port's one architecture (AGENTS.md rule 4: macOS 15 Sequoia, Apple Silicon) |

The built bundle's executable is **arm64** (`lipo -archs`). The reference builds three packages because Windows still runs 32-bit code; the port builds one because AGENTS.md fixes it to Apple Silicon, and a second slice is a porting phase, not a build flag: asking `xcodebuild` for `arm64 x86_64` fails at the first Objective-C++ translation unit, because the SDK's `BOOL` is `signed char` on x86_64 and `bool` on arm64, and the port's own `NppPluginInterface.h:34` typedefs it as `bool` — measured on 2026-12-10. Making the two agree means auditing the plugin ABI, which is exactly the kind of change that needs its own phase and its own measurements.

The three rows are the three `OutFile` lines of `nppSetup.nsi:42-46` (``Installer.exe`, `Installer.arm64.exe`, `Installer.x64.exe``), and `qa/phase81/pkg.py` fails if the reference adds or removes one.
<!-- END GENERATED: arch -->

## Notarization

Notarization is Apple's opinion of the artifact, obtained over the network: the
zip is submitted with `xcrun notarytool submit`, Apple scans it, and the
`Notarization Ticket` is stapled to the bundle with `xcrun stapler`. The reference
has no counterpart at all — `signtool` is a local operation against a
certificate, and nobody at Microsoft inspects the binary — which is why this step
is the one `tools/package.py` refuses to fake. `notarize` requires both a real
identity and `--notarize`, and says what is missing when it is run without them.

The submission order matters and is the one the tool implements: sign → zip →
submit → staple → rebuild the DMG. Stapling after the DMG is built would put the
ticket inside the bundle and invalidate the image's checksum.

## What `qa/phase81` proves

| Step | Claim |
|---|---|
| `plan` | the artifact set and names follow the reference's stem, and the version in the file name is the version in the code |
| `bundle` | the bundle's identity, its document types and Services verb, and all 26 install-map destinations in both directions |
| `docs` | the four generated tables in this file agree with the data they are generated from |
| `sign` | `tools/package.py all`, then the seal verifies, the hardened-runtime flag is set, and the entitlements the signature grants are exactly the file's, with `get-task-allow=false` |
| `seal` | the same claim turned inside out: an untouched copy verifies, and two tampered ones — a byte appended to a sealed resource, and a new `asNotepad.xml` added to `Contents/Resources` — fail it |
| `dmg` | the image mounts, is read-only by the system's own answer, and carries the app, the shortcut, the license and the two examples; the app inside still verifies |
| `run` | the app launches from the mounted read-only volume with a settings directory that has never existed, and reaches its instance receiver |
| `zip` | the extracted bundle still verifies, and its `CDHash` is the staged one's |
| `markers` | `asNotepad.xml` in the settings directory is read: with it a second launch keeps its own window, without it the same launch hands its file to the first instance and exits |
| `plugins` | the entitlement is load-bearing: the plugin loads with it, and without it the launch never reaches a window |
| `suite` | the staged, hardened, entitled bundle runs the editor suite: 199 / 159 / 3460. Three test-plugin fixtures are placed beside it first — the suite dlopens them from the app's parent directory, and a package ships no fixtures, exactly as the reference's package ships no `bin\` build output |
| `baseline` | the build tree's suite, no corpus: 199 / 159 / 3460, the numbers every earlier harness pins — the proof that packaging changed no behaviour |

Run it with `zsh qa/phase81/run.sh`. It refuses to start while an instance of the
port is running, and it unmounts the image and kills what it launched on the way
out.

## Changing this phase

- `tools/package.py` is the tool; `Resources/Textoryx.entitlements` is the request;
  `qa/phase81/pkg.py` is the gate; this file is the documentation.
- Adding an entitlement means adding a reason in `pkg.py`'s `ENTITLEMENT_WHY`, and
  the gate fails if either side is missing. An entitlement nobody justified is a
  hole.
- Adding a shipped file means adding an install-map row and, if it is a
  `shipped` row, the file has to be in the built bundle or the gate says so.
- The version is `NppCore::version()` and nothing else. Changing it changes the
  About dialog, the plugin ABI answer, the Info.plist and the artifact names in
  one edit, and `qa/phase81 pkg` fails if any of them did not move.

## After this phase

Phase 83 takes the artifacts this file describes and turns them into a release: the
digests of record (`qa/phase83/golden/release.tsv`), the provenance check that the DMG
and the portable zip carry the *same* 448 files and the same executable, and
[`RELEASE_NOTES.md`](RELEASE_NOTES.md), whose signing row is read out of `codesign`
rather than remembered — so the ad-hoc identity, the hardened-runtime flag and the fact
that Gatekeeper only accepts the bundle because this machine's assessment is switched off
are all stated as measured. [`HANDOVER.md`](HANDOVER.md) carries what a new maintainer
needs, including what a Developer ID changes and what it does not.
