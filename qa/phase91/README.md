# Phase 91 — the launch console says nothing but the port's own lines

## The report

> "When I launch Xcode and run build the app I get all of these warnings and
> errors when the application launches. **These should not exist.**"
> — user report, 2026-12-13, with the console pasted: about 250 lines.

Four families were in it:

| records | the line |
|---|---|
| ~120 (222 in the unified log) | `CoreUI: -[CUICatalog initWithName:fromBundle:error:] unable to find a bundle 'NSBundle </…/build/Products/Release/Textoryx.app> (loaded)' with identifier 'org.textoryx.macos'` |
| 2 | `Wait cursor is invalid.` / `Reverse arrow cursor is invalid.` |
| 36 | `NSEventModifierFlagFunction specified to -setKeyEquivalentModifierMask: for item <NSMenuItem: … Exit, ke='Command-F4', action: nppInvoke:>, but is only supported for system-provided menu items; will not be used` (18 distinct items, each written twice) |
| 6-12 + 1 | `Unable to get remoteObjectProxy … com.apple.linkd.autoShortcut`, `Error registering app with AppIntents framework`, and `Unable to obtain a task name port right for pid 174` — the AppIntents count grows while the instance stays up, linkd retries |

## Why no harness ever saw them

The CoreUI and AppIntents records are **os_log-only**: they never reach stderr.
Every harness so far read stderr, saw the port's own three lines, and reported a
clean launch. Xcode's console subscribes to the debugged process's os_log
stream, so the user saw all of them and `qa/` never could. Measuring this
needed `/usr/bin/log stream` filtered to the instance's pid — and note that a
terminal run of the *same bundle* prints nothing, which is what made the report
look unreproducible at first.

## The three causes that were ours

**1. The bundle had no asset catalog.** AppKit resolves a bundle's named art
through CoreUI, and `+[CUICatalog defaultUICatalogForBundle:]` opens the
bundle's `Assets` catalog — `Contents/Resources/Assets.car`. There was none, so
every open failed and logged two records (`E` and `F`), six to seven per
distinct name. The port names its art through `+[NSImage imageNamed:]`: the
toolbar's ~40 buttons (`NppToolbarView.mm:182-200`, `:775`), the tab bar, the
docking captions (`NppDockingContainerView.mm:191`), the panel toolbars, the
Find glyph — and dark-mode resolution asks for `<name>-dark` and `<name>-light`
before the base name (`NppDarkModeSupport.mm:177-198`), so it names misses
deliberately, hundreds of times per launch. 222 records per boot.

A control app proved the mechanism: one `imageNamed:` in a bundle with no
catalog logged 7 records, and the same lookup in a bundle **with** a catalog
logged none — including a lookup of a name the catalog does not contain, which
still falls back to `Contents/Resources` exactly as before.

Fix: `Resources/Assets.xcassets` (`tools/make_app_icon_catalog.py`), the seven
icon sizes `AppIcon.icns` already carries, unpacked by `iconutil` — no
re-drawing, no resampling. It also completes what the build already asks for:
XcodeGen emits `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon` for the app
target, naming a catalog that did not exist. actool compiles it warning-free and
its partial plist writes `CFBundleIconFile=AppIcon` (what the Info.plist
already said) plus `CFBundleIconName=AppIcon`.

**2. Two cursors the code asks for were never shipped.**
`+[ScintillaView initialize]` (`Vendor/scintilla/cocoa/ScintillaView.mm:1250-1271`)
does

```objc
NSString *path = [bundle pathForResource:@"mac_cursor_busy" ofType:@"tiff" inDirectory:nil];
NSImage *image = [[NSImage alloc] initWithContentsOfFile:path];
if (image) { waitCursor = [[NSCursor alloc] initWithImage:image hotSpot:NSMakePoint(2, 2)]; }
else       { NSLog(@"Wait cursor is invalid."); waitCursor = [NSCursor arrowCursor]; }
```

Phase 71 vendored the art as PNGs into the **ScintillaLib** target's resources
phase — a static library, so its resources never reach the app bundle, and the
code asks for a TIFF, so even the right name in the wrong form would not have
been found. `Vendor/` is never edited, so the fix ships what the code asks for:
`Resources/mac_cursor_busy.tiff` and `Resources/mac_cursor_flipped.tiff`
(`tools/convert_scintilla_cursors.py`).

This was not only noise. Both branches end in `[NSCursor arrowCursor]`, so
`SCI_SETCURSOR`'s wait and reverse-arrow shapes (`ScintillaView.mm:55-66`) drew
an arrow. The conversion takes the vendor `@2x` bitmap and tags it 144 dpi:
`NSImage` then sizes it to the 32 pt the code's hot spots — `(2, 2)` and
`(15, 2)` — are written against, and it is 1:1 on a Retina display instead of
upscaled. The harness proves the pixels are the vendor's, byte for byte.

**3. The menu was asked for a modifier it cannot hold.** The accelerator
table's F-key rows carry `NSEventModifierFlagFunction` (`NppCommandDispatcher.mm`
`kAccels`), which is right for dispatch and wrong for a menu item:
`-setKeyEquivalentModifierMask:` honours that bit only on items AppKit owns, and
for ours it logs and drops it. The port already documented the outcome —
*"AppKit normalizes `keyEquivalentModifierMask` to 0 for function-key characters
(Function is implicit in the U+F70B char)"* (`docs/PLATFORM_MAPPING.md`, Phase
11) — it just kept asking. `menuItemKeyMask()` strips the bit at the three
places an accelerator reaches an `NSMenuItem`, and the dispatch side keeps it.
18 distinct items warned, 36 records, because the same item is written twice
(the main menu and the menu-bar popup).

## What is documented rather than fixed

* **AppIntents / `com.apple.linkd.autoShortcut` (12 records).** linkd's own
  record names the reason: `Failed to generate bundleIdentity: -Unable to get
  teamId from org.textoryx.macos`, then `Rejecting invalid client due to
  requiresValidatedBundle`. The app is ad-hoc signed (`CODE_SIGN_IDENTITY "-"`,
  `TeamIdentifier: not set`), so the Shortcuts daemon refuses the registration
  AppKit attempts for every regular app. A 60-line control app — no menu, no
  intents, ad-hoc signed — gets the same records; a copy in `/Applications`
  gets them too. The fix is a signing identity with a team, not code, and
  `qa/phase81` is the harness that owns the signing variants. This harness
  reports the count instead of asserting it.
* **`Unable to obtain a task name port right for pid 174` (1 record).** pid 174
  is WindowServer, the record comes from `[com.apple.BaseBoard:Common]`, and it
  appears in both directions — WindowServer logs the mirror image about our
  pid, and `com.apple.SafariPlatformSupport.Helper` logs the same line in the
  same second. Not the port's to fix.
* **`ApplePersistenceIgnoreState: Existing state will not be touched…`** is
  informational, and it is a preference in the app's own defaults domain
  (`ApplePersistenceIgnoreState => true`), not a code path: the port restores
  sessions through `session.xml` the way Windows does, not through AppKit state
  restoration. Removing the preference would silence the line and turn
  restoration on, which is a behaviour change this phase does not make.
* **`p21: applicationWillTerminate`** is the port's own seam marker, and it is a
  *shutdown* line: `applicationWillTerminate:` (Phase 21's guarded fallback save,
  the reference's `NppBigSwitch.cpp:3030-3036`) logs it on every graceful quit.
  The console step sees it only because a step must end its instance, and it
  ends it with SIGTERM — the reference's `ENDSESSION` road (Phase 71). Nothing in
  the user's paste is a shutdown line, so this phase leaves it; the harness
  allows it by name and says why. It is a leftover `pNN:` trace in a product
  path rather than a self-test path, so it is worth a phase of its own: no
  harness greps for it (`qa/` matched nothing), so removing it is a one-line
  change with no consumer — but it is Phase 21's seam, not Phase 91's report.

## How this harness was validated

A harness that measures "zero records" passes for the wrong reason as easily as
the right one, so the control was run: `menuItemKeyMask()` was made to return the
mask unchanged, the Debug bundle rebuilt, the Release bundle set aside so only
Debug was measured, and `run.sh console` run against it. It reported

```
FAIL: noise-keymask-debug = 36, expected 0
FAIL: stderr-unexpected-debug = 37, expected 0
```

and exited 1 — so the pid attribution, the stream filter and the stderr
comparison all do see the noise, and the green run means the fix, not a blind
measurement. The same run settled a question the `console` step depends on:
`NPP_QA_NO_DOCK=1` (which keeps the user's Dock out of it) does **not** suppress
the family — the menu bar is built either way. Restoring the one line and
rebuilding both configurations returned the step to green.

The control also caught a bug in the harness itself: the allowlist is compiled by
zsh's regex engine, and the port's own banner contains a literal `C++`, which
that engine rejects as `repetition-operator operand invalid`. The banner was
being counted as unexpected noise. Escaped, the four lines the port prints match.

## Measured

| | before | after |
|---|---|---|
| CoreUI records (os_log) | 222 | **0** |
| cursor records | 2 | **0** |
| menu key-equivalent records (stderr) | 36 | **0** |
| stderr lines at launch | 42 — 36 menu records + 2 cursor lines + 4 the port's own | **4** — the version banner, the plugin manager, the instance socket, the persistence note — plus the `p21:` seam marker when the instance is ended with SIGTERM |
| self-test totals | 199 / 159 / 3457 | **199 / 159 / 3457** |

Both configurations, measured the same way: the Debug bundle and the Release
bundle Xcode runs.

## The steps

* `console` — boots each bundle in a sandbox and reads **both** its stderr and
  its own os_log stream (`/usr/bin/log stream` filtered by pid). Asserts none
  of the three fixed families appears, and that every stderr line matches a
  pattern the port prints on purpose. A fix that tidied only stderr would fail
  here, which is the point.
* `art` — `Assets.car` is a catalog `assetutil` reads and carries the 10
  `icon_` renditions; the two cursors are in the bundle root, are the vendor's
  `@2x` pixels exactly, and are 64 px tagged 144 dpi. And the bundle's two icon
  artifacts are one artifact: the ten files the catalog is built from are the ten
  tiles `AppIcon.icns` carries, byte for byte, and the `.icns` in the bundle is the
  one in the tree. (`Assets.car` cannot be read back out — `assetutil --extract` does
  not exist on this macOS — so the claim is proven at its source instead, and the
  Info.plist still carries both `CFBundleIconFile` and `CFBundleIconName`.)

  Ten, not the seven this step pinned when Phase 91 wrote it. Seven was the
  Windows `.ico`'s ceiling — it stops at 256 px, so there were no 512/1024 tiles to
  name — and Phase 97 replaced the art with the owner's 1170 px master, from which
  the full macOS set exists. What the step proves is not *which* art is in the
  bundle (that is the icon generators' and `qa/phase97`'s business, and a number
  here would only have to move again); it proves that the icon Finder shows and the
  icon the Dock shows are the same pixels, not two renderings of one design.
* `suite` — 199 / 159 / 3460 pinned. Phase 91 strips a bit a menu cannot hold;
  the F-key rows still carry their `U+F70x` chord and the dispatch table keeps
  the bit, so the totals must not move.

Run `./run.sh` from the port root after `xcodebuild` for both configurations.
