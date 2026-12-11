# PHASE_LOG.md — 84-phase pipeline (Phase 0 → Phase 83)

**Current phase: Phase 83 — ✅ COMPLETE (Release polish + handover — the phase whose deliverable is **a claim a stranger can check**, and the only phase in the pipeline whose subject is the project's own prose. Two new documents (`docs/HANDOVER.md`, `docs/RELEASE_NOTES.md`) carry **six generated blocks** and **no typed number at all**: version, artifact sizes, SHA-256s, signing identity, architecture, suite totals, the open-issue list and the plugin-API gap are rewritten from `build/pkg/`, the built bundle, `docs/PLATFORM_MAPPING.md` and the dispatcher's `switch` by `qa/phase83/release.py docs --write`, and `zsh qa/phase83/run.sh` fails if a document and a measurement disagree **in either direction** — a gap that got fixed but is still advertised fails as hard as one that grew in silence. `qa/phase83/audit.py` answers the question eighty-two phases had only ever asserted: **is every piece of the Windows program either ported or replaced by a documented equivalent**, counted from source. The mechanism ledger: **548 rows, 540 ported, 4 partial, 4 with no counterpart, 0 planned** — and `🔜` is retired from the legend, because **ten rows said "planned" about work that had shipped in Phases 6 to 67**. The plugin-facing surface: the reference publishes **118** `NPPM_*` messages (and keeps **114** `NPPM_INTERNAL_*` for itself, out of scope with a reason), of which the port **serves 49**, **recognises 1** that answers nothing, leaves **56** to implement, declines **6** whose parameters are `HWND`s, and skips **6** the reference itself deprecated. That count is the phase's real finding, because the audit's own first draft said **70 served**: it counted a message as answered if the port's source *mentioned* it, and 21 of those mentions were comments describing what the port does instead — so the audit now asks Phase 80's dispatcher parser rather than grep-ing, and the gap is named message by message. Four claims in the existing documents did not survive measurement (`SecStaticCode` where no Security-framework call exists, a docking router "answering" `NPPM_DMM*` at a line that is a comment, the 70-vs-49, and release notes telling a user to run the suite from a Release bundle that compiles it out). `run.sh` is 11 steps: the two artifacts carry **the same 448 files and the same executable digest**, the shipped bundle launches from the read-only image and reports the version its file name claims, the suite runs in the **packaged Debug** bundle at **199 / 159 / 3457** because Release cannot run it at all, and Phase 82's accepted numbers are re-checked by Phase 82's own script rather than a second copy of its list — see `qa/phase83/README.md**)
**Previous phase: Phase 82 — ✅ COMPLETE (Final regression + side-by-side screenshot report — the phase whose deliverable is **measurement, again**: `qa/phase82/sweep.py` runs all fifteen earlier harnesses through nine invocations and re-pins their arithmetic (**199** harnesses / **159** of them shell-or-python / **3457** checks, **3502** with Phase 76's corpus, **3511** with Phase 77's, **3556** with both), keeps every log in `golden/logs/` so a row of the report is a pointer rather than an assertion, and calls a row green only when the exit status is 0 **and** the log holds no `FAIL` line **and** the headline does not say "fail" — two harnesses exit 0 while their headline says `passed`, which is the finding worth keeping: **a return code is not a result**. `qa/phase82/shots.py` re-measures the twenty-one screenshot pairs the earlier phases captured against the running Windows application — not with a pixel diff, which is uninterpretable between two operating systems, but with what the two windows **say** (`tools/nppocr`) plus the geometry that is comparable — re-shoots the eleven states a `NPP_QA_PHASE*` hook reproduces from the current sources, photographs the live reference and the current build in the same minute (11 OK, 6 adjudicated, **0 FAIL**), and composes 21 side-by-side images into `qa/phase82/evidence/`. `qa/phase82/labels.py` joins every caption the port draws through its five dialog helpers to the caption the Windows resources hold at the same rect in dialog units — **all 323 agree** — and that join is the instrument that found the phase's one real delta: `Preferences ▸ Editing 2` drew its outer group box with **no title**, where `preference.rc:166` gives it `Non-Printing Characters`, so at the device row where the reference's capture reads those three words the port's had zero ink. Fixed at `NppPreferenceDialog.mm:3667`, and **not one of the 3,556 suite checks mentioned it**: a visual claim needs a visual instrument, and the caption audit is now a permanent gate rather than a fixed bug. The sweep's first real finding was in the family rather than the port: a bare launch that `qa/phase70` could not see, which rewrote the user's own settings tree and then stole later launches — closed, and the sweep now witnesses the user's tree per harness. The report is `docs/REGRESSION.md`, six generated tables from the golden tables beside it — see `qa/phase82/README.md**)
**Previous phase: Phase 81 — ✅ COMPLETE (Packaging: signed `.app`, entitlements, DMG — the phase whose subject is an **artifact**, not a source file, so every claim is asked of the bundle with tools the port does not own: `tools/package.py` stages the build product, signs it with the hardened runtime and `Resources/Notepad.entitlements`, and produces `npp.8.9.9.1.Installer.arm64.dmg` and `npp.8.9.9.1.portable.arm64.zip` named by the reference's own stem (`nppSetup.nsi:42-46`); the version is ONE fact in four notations, derived from `NppCore::version()` so the bundle, the file name, the About dialog and `NPPM_GETNPPVERSION` cannot disagree (the bundle had been saying 1.0 while the app reported 8.991); the install map is the 26 destinations of the reference's own installer — 12 in the bundle, 14 Tier-4 each with a reason, and one named gap (the preinstalled Markdown UDL is the installer's job, and seeding it moves the Language menu's dynamic tail); the seal is proven by **breaking it** — a byte in a sealed resource and a new `Contents/Resources/asNotepad.xml` both fail verification, which is why `asNotepad.xml` and `disableNppAutoUpdate.xml` gained a second home (`nppUserMarkerExists`, install directory still tried first) and why `doLocalConf.xml` is Tier-4; and `com.apple.security.cs.disable-library-validation` is measured by signing one bundle twice, which says something worse than expected: without it the plugin does not merely fail to load, the **application does not start**. No x86_64 slice — `ARCHS="arm64 x86_64"` fails on the SDK's `BOOL` (measured), which is a plugin-ABI audit, not a flag; no MSI, no minimalist package, no uninstaller, each with its reason. `qa/phase81` 12/12 at 199 / 159 / **3457** in the staged, hardened, entitled bundle and the same in the build tree — see `qa/phase81/README.md**)
**Previous phase: Phase 80 — ✅ COMPLETE (Documentation completion: user guide, plugin dev guide, phase log — the phase whose deliverable is **checkable prose**, because seventy-nine phases had already accumulated eleven statements that were no longer true: a `Finder` class attributed to a source file the reference does not have (it lives in `FindReplaceDlg.cpp`), a `pluginsAdmin.rc` range that ran past the end of a 41-line file, a line number attributed to `NppIO.cpp` that belongs to `NppBigSwitch.cpp`. So `qa/phase80/docs.py` checks three kinds of claim in 13 documents — every link and `#anchor` (`links`), every `file.ext:NN` citation against both checkouts (`cites`, 3,178 of them), and twelve tables re-derived byte for byte from the code that owns the fact (`guide`) — and `gaps`, generated by parsing the dispatcher for `case` groups whose body is only a comment, names the **three commands the port offers and does not implement**, which the menu-row checklist could not see because those rows are at parity. It adds **no suite block**: 199 / 159 / 3457 and 3556 unmoved is what "documentation only" means when it is pinned rather than asserted, and its two comment fixes are written to keep `NppCommandDispatcher.mm`'s line count identical, because 1,500+ citations point at line numbers inside it)**
**Previous phase: Phase 79 — ✅ COMPLETE (Accessibility (VoiceOver) + keyboard navigation — the two questions a sighted person with a mouse never notice, and the reference answers with **no code at all**: `grep` its tree for `IAccessible`/`IRawElementProviderSimple`/`UiaRaiseAutomationEvent` and there is not one hit, because Win32 control classes answer MSAA themselves and `::IsDialogMessageW` (`Notepad_plus_Window.cpp:469`) reads a dialog's Tab order from the `WS_TABSTOP` bits its templates declare. The port implements both and measures them **from outside the process**, because reading back what its own code set is the Phase-76 trap: the oracle is `tools/nppax`, an `AXUIElement` client, reading **55 chrome items** — 16 `AXMenuBarItem`, 32 `AXButton` with `AXPress`, the tab bar's `AXTabGroup`, 6 `AXStaticText` — under the rule that **the accessible name is the string the view draws**, vended as `AXTitle` except for static text, which is where AppKit puts it in `AXValue`; `dump` says **`drawn vs vended: 0 row(s) differ`**, `chrome` says **0 problems**, `tree` pins the 55. The Tab order is joined on the reference's own `.rc` templates, which `rcstops.py` parses with Microsoft's real rules (`WS_TABSTOP`/`NOT WS_TABSTOP` as a tri-state, `NOT WS_VISIBLE`, `NOT WS_DISABLED`, statics that carry `WS_TABSTOP`, `,`-or-`|` continuations, `L"SysListView32"`) and pins at **61 dialogs / 956 controls / 360 tab stops**; one launch reports **20 dialogs, 496 controls, 165 stops** and the join prints **reach=0 missing=0 gap=0** — no control the reference lets you Tab to is unreachable here — with all 65 differing rows at home in `golden/exceptions.tsv` (62 rows: 52 `not-rc-stop`, 6 `order`, 2 `kind`, 2 `extra`) that `stale` keeps honest. The delta in that line is the story: Notepad++'s templates follow the Windows convention that a push button is not a tab stop (Enter activates the default), so the port's order is a **superset**, cited line by line rather than reported as parity. **Five defects fixed**, all invisible to a feature test because the feature worked: every drawn chrome item answered `AXEnabled=false` (AppKit asks `-isAccessibilityEnabled`, `NSAccessibilityProtocols.h:382`; `-isEnabled` alone answers nothing), so VoiceOver refused to press 55 working controls; no dialog had a Tab order (AppKit's default chain visits chrome — **88** key-view edges in the main window); the chain **leaked through `NSTabView`'s internal relay**, so it was the right length and not the loop that was installed; it walked controls on pages nobody had selected (an `NSTabView` **detaches** the page it is not showing — `isHidden=NO`, `window=nil`); and the tab strip was **two** stops, the `NSTabView` plus the `NSTabViewSegmentedControl` inside it. The fix is three predicates plus a closed chain (`NppViewIsOnScreen`, `NppViewIsAppKitOwnView`, `acceptsFirstResponder`/`AXTable`/`AXOutline`, `NppInstallDialogKeyLoop` + `NppDialogKeyLoopIsClosed`, which walks the chain instead of counting links) installed at **30 sites in 19 dialog files**, with the two tab dialogs re-installing on `didSelectTabViewItem:`. Suite **199/159/3457** (**3556** with both corpora: 31 new checks in `_runPhase79SelfTests`, which belong to the **baseline**, so `qa/phase75`…`78`'s pins moved by +31), `qa/phase79` **8/8**, `78` **12/12**, `77` **8/8**, `76` **5/5**, `75` **5/5**, `74` **4/4**, the `73` sweep **8/8**, Debug + Release **0 warnings**, Dock **23**, the user's whole tree and `session.xml` byte-identical — and **zero screenshots**, because an accessibility tree and a dialog template are both data — see the entry)**
**Previous phase: Phase 78 — ✅ COMPLETE (Full-feature checklist regression vs Windows version — the phase that asks the question seventy-seven per-feature phases never could, *is everything the Windows version offers either offered here or written down as a decision*, answered from generated data rather than from what a person remembered: the spine is `IDR_M30_MENU` (`Notepad_plus.rc:443-1372`), the menu the application actually loads — **699 rows**, 90 popups, **581 commands**, 45 separators, **481 distinct command ids** — joined to a **dump of the port's own live menus** (`NPP_QA_P78_MENU_DUMP`, walking `nppMainMenuTree()` through `NppMenuNode`, the four positional Win32 questions `getCmdIdFromMenuEntryItemName` asks a menu), because grepping the port's source would compare the reference's output against the port's input and call that parity. The join is on the **number**, never the macro name (`IDM_LANG_ADA` *is* `IDM_LANG + 42`; a name diff invented 149 gaps that do not exist), and `idmap` is what licenses it: **531 `IDM_*` names identical** + the `IDCMD` block 7/7, digest `9a9134e65de05361…`, range 22..50011 — the numbers `shortcuts.xml`, `contextMenu.xml`, the toolbar and the plugin API all carry. `NppMenuNode` gained a fifth question, `itemMnemonic(pos)`, documented as **not a Win32 question** and existing only so the dump can report the access key: Windows keeps it inside the label (`GetMenuString` → `"Cu&t"`, hence `purgeMenuItemString`) while the port displays the label Windows *displays* and carries the index out-of-band in `NppMenuMnemonics.h` — which validates that table against the resource by a second implementation and making the access key part of what `parity` means, so all **568 rows that reached parity matched their underlined letter** (480 items + 88 popups, the 13 live menu-bar titles and the `＋`/`✕` among them). **568 parity, 4 delta, 0 gap** of 716 rows, and a `gap` **fails the harness**: the checklist is a gate, not a report. `golden/decisions.tsv` holds the four non-parity rows (the two updater rows the reference itself `DeleteMenu`s at menu-init, `Notepad_plus.cpp:572-581`, and the two `▼` rows that differ in mechanism, not behaviour), and `stale` fails an entry whose difference has *gone*, because a decision that outlives its difference is a lie by omission. `shape` is the strongest check: the two row sequences walked together element for element for all 17 menus, excusing only a port row in a **named runtime region** the reference itself fills (each cited to the `InsertMenu` line — `PluginsManager.cpp:626-632`, `lastRecentFileList.cpp:87-135`, `Notepad_plus.cpp:557`/`:568`/`:5973`, which insert with `static_cast<UINT_PTR>(-1)` because they dispatch by *position*) and a resource row a decision covers plus a separator it took with it (exactly what the reference's `DeleteMenu`s do) — with the two rules that keep it from being a rubber stamp: a row is only *runtime* when the resource lists that command in that menu not at all (`IDM_WINDOW_MRU_FIRST` is both the GRAYED placeholder and the list's first id; `IDM_LANG_USER` is the static row while `+ i + 1` are runtime, `:674`), and a separator is only skipped immediately after one of those and only where the other side has none, or a *missing* separator would be waved through. 101 `variant-inactive` rows are the reference's own duplicate `&Language` popup (`Notepad_plus.cpp:280-287` deletes one at boot; the dump's header says which layout is live, and it is the reference's default `Parameters.h:812`), derived rather than typed. The tray popup `IDR_SYSTRAYPOPUP_MENU` is compared as its own spine, 8 rows item for item. The keyboard half compares `winKeyDefs` 369 + `scintKeyDefs` 100 rows row for row — same key, command, Ctrl/Alt/Shift triple, display name, order — because `shortcuts.xml` stores only the changed rows, so the shipped defaults are part of the file format: **470 ids identical** (including the three `IDC_*` the reference keeps in `resource.h`'s `IDCMD` block and the port moved into `menuCmdID.h`), **74 `VK_*` tokens matching Microsoft's published `winuser.h`** — the reference's side cannot be parsed, it takes them from the SDK, and the tool says so instead of implying it compared two files — and the 10 rows whose command no menu has all carry the `specialName` `Parameters.cpp:93` prescribes, `IDM_FILE_RESTORELASTCLOSEDFILE` among them because the reference `InsertMenu`s it at runtime (`lastRecentFileList.cpp:112`), the two halves agreeing about a row neither resource has. **The defect, in the 581:** `Select All In-betw&een {} [] or ()` — the only label where the RC mnemonic marker leaked into the string, so the port drew an `&` where Windows underlines an `e`; fixed, and the suite assertion at `AppDelegate.mm:4582` that had been **pinning the defect** now pins the stripped label plus mnemonic 18. `docs/FEATURE_CHECKLIST.md` is **generated** from the same `join()`/`align()`/`key_stats()` the harness asserts on, and `report` fails if the committed copy differs from what the data says, so no number in it is typed; `shape` also prints which runtime regions were **empty** in the launch, so a vacuous check reads as vacuous. `run.sh` **12/12**, suite **199/159/3525** and **3426** (this phase adds **no** suite block — its checks are the join, which needs a normal launch), `77` **8/8** at 3525/3480 with 12/12 budgets on the rebuilt Release, `76` **5/5**, `75` **5/5**, `74` **4/4**, the `73` sweep **8/8**, Release rebuilt with **0 warnings**, Dock **23**, the user's whole tree and `session.xml` byte-identical — and **zero screenshots**, because both sides of this comparison are data the two applications write about themselves — see the entry)**
**Previous phase: Phase 77 — ✅ COMPLETE (Performance pass: large files, memory, startup — the phase whose real product is **attribution**, because a number without an owner gets "fixed" by changing behaviour the reference defines or by editing `scintilla/`, which AGENTS.md forbids. `hotpaths.py engine` proves the six vendored trees (Scintilla 74 + 11 headers, Lexilla 128 + 29 + 1, Boost regex 4) are **byte-identical** to the reference's own copies, so a cost inside one is Notepad++'s; `hotpaths.py contract` (11 expressions) and `largefile.py contract` (30) compare the two sources after normalizing away the accessor difference (`getNppGUI()._largeFileRestriction` vs the Phase-58 `nppAppDefaults()`), with the two real spelling differences stated in `EXTRA_ALIASES` instead of hidden in a regex: `(x/1024)/1024` vs `x/1024/1024` (integer division is left-associative) and `if (isWrap) command(IDM_VIEW_WRAP)` vs the Tier-2 `deactivateWordWrap()`. `golden/largefile.tsv` (49 rows) is **derived** — the generator READS `isLargeFile = fileSize >= threshold` out of `Buffer.cpp` rather than remembering it, because `>=` and `>` are indistinguishable to a human writing a test at the boundary and the boundary is where a large-file bug lives — and `_runPhase77SelfTests:` runs the port against it on real files, +54 checks gated on `NPP_QA_P77_GOLDEN`: 6 thresholds in bytes (2048/4096 are there because `getRangeDefaultAttribute` returns `long long` and a careless `int` overflows), 5 sizes through `Buffer::isLargeFile()` (1 048 575 / 1 048 576 / 1 048 577 — the operator, tested), `SCI_GETDOCUMENTOPTIONS` really carrying `SC_DOCUMENTOPTION_STYLES_NONE`, wrap actually off (**the block turns wrap on first, or the check proves nothing**), Normal Text kept, all 32 `allow*()` rows, and `NppIO.cpp:1798`: saving a large file writes **no** backup while the same save on a small file writes exactly one. Measured on **Release** (Debug is `-O0` and `perf.py` refuses it; Wine is never timed — a second `notepad++.exe` would steal the user's focus and add windows to their screen, and its numbers are not the authority anyway): init 0.169 s, open work 0.004/0.046/0.176 s for 1/16/64 MB so the loader is **linear** (ratio 3.83), 2 000 000 lines 0.090 s, session restore **1.2 ms per tab**, 12 of 12 budgets hold. Two findings, both inherited rather than ported-in: the same 32 MB costs **2.2×** its size in 32 KB lines but **18.0×** in **one** line (Scintilla's `LineLayout`/`Positions`) and takes 5.2× longer to lay out; and `-export=functionList` on 24 MB with 200 000 functions takes **319 s** because `FunctionParser::isInZones` scans every comment zone for every candidate — the parser is the reference's own code, so the Windows original is equally slow and making the port faster would diverge in a user-visible tree. Both pinned as `kind=documented` (reported, never asserted) instead of chased. The 156 MB idle window is accounted rather than assumed: **47.2 MB private dirty**, of which 32.2 MB is two IOSurface back buffers and ~27 MB the malloc zone; the rest is shared dyld `__TEXT`. `-loadingTime`'s modal box got a transport-only seam (`NPP_QA_P77_LOADING_TIME` logs the identical `nppLoadingTimesText()`), which is also how the matrix reads the four boot phases, and `startup.phases_vs_total_s ≤ 0.01` pins their sum. `run.sh` 8/8 at 199/159/**3525** with both corpora, **3480** with this phase's alone and **3426** with neither, the `qa/phase73` sweep **8/8** at 3426 and `74`/`75`/`76` green, Release rebuilt with 0 warnings, Dock **23**, the user's tree and `session.xml` byte-identical — see the entry)**
**Previous phase: Phase 76 — ✅ COMPLETE (Behaviour parity golden tests for search, encodings, UDL and sessions — the phase that STOPS RE-PINNING: 75 phases asserted values a human typed next to the code under test, which is self-confirming, and this one found a Phase-13 assertion that had pinned a **defect** for 60 phases (`IDM_FORMAT_WIN_1252` greyed, "charsets wait for Phase 19/20") while `NppCommandDispatcher.mm` handled `IDM_FORMAT_ENCODE…KOI8R_CYRILLIC` nowhere and all 46 Encoding ▸ Character sets items were unreachable. Expectations now live in `qa/phase76/golden/` — 20 files whose headers name their authority: an **independent oracle** (Python `codecs` for 33 code pages both ways, Python `xml.etree` for `session.xml`/`.udl.xml`, `SCFIND_*`/`SCE_USER_*` **parsed** from the vendored headers — Scintilla 5 moved `SCFIND_REGEXP` to `0x00200000`, so typing constants yields a corpus that is confidently wrong); **derived-and-cited** (`encodings[]` + `menuCmdID.h` + `.rc`, the session reader/writer, the UDL reader, `convertExtendedToString`, `buildSearchFlags`), so a reference move fails `check` mode; and **plain pins** where vendored Scintilla/pugixml are the authority. `_runPhase76SelfTests:` (`AppDelegate.mm:36863`) merely *reads* that corpus, in six sections A–F, +45 checks, gated wholly on `NPP_QA_P76_GOLDEN`: `run.sh` launches twice and pins **199/159/3471** with it and **199/159/3426** without, so every earlier harness keeps its number. Two real defects — the greyed charset block (implemented verbatim from `NppCommands.cpp:3107-3207`, status-bar part read back out of the **menu's own label** like `GetMenuString`) and `iconvNameForCodepage` pointing 932/874 at `SHIFT-JIS`/`TIS-620`, which are JIS X 0201 and the strict TIS where `0x5C` is YEN SIGN and `0x7E` OVERLINE, while Windows 932/874 are the **Microsoft** tables: a Japanese file with a backslash came out `?`, invisible to any test whose two sides share one wrong table. Three lessons about goldens: pugixml emits `<X />` **with the space**; a golden must describe the model **after the reader** (all 35 attributes, the reader's defaults, `untitleTabRenamed` only when on); and `backupFilePath` is confined to `<userPath>/backup/<basename>`, hence a `{userPath}` placeholder resolved by the app and again by Python from the app's own report. One about harnesses: `NppSelfTest.cpp:1009` opens `english.xml` through a **cwd-relative** path and skips 4 checks when the open fails, so a launch from outside the root printed a green "ALL 195" — `run.sh` now `cd`s and pins all three totals, and `qa/phase73`/`74`/`75` got the same `cd`. 13 DOS pages stay unconvertible (no OEM pages in macOS `iconv`), pinned as `nullptr` and named in the README so the gap is a fact the suite holds. `run.sh` 5/5, `qa/phase73` 8/8, `74`/`75` green, Dock **23**, the user's tree and `session.xml` byte-identical — see the entry)**
**Previous phase: Phase 75 — ✅ COMPLETE (Screenshot-diff harness vs reference app; fix visual deltas — the engine lives in `tools/` because Phases 76-83 compare screens too: `cgwinlist` (window id · pid · owner · bounds), `nppocr` (Vision text recognition, boxes in device px), `nppshot.py` (stdlib PNG geometry, and capture by CGWindow id, which is what lets the harness photograph the user's CrossOver reference without activating, raising or clicking it — and keeps the port from ever needing an activation, i.e. a Dock tile). `qa/phase75/mainwindow.py` compares structure, edge-to-edge distances, named colours and OCR text, and every difference carries the source-level fact that decides whose delta it is: **0 unexplained, 6 adjudicated** (`COLOR_BTNFACE` as Wine renders it ×2, the 96/72 point convention ×2, the Win32 status control's font-derived height, CrossOver's own title bar). The defect, found on the first run: every launch opened the Phase-3 demo C++ where the reference opens `newEmptyDocument()`'s empty "new 1" (`Buffer.cpp:1882`, `Parameters.h:501`) — the demo is a declared QA fixture now (`NppQaDemoDocumentRequested()` / `NPP_QA_DEMO_DOC=1`), and `run.sh` asserts BOTH halves because only the fixture half protects the suite's 3426 checks)**
**Previous phase: Phase 74 — ✅ COMPLETE (Extract & wire all original icons 1:1 — `tools/extract_icons.py` owns the whole 327-file `PowerEditor/src/icons` tree and its `--verify` gate refuses any file that is neither shipped nor explained (328 assets pixel-identical, 316 shipped, 11 named dispositions). The defect it fixed: the port carried **only the light Fluent set**, so a dark toolbar drew the light art's `#212121` glyphs on the dark band — the reference does not tint one bitmap per appearance, it loads a different file (`ToolBar.cpp:502-528` + `Notepad_plus.rc:177-229`), and 0 of 47 regular icons match their twin. Also wired: `IDI_FIND_RESULT_ICON` (replacing the port's only invented glyph, an SF Symbol), `IDI_GET_INFO_FROM_TOOLTIP` on the Find strip, `IDI_ICONABSENT` as ImageList's last resort, and `icons/incrementalBg.bmp`'s `RGB(240,240,240)` band fill. Suite **199 / 159 / 3426**, `qa/phase74` **4/4**, the Phase-73 sweep **8/8**, see the Phase 74 entry at the end of this log)**
**Overall progress: 84 of 84 phases complete (Phases 0-83 inclusive, ≈ 100% — the count is the number of ✅ rows in the tables below. **The pipeline is complete: there is no next phase.** Work from here is maintenance against the same rules, and `docs/HANDOVER.md` is where it starts**)
**Interlude (pre-Phase-20): ✅ light menu chrome — factory Windows scheme, mnemonics, ＋▼✕ shortcuts, drop list (see bottom of this log)**
**Interlude (post-Phase-34): ✅ "27 × new 1 tabs" suite-buffer hygiene fix — tab numbering now increments like Windows (see bottom of this log)**
**Interlude (post-Phase-34): ✅ grey toolbar backgrounds — BMP mask-colour key fix + pressed-nudge braces (see bottom of this log)**
**Pipeline re-grouping (locked 2026-12-01, before Phase 53, user-approved): the remaining 20 Preferences pages need more than the two slots the Phase-52 log sketched, so Preferences now spans Phases 53-58 and everything from the old Phase 56 shifts +3: 53 = Toolbar + Tab Bar pages (+ icon-set apply, Fluent colourisation, vertical/multi-line tab bar, `ToolBar`/`TabBar` chapters) · 54 = Editing 1 + Editing 2 pages · 55 = Dark Mode page + the `NppDarkMode` engine (keeps its number — the page is the engine's UI) · 56 = Default Directory + Recent Files History + File Association + Language + Indentation + Highlighting · 57 = Print + Backup + Auto-Completion + Delimiter · 58 = Searching + Multi-Instance & Date + Performance + Cloud & Link + MISC · then Print & export 56→59, Run/Exec 57→60, Localization 58→61, Plugin system 59-64→62-67, Single-instance 65→68, Command line 66→69, Finder/Services 67→70, Auto-update 68→71, Context-menu XML 69→72, hardening 70→73, Icon set 71→74, and the QA/parity segment 72-77→75-80 (78-83 reserved). Phase 55's dark-mode work is unchanged in content; the Dark Mode page lands with it. Earlier log entries keep the numbers they were written with — this note is the translation table.**

Legend: ✅ complete · ⏳ in progress · ⬜ not started

## Segment A — Foundations

| Phase | Scope | Status |
|---|---|---|
| 0 | Source audit: module inventory, dependencies, feature→phase map (`docs/PORTING_MAP.md`) | ✅ |
| 1 | Xcode project skeleton (`NotepadPlusPlus.xcodeproj`: app + `NppCore` lib targets), builds & launches empty window | ✅ |
| 2 | Vendor Scintilla core + Cocoa frontend; editor view renders text | ✅ |
| 3 | Vendor Lexilla; syntax highlighting proven in test view | ✅ |
| 4 | Port base utilities: `Utf8_16`, `Utf8.h`, `keys.h`, `menuCmdID.h`, common types | ✅ |
| 5 | Docs infra complete + `tools/build_and_screenshot.sh` QA harness | ✅ |

## Segment B — Editor core

| Phase | Scope | Status |
|---|---|---|
| 6 | `NppEditorView` wrapper over ScintillaView: input, undo/redo, selection | ✅ |
| 7 | Port `ScintillaEditView` configuration 1:1 (margins, fold, markers, caret, colors) | ✅ |
| 8 | Port `Buffer` class (encoding, EOL, read-only, backup flags) | ✅ |
| 9 | Port `BufferSet` (create/clone/tab ordering/dirty tracking) | ✅ |
| 10 | Dual view & split (F8 view switch — pipeline's "Ctrl+Tab" is a misnomer; move/clone to other view, zoom sync) | ✅ |

## Segment C — Main window shell

| Phase | Scope | Status |
|---|---|---|
| 11 | Main window + in-window Windows-style menu bar + File menu (1:1 `IDM_` commands) | ✅ |
| 12 | Edit + Search menus | ✅ |
| 13 | View / Language / Settings / Tools / Window / Help menus | ✅ |
| 14 | Toolbar port (standard commands, large/small icons) | ✅ |
| 15 | Tab bar port (dirty dot, close button, drag reorder, tooltip paths) | ✅ |
| 16 | Status bar port (Ln/Col/Sel, OVR/INS, EOL, encoding, charset, zoom, size) | ✅ |
| 17 | Docking framework (dock/float panels, splitters) | ✅ |
| 18 | Retina/DPI font scaling (`dpiManagerV2` port), window layout polish, **custom Windows-style dropdown renderer (pixel-perfect menus — user decision 2026-11-20, see addendum below)** | ✅ |

> **Scope addendum (user decision 2026-11-20 — "Pixel Perfect"):** native `NSMenu` dropdowns stay macOS-styled and cannot be fully restyled, so they do not match the Windows dropdowns. The dropdowns will therefore be **owner-drawn by us** (exactly like Windows' owner-drawn menus): flat dark background, square corners, Windows hover band, Windows check marks/bullets/radio dots, submenu arrows, separators, disabled-item colors and metrics measured from the Windows screenshots ("NppMenuPopupRenderer"), replacing the native popups across the in-window menu bar. Fallback to native popups only while the renderer is in progress. Target: lands with the Segment C chrome phases (latest by Phase 18), pulled forward on request.

## Segment D — Files & encodings

| Phase | Scope | Status |
|---|---|---|
| 19 | File loading + encoding auto-detect (uchardet + EncodingMapper port) | ✅ |
| 20 | File saving: conversions, BOM, EOL, backups, safe save | ✅ (Save As/Save a Copy pulled forward from 23; snapshot 24; UAC elevated save Tier-4 dropped) |
| 21 | Recent files + `Parameters` persistence (config.xml-compatible) | ✅ (`<History>` section only — other `feed*` families 25/30–32/43; WindowsDlg dialog deferred) |
| 22 | External file-change monitoring (FSEvents replaces `ReadDirectoryChanges`) | ✅ (auto-detect sweep + tail-follow monitor; incremental-find re-init 25; plugin notifications 59; prefs UI 43) |
| 23 | Save-all, Close-All family, rename (+ Rename Current Tab), move-to-recycle-bin → Trash | ✅ (the plan's "new-from-template" has no `IDM_` command in the reference — dropped; move-to-other-view lives in the View menu, ported at 10/14; snapshot/backup branches dormant until 24) |
| 24 | Sessions: save/load/snapshot — same `session.xml` format | ✅ (session.xml round trip + corruption fallback, snapshot backups + GCD timer, Load/Save Session panels, quit tail; FileBrowser roots 🔜47, workspace files 🔜47, plugin session messages 🔜59) |

## Segment E — Find/Replace

| Phase | Scope | Status |
|---|---|---|
| 25 | Finder engine port (normal search) + Find dialog 1:1 layout | ✅ |
| 26 | Regex mode (Boost.Regex, same engine) + replace logic | ✅ (`SCI_OWNREGEX` + `BoostRegexLib`, processReplace/processAll/processRange, Replace All in Opened Documents, swap, in-selection) |
| 27 | Mark All, Count, Select All, incremental find, wrap/notify behavior | ✅ (`nppProcessMarkAll`/`ProcessMarkAll_IncSearch` + clear/purge, Mark tab + Mark All/Bookmark/Purge/Copy Marked Text, Count strip, `NppIncrementalSearchBar` band, per-tab matrix + default buttons) |
| 28 | Find in Files (masks, recursion, symlink follow) + result panel | ✅ (FiF tab + `nppGetMatchedFileNames` walker (`*` masks, `!`/`!+` dir-exclusion, recursion, symlink-following `stat`, hidden-dir flag), ProcessFindAll→`NppFinderSink`, `NppSearchResultWindow` docked panel (Lexilla `searchResult` lexer, F4/F7), `NppProgressPanel` modal-session pump, Replace in Files, `FinderConfig` chapter; FindInFinderDlg → 29 ✅; FiP tab → 48) |
| 29 | Find Characters in Range + style-based copy/cut actions | ✅ (`NppFindCharsInRangeDialog` + `nppFindCharInRange` byte scan, `IDM_SEARCH_MARKALLEXT1-5` + `MarkAll` GUIConfig chapter + the EXT-id arithmetic fix, binary Copy/Cut/Paste via `public.data` + `NppBinaryLengthPasteboardType`, `NppFindInFinderDialog` + volatile Finders + `NppFinderGate` "search only in found lines") |

## Segment F — Editing features

| Phase | Scope | Status |
|---|---|---|
| 30 | EOL/case/blank ops, tab↔space, Column mode + Column Editor dialog | ✅ (`doTrim`×4 + `eol2ws` + `removeEmptyLine`×2 + `wsTabConvert`×3 verbatim (EOL trio + case family already real since 12), `NppColumnModeInfos` machinery + `nppGetNbDigits`/`nppVariedFormatNumber2String`, `NppColumnEditorDialog` + `ColumnEditorParam` + `<ColumnEditor>` chapter) |
| 31 | Full `NppCommands` batch (duplicate line, remove lines, insert paste…) | ✅ (the orphaned-stub batch — duplicate/remove-duplicate lines + case family were already real since 12: shell actions Tier-3 (Finder/Terminal.app + pwsh `.command`), `filenameAtCursor` + open-selected-file/folder, locale sort (Tier-3 collation), `undoStreamComment`, Redact, Paste as HTML/RTF, Search on Internet + `searchEngine` chapter, change-history nav, read-only attribute toggle, custom Insert Date/Time (`escapeTimeFormat` → ICU) + `insertDateTime` chapter, `NppWindowsDialog` (full `WindowsDlg`), `NppHashDialogs` ×8 (`md5Dlgs`), `NppDebugInfoDialog` + `NppCmdLineArgsDialog`) |
| 32 | Go-to-line + line copy/paste/goto | ✅ (`NppGoToLineDialog` — full `GoToLineDlg` port: Line/Offset radios, live "You are here"/limit, `wcstoll` read, multibyte + CR/LF `MovePositionOutsideChar` guard, mod-event-mask save/restore, ES_NUMBER filter, `⌘G`/Search-menu/status-bar-dbl-click seams; line copy-paste (`SCI_COPYALLOWLINE`) + go-to-matching-brace already real since 12/13) |
| 33 | Bookmark interactions: margin clicks, fold `marginClick`/`expand`, hide-marker click, Bookmark popup (the plan label's "bookmark panel" does not exist in the reference — the bookmark commands + Mark-tab "Bookmark line" flow were already real since 13/27) | ✅ (`NppNotification.cpp:150-203` dispatch in `editorScintillaNotification:` — active-view switch, folder margin → `marginClick:modifiers:` + `expand:doExpand:force:visLevels:level:` verbatim (`ScintillaEditView.cpp:3086/3125`, the fold-click seam deferred from Phase 7), symbol margin → `hidelineMarkerClicked:` (`:4221`, the Phase-30 hide-mechanism re-show) then bookmark toggle, right-click → `bookmarkPopup` (rc:731-740's 10 MENUITEMs, shared builder with the Search-menu submenu, Tier-3 `NppMenuPopupController`); the notification bridge carries `margin`) |
| 34 | Text direction + colour picker (the plan label's "256-color dialog" does not exist in the reference — the `ColourPicker` module is the swatch + 48-swatch grid popup, and the Mark family was already real since 27/29; `WordStyleDlg` (Style Configurator) stays in 37–38) | ✅ (`NppCommands.cpp:4096-4123` RTL/LTR — `NppGUI._muteSounds` beep gate + `MISC` chapter read, the `Buffer::setRTL` tail (`ScintillaEditView.cpp:4599-4600`) + `activateBuffer:` re-apply (:2408) + session `RTL` attribute round trip; `NppColourPicker` swatch + `NppColourPopup` 48-swatch grid (`WM_DRAWITEM`/hatch verbatim, duplicated `RGB(64,0,64)` pair at 36/37 kept); ChooseColorW → `NSColorPanel` Tier-3; `<GUIConfig name="ColorPickerCustomColors">` read + targeted writer) |

## Segment G — Languages & completion

| Phase | Scope | Status |
|---|---|---|
| 35 | ~~`langs.model.xml` + `LanguageDefinition` parsing (pugixml), user overrides~~ → `langs.model.xml`/`langs.xml` parsing in `NppParameters` (no `LanguageDefinition` class exists) | ✅ |
| 36 | Lexer application per buffer + auto-detection | ✅ (the full `defineDocType` port — per-language lexer switch + keyword pipeline + indicator defaults + `setTabSettings` + fold-margin gate + indent guides + `setWordChars`; auto-detection itself was already real since 18/22 — this phase made it drive real lexers) |
| 37 | `stylers.model.xml` theming engine + global styles | ✅ (the `stylers.xml` chapter — `loadStylersXml` bootstrap + `addDefaultStyles` synthesis + `updateStylesXml` merge + `feedStylerArray` + `writeStyles` round trip; live 93+53-entry tables; the plan label's "theming engine" = the ThemeSwitcher rides 38) |
| 38 | Style Chooser dialog + theme load/save | ✅ (the Style Configurator chapter — `WordStyleDlg` ported as `NppStyleConfigDialog` + the `ThemeSwitcher` scan/switch/import + the shlwapi HLS trio + `DarkMode` config persistence + the live tab/find-status colours; the label's "Style Chooser" is the dialog's `Select theme:` combo — the reference has no separate theme menu) |
| 39 | User Defined Language dialog + UDL engine | ✅ (the full UDL chapter — `UserLangContainer` + `GlobalMappers` + the `userDefineLang.xml`/`userDefineLangs/*.xml` load/write chapters + ext matching + `NppUserDefineDialog` (4 rc pages) + the Styler popup + the Language-menu plumbing + dock/undock/transparency + the byte-identical vendored `LexUser.cxx` install, UDL styling proven by the suite) |
| 40 | Autocompletion (words + API files) port | ✅ (the full `AutoCompletion` chapter — `NppAutoCompletion.{h,cpp}` verbatim engine: API files (`setLanguage`/`getApiFileName` + the 34 byte-identical `Resources/autoCompletion/*.xml`), the word scan (`getWordArray` + the single-match auto-insert + the digit gate), the Tier-2 POSIX path completion, the `update()` driver, the auto-insert matched pairs + `getCloseTag`, the four FUNC/BOX XPM glyphs, the colour slots + `drawAutocomplete`, the `auto-completion`/`auto-insert` config chapters + writers, the 6 Edit commands, the `charAdded`/`updateUI`/`callTipClick`/`autocSelection` notification routes and the `FunctionCallTip` (42) seam) |
| 41 | Function List panel (parser, tree, jump-to) | ✅ (the full `FunctionList` chapter — `NppFunctionParser` verbatim (`functionParser.cpp` 746 lines: the `functionList/*.xml` rule feed + override map + the zone/unit/mix parsers + the class-body walker + the comment-zone skips), the 48 byte-identical rule files, `NppFunctionListPanel` (`.rc` metrics, the two trees as two `NSOutlineViews` over one `NppFuncListTreeNode` model, the search field + red not-found palette, the sort/reload/prefs toolbar, the per-file folding-state table, `markEntry`, jump-to-line, `serialize()`), the Tier-4 `NppMiniJson` `dump(4)` writer, the 18 tree/toolbar glyphs, the `multiInst` + `MISC` config chapters and the two View commands with their check state) |
| 42 | CallTips + parameter completion | ✅ (the full `FunctionCallTip` chapter — `NppFunctionCallTip.{h,cpp}` (121 + 509): `getCursorFunction` (the identifier + `additionalWordChar` tokenizer, `skipStringLiteral`, the scope stack with the `stopFunc` pop / `terminal` invalidate, the `offset < 2` / `len >= 256` bail-outs, the `_funcName` cache), `loadFunction` (the `<KeyWord func="yes">` walk, the `func="no"` abort, `testNameNoCase` vs `strncmp` per `ignoreCase`), `showCalltip` (the overload re-pick, the `retVal + name + (params)` build, the `\001N of M\002` marker pair, the description line, the `SCI_CALLTIPSETHLT` span), `updateCalltip`/`close`/`reset` + the `_selfActivated` guard; the `getLine(char*)` + virtual `showCallTip` seam primitives; the Tier-3 calltip-panel attachment to the editor window; the `WM_SIZE`/`WM_MOVE` cancel of both popups) |

## Segment H — Macros, panels, prefs

| Phase | Scope | Status |
|---|---|---|
| 43 | Macro recording engine (command chain port) | ✅ |
| 44 | Run N times, save/modify/load macros (same `shortcuts.xml` format) | ✅ |
| 45 | Shortcut Editor (conflict detection, Mac key equivalents) | ✅ |
| 46 | Document List panel | ✅ |
| 47 | Folder as Workspace panel | ✅ |
| 48 | Project Panel (.nppProject support) | ✅ |
| 49 | Clipboard History panel | ✅ |
| 50 | Document Map + Symbol List + Ansi Character panel | ✅ |
| 51 | Preferences dialog: shell + page machinery + General + Search Engine (24-entry list, both orders, deep links) | ✅ |
| 52 | Prefs: Margins/Border/Edge + New Document (+ `ScintillaPrimaryView`/`NewDocDefaultSettings` chapters, the editor-surface seams, the startup CH seam) | ✅ |
| 53 | Prefs: Toolbar + Tab Bar (icon-set apply, Fluent colourisation, vertical/multi-line tabs, `ToolBar`/`TabBar` chapters) | ✅ |
| 54 | Prefs: Editing 1 + Editing 2 pages | ✅ |
| 55 | Dark mode (NppDarkMode → NSAppearance) + the Dark Mode Preferences page | ✅ |

## Segment I — Print, plugins, platform

| Phase | Scope | Status |
|---|---|---|
| 56 | Prefs: Default Directory + Recent Files History + File Association + Language + Indentation + Highlighting | ✅ |
| 57 | Prefs: Print + Backup + Auto-Completion + Delimiter pages | ✅ |
| 58 | Prefs: Searching + Multi-Instance & Date + Performance + Cloud & Link + MISC pages + the clickable-link engine | ✅ |
| 59 | Print engine (`Printer.cpp` → `NSPrintOperation`) + `filePrint:` + `$(VAR)` expansion — was 56 · the current reference has no export commands (dropped in NPP 8.x), PDF = the print panel's native path | ✅ |
| 60 | Run/Exec dialog + env-var expansion (Mac equivalents) — was 57 · `RunDlg` → `NppRunDialog`, `Command::run`/`extractArgs` → `NppRunCommand`, `ShellExecute("open")` → `NppMacShellProvider`, the Run menu's `ID_USER_CMD` region | ✅ |
| 61 | Localization engine + native-English resource parity — was 58 · `NativeLangSpeaker` → `NppLocalization`, `LocalizationSwitcher` + the `nativeLang.xml` boot chapter, the General combo's pack list + live reload, the Run/`doSaveOrNot`/`ShortcutsXml`/`nppLocalizedStr` hooks, `english.xml` shipped | ✅ |
| 62 | Plugin API design for macOS bundles + `docs/PLUGIN_API.md` — was 59 · the six-export C ABI + `NppData`/`FuncItem`/`ShortcutKey` + the `NPPM_*`/`NPPN_*` channels inventoried; the macOS `.bundle` design (dlopen/dlsym + the `NppData._sendMessage` trampoline + the fixed message base) with its Tier map; design + guide only — the loader is 63 | ✅ |
| 63 | PluginsManager port (scan/load/disable plugin bundles) — was 60 · `NppPluginsManager` + `NppPluginInterface`: the `<root>/<Name>.bundle` scan with the `Config`/`disabled` skips, `dlopen`/`dlsym`, the six exports in the reference's order + its verbatim rejection texts, `setInfo` → the `FuncItem` table, the already-loaded guard, the disable, the boot wiring, and a real `.bundle` fixture target | ✅ |
| 64 | Plugin menu/messages integration (NPPM_* equivalents) — was 61 · `NppNotepadPlusMsgs.h` (118 `NPPM_*` + 33 `NPPN_*`, value-identical) + the `NppCommandDispatcher` host: the Plugins popup (`initMenu`/`addInMenuFromPMIndex`/`renderMenuInto`), the `NPPM_*` switch behind `_sendMessage`, the `WM_COMMAND` relay + `DefWindowProc` 0, the `NPPN_*` fan-out + the `SCN_*`/`WM_NOTIFY` relay, the id/marker/indicator allocators, `getLoadedPluginNames` | ✅ |
| 65 | Plugin Config + plugin import/index mechanism + **Plugins Admin** — was 62 · `NppMiniJson` (the `nlohmann::json` replacement) + `NppPluginList` (`NppVersion`, the interval parsers, `cutStringBy`, the index load, `NppPluginUpdateInfo`/`describe()`, `NppPluginViewList`'s two views), the `PluginsManager.cpp:374-425` compatibility gate with both verbatim warnings, `NppPluginsAdminDialog` (five tabs, `switchDialog`, `searchInPlugins`, the five builders, the in-process Deactivate/Activate/Remove + relaunch, Install/Update disabled by design), `Import Plugin(s)...` with the flat-replace copy rule, `plugins/Config` + the index copied at boot if absent, `NPPM_GETPLUGINSCONFIGDIR` | ✅ |
| 66 | Sample macOS plugin + test harness — was 63 · `SamplePlugin/` = the official `plugintemplate` ported 1:1 into the `NppSamplePlugin.bundle` target (5 commands + separator, `nbFunc = 6`, the `hello`/`MessageBox` pair, `Document Info`, the `SCN_UPDATEUI` caret watcher with its `_init2Check` restored from `NppSamplePlugin.ini`, `Write Config File`), `CommunicationInfo` at `NPPM_MSGTOPLUGIN`, the four host fixes the sample exposed (check-store lifetime, the `WM_NOTIFY` tail order, the `_pluginCommands` clear, the Phase-64 suite's restore) and `qa/phase66/run.sh` (install → 10 modes → `.ini` round-trip → uninstall → tree + `session.xml` md5 verified) | ✅ |
| 67 | Plugin migration guide (Windows DLL → Mac bundle) — was 64 · `docs/PLUGIN_MIGRATION.md` (14 sections, every claim executed), the opt-in `NppCore/include/wincompat/` name layer, `TestFixtures/plugins-winstyle/` + the `NppWinStylePlugin.bundle` target (a Windows-idiom plugin with only the guide's `STEP A`-`STEP G` edits, `MARKETING_VERSION 2.0.0`), the suite's 35 `p67:` checks, `qa/phase67/run.sh` (install → 7 modes → `.ini` + both host paths → uninstall → tree + `session.xml` md5 verified), and the `NPPM_SETSTATUSBAR` part clip (`StatusBar.cpp:125-128` + `:156`) | ✅ |
| 68 | Single-instance + open-with + drag-drop of files/folders — was 65 · `NppInstanceLock` (the `flock` lock file, `TheFirstOne` read from `ERROR_ALREADY_EXISTS` alone) + `NppInstanceServer`/`nppSendToFirstInstance` (the `AF_UNIX` wire, the SHA-256 challenge, `NPP_CONFIRM_MAGIC`, `nppPeerIsSameBinary`), the four roads into `loadCommandlineParams` (boot / handoff / `openURLs:` / `dropURLs:intoView:` with the one-per-URL → one-batch coalescing and the window-chrome drop), `CFBundleDocumentTypes` from `defExtArray` (62 extensions, `Owner` for `.npp` alone), `qa/phase68/run.sh` (13 modes) | ✅ |
| 69 | Command-line interface 1:1 (`npp --help` port) — was 66 · **lands with Phase 68**: `NppCmdLine` (the tokenizer + the whole flag table + the five helpers + the 172-code locale table + the loading-time box), `FileNameStringSplitter.h`, `CmdLineParams`/`CmdLineParamsDTO` + the `NppParameters` CLI answers, `-settingsDir=`/`-L`/`-titleAdd=`/`-pluginMessage=`/`-udl=` consumed, `--help` → the Phase-66 dialog, `-export=functionList` → the five-step export, `-quickPrint` → the declined-by-policy print seam, the Tier-4 list (`asNotepad.xml`, `-systemtray`, the ghost-typing eggs, `NPPUACOP_*`) parsed and consumed | ✅ |
| 70 | Finder/Services/Quick Look/Status-bar-item integration — was 67 · `NppStatusItemController` (the `trayIconControler` port: `NSStatusItem`, the left-action mask + a local monitor for right/middle, the popup through `popUpMenuPositioningItem:` at the button's bottom-left, the builder that runs at the showing), `_isMinimizedToTray` live on the yellow/red buttons (`SC_MINIMIZE` / `WM_CLOSE` through three AppDelegate seams), the Dock tile as the taskbar button, `-systemtray`'s invisible boot + `addTrayIconForPrelaunch`, `doOpen`'s two unhides, `minimizeDialogs`/`restoreMinimizeDialogs` (the reference's list, its four forgotten dialogs included), the `IDM_SYSTRAYPOPUP_*` bodies, the Services verb **Edit with Notepad++** as the deleted shell extension's macOS half, `kRegExtGroups` 10×4 → 10×28 + 77 declared types; Quick Look and Finder Sync = Tier-4 (`NppShell` deleted upstream); `qa/phase70/run.sh` (10 modes, all state read from outside the process) · suite 199/159/**3326** | ✅ |
| 71 | Auto-update mechanism + crash-safe session recovery — was 68 · `NppUpdater` (the two paths + existence, `needsElevation4Access`, the `NDEBUG`-only `checkModule` signature gate, the detached `posix_spawn` + `parseCommandLine` argv, `buildGupParams` token-for-token, the date-gated `launchUpdater`, the exit road at the end of `applicationWillTerminate:` — AppKit ends the process inside the `terminate:` reply, measured), boot + exit roads under the reference's full conditions with its kept asymmetries, the Help-menu 12↔9 deletion, `disableNppAutoUpdate.xml` in the install dir, `IDM_UPDATE_NPP`/`IDM_CONFUPDATERPROXY`, `NPPM_DISABLEAUTOUPDATE`, the Plugins Admin `wingup` trio staging (`-clean`/`-moveFolder` command lines) with the Trash road kept as the no-helper fallback, the end-session quartet live (speaker/doSaveOrNot/doSave/writeSession/wingup/updater gates; `NSWorkspaceWillPowerOff` = QUERYENDSESSION, SIGTERM/SIGHUP = ENDSESSION+critical), `NppCrashRecovery` (the two handlers as the five-clause catch family, `doException`/`emergency`/`dumpFiles` verbatim incl. the destructive rule and the `%ls` Tier-2 fix; MiniDumper Tier-4 = the OS `.ips`); no `sessionSnapshot` exists in this reference (verified twice); `qa/phase71/run.sh` (12 modes, argv-exact against a stub helper, real crashes, boxes dismissed by real clicks) · suite 199/159/**3355** | ✅ |
| 72 | Context-menu customization + tab-context-menu XML (same format) — was 69 | ✅ |
| 73 | Segment I hardening sweep + docs update — was 70 | ✅ |

## Segment J — QA, parity, release

| Phase | Scope | Status |
|---|---|---|
| 74 | Extract & wire all original icons 1:1 (toolbar, tabs, status, lexers) — was 71 | ✅ |
| 75 | Screenshot-diff harness vs reference app; fix visual deltas | ✅ |
| 76 | Behavior parity golden tests (search, encodings, UDL, sessions) | ✅ |
| 77 | Performance pass: large files, memory, startup | ✅ |
| 78 | Full-feature checklist regression vs Windows version | ✅ |
| 79 | Accessibility (VoiceOver) + keyboard navigation | ✅ |
| 80 | Documentation completion: user guide, plugin dev guide, phase log | ✅ |
| 81 | Packaging: signed `.app`, entitlements, DMG — was 78 (the +3 re-grouping never renamed these three) | ✅ |
| 82 | Final regression + side-by-side screenshot report — was 79 | ✅ |
| 83 | Release polish + handover — was 80 | ✅ |

---

# Phase log entries

One entry per phase, in order. The index is generated from the pipeline tables above
and from the entries themselves — `qa/phase80/docs.py log` fails if a row loses its
entry, an entry loses its row, or the progress count in the header stops matching.

<!-- BEGIN GENERATED: index -->
<!-- generated by qa/phase80/docs.py index — do not edit this block; run `python3 qa/phase80/docs.py guide --write` -->
| Phase | Scope | Status | Entry | Harness |
|---|---|---|---|---|
| 0 | Source audit: module inventory, dependencies, feature→phas | ✅ | [entry](#phase-0-source-audit-2026-11-19) | — |
| 1 | Xcode project skeleton | ✅ | [entry](#phase-1-xcode-project-skeleton-2026-11-19) | — |
| 2 | Vendor Scintilla core + Cocoa frontend; editor view render | ✅ | [entry](#phase-2-vendor-scintilla-cocoa-frontend-2026-11-19) | — |
| 3 | Vendor Lexilla; syntax highlighting proven in test view | ✅ | [entry](#phase-3-vendor-lexilla-syntax-highlighting-2026-11-19) | — |
| 4 | Port base utilities: `Utf8_16`, `Utf8.h`, `keys.h`, `menuC | ✅ | [entry](#phase-4-port-base-utilities-into-nppcore-2026-11-19) | — |
| 5 | Docs infra complete + `tools/build_and_screenshot.sh` QA h | ✅ | [entry](#phase-5-docs-infrastructure-qa-screenshot-harness-2026-11-19) | — |
| 6 | `NppEditorView` wrapper over ScintillaView: input, undo/re | ✅ | [entry](#phase-6-nppeditorview-wrapper-over-scintillaview-2026-11-19) | — |
| 7 | Port `ScintillaEditView` configuration 1:1 | ✅ | [entry](#phase-7-scintillaeditview-configuration-11-2026-11-20) | — |
| 8 | Port `Buffer` class | ✅ | [entry](#phase-8-buffer-data-model-2026-11-20) | — |
| 9 | Port `BufferSet` | ✅ | [entry](#phase-9-bufferset-filemanager-buffer-machinery-2026-11-20) | — |
| 10 | Dual view & split | ✅ | [entry](#phase-10-dual-view-split-2026-11-20) | — |
| 11 | Main window + in-window Windows-style menu bar + File menu | ✅ | [entry](#phase-11-in-window-windows-style-menu-bar-file-menu-2026-11-20) | — |
| 12 | Edit + Search menus | ✅ | [entry](#phase-12-edit-search-menus-2026-11-20) | — |
| 13 | View / Language / Settings / Tools / Window / Help menus | ✅ | [entry](#phase-13-view-encoding-language-settings-tools-macro-run-plugins-window-help-menus-2026-11-20) | — |
| 14 | Toolbar port | ✅ | [entry](#phase-14-standard-toolbar-2026-11-20) | — |
| 15 | Tab bar port | ✅ | [entry](#phase-15-document-tab-bar-2026-11-21) | — |
| 16 | Status bar port | ✅ | [entry](#phase-16-status-bar-2026-11-21) | — |
| 17 | Docking framework | ✅ | [entry](#phase-17-docking-framework-2026-11-21) | — |
| 18 | Retina/DPI font scaling | ✅ | [entry](#phase-18-dpi-scaling-seam-windows-style-dropdown-renderer-app-icon-2026-11-21) | — |
| 19 | File loading + encoding auto-detect | ✅ | [entry](#phase-19-file-loading-encoding-auto-detect-2026-11-21) | — |
| 20 | File saving: conversions, BOM, EOL, backups, safe save | ✅ | [entry](#phase-20-file-saving-2026-11-22) | — |
| 21 | Recent files + `Parameters` persistence | ✅ | [entry](#phase-21-recent-files-configxml-persistence-2026-11-22) | — |
| 22 | External file-change monitoring | ✅ | [entry](#phase-22-external-file-change-monitoring-2026-11-22) | — |
| 23 | Save-all, Close-All family, rename | ✅ | [entry](#phase-23-batched-file-operations-save-all-close-all-family-rename-move-to-recycle-bin-2026-11-22) | — |
| 24 | Sessions: save/load/snapshot | ✅ | [entry](#phase-24-sessions-sessionxml-round-trip-snapshot-backups-the-quit-tail-2026-11-22) | — |
| 25 | Finder engine port | ✅ | [entry](#phase-25-finder-engine-find-dialog-2026-11-23) | — |
| 26 | Regex mode | ✅ | [entry](#phase-26-boostregex-engine-replace-logic-2026-11-23) | — |
| 27 | Mark All, Count, Select All, incremental find, wrap/notify | ✅ | [entry](#phase-27-mark-tab-count-incremental-search-bar-2026-11-23) | — |
| 28 | Find in Files | ✅ | [entry](#phase-28-find-in-files-search-results-panel-2026-11-24) | — |
| 29 | Find Characters in Range + style-based copy/cut actions | ✅ | [entry](#phase-29-find-characters-in-range-style-based-copycut-actions-2026-11-24) | — |
| 30 | EOL/case/blank ops, tab↔space, Column mode + Column Editor | ✅ | [entry](#phase-30-eolcaseblank-operations-tabspace-column-mode-column-editor-2026-11-24) | — |
| 31 | Full `NppCommands` batch | ✅ | [entry](#phase-31-full-nppcommands-batch-shell-actions-open-at-caret-locale-sort-stream-uncomment-redact-paste-as-htmlrtf-internet-search-change-history-nav-read-only-attribute-custom-datetime-windows-document-dialog-hash-dialogs-info-dialogs-2026-11-25) | — |
| 32 | Go-to-line + line copy/paste/goto | ✅ | [entry](#phase-32-go-to-line-the-go-to-dialog-2026-11-25) | — |
| 33 | Bookmark interactions: margin clicks, fold `marginClick`/` | ✅ | [entry](#phase-33-bookmark-interactions-margin-clicks-the-bookmark-popup-2026-11-25) | — |
| 34 | Text direction + colour picker | ✅ | [entry](#phase-34-text-direction-colour-picker-2026-11-25) | — |
| 35 | ~~`langs.model.xml` + `LanguageDefinition` parsing | ✅ | [entry](#phase-35-language-definition-table-langsmodelxml-langsxml-parsing-2026-11-25) | — |
| 36 | Lexer application per buffer + auto-detection | ✅ | [entry](#phase-36-lexer-application-per-buffer-auto-detection-the-full-definedoctype-port-2026-11-26) | — |
| 37 | `stylers.model.xml` theming engine + global styles | ✅ | [entry](#phase-37-styler-table-stylersmodelxmlstylersxml-parsing-theme-independent-global-styles-2026-11-26) | — |
| 38 | Style Chooser dialog + theme load/save | ✅ | [entry](#phase-38-style-configurator-dialog-theme-loadsave-the-themeswitcherwordstyledlg-chapter-2026-11-26) | — |
| 39 | User Defined Language dialog + UDL engine | ✅ | [entry](#phase-39-user-defined-language-dialog-udl-engine-the-full-userdefinedialog-userdefinelangxml-chapter-2026-11-26) | — |
| 40 | Autocompletion | ✅ | [entry](#phase-40-autocompletion-words-api-files-auto-insert-pairs-the-full-autocompletion-chapter-2026-11-26) | — |
| 41 | Function List panel | ✅ | [entry](#phase-41-function-list-panel-parser-tree-jump-to-the-full-functionlist-chapter-2026-11-27) | — |
| 42 | CallTips + parameter completion | ✅ | [entry](#phase-42-calltips-parameter-completion-the-full-functioncalltip-chapter-2026-11-27) | — |
| 43 | Macro recording engine | ✅ | [entry](#phase-43-macro-recording-engine-the-command-chain-2026-11-27) | — |
| 44 | Run N times, save/modify/load macros | ✅ | [entry](#phase-44-run-a-macro-multiple-times-savemodifyload-macros-2026-11-27) | — |
| 45 | Shortcut Editor | ✅ | [entry](#phase-45-shortcut-editor-conflict-detection-mac-key-equivalents-2026-11-27) | — |
| 46 | Document List panel | ✅ | [entry](#phase-46-document-list-panel-2026-11-28) | — |
| 47 | Folder as Workspace panel | ✅ | [entry](#phase-47-folder-as-workspace-panel-2026-11-29) | — |
| 48 | Project Panel | ✅ | [entry](#phase-48-project-panel-nppproject-workspaces-2026-11-29) | — |
| 49 | Clipboard History panel | ✅ | [entry](#phase-49-clipboard-history-panel-2026-11-30) | — |
| 50 | Document Map + Symbol List + Ansi Character panel | ✅ | [entry](#phase-50-document-map-document-peeker-ansi-character-panel-2026-11-30) | — |
| 51 | Preferences dialog: shell + page machinery + General + Sea | ✅ | [entry](#phase-51-preferences-dialog-shell-page-machinery-general-search-engine-2026-12-01) | — |
| 52 | Prefs: Margins/Border/Edge + New Document | ✅ | [entry](#phase-52-preferences-marginsborderedge-new-document-2026-12-01) | — |
| 53 | Prefs: Toolbar + Tab Bar | ✅ | [entry](#phase-53-preferences-toolbar-tab-bar-2026-12-02) | — |
| 54 | Prefs: Editing 1 + Editing 2 pages | ✅ | [entry](#phase-54-preferences-editing-1-editing-2-2026-12-02) | — |
| 55 | Dark mode | ✅ | [entry](#phase-55-preferences-dark-mode-the-nppdarkmode-engine-2026-12-03) | — |
| 56 | Prefs: Default Directory + Recent Files History + File Ass | ✅ | [entry](#phase-56-preferences-default-directory-recent-files-history-file-association-language-indentation-highlighting-2026-12-03) | — |
| 57 | Prefs: Print + Backup + Auto-Completion + Delimiter pages | ✅ | [entry](#phase-57-preferences-print-backup-auto-completion-delimiter-2026-12-04) | — |
| 58 | Prefs: Searching + Multi-Instance & Date + Performance + C | ✅ | [entry](#phase-58-preferences-searching-multi-instance-date-performance-cloud-link-misc-2026-12-04) | — |
| 59 | Print engine | ✅ | [entry](#phase-59-print-engine-printercpp-nsprintoperation-fileprint-the-var-expansion-engine-2026-12-04) | — |
| 60 | Run/Exec dialog + env-var expansion | ✅ | [entry](#phase-60-run-dialog-rundlg-npprundialog-commandrunextractargs-the-run-menus-dynamic-region-2026-12-05) | — |
| 61 | Localization engine + native-English resource parity | ✅ | [entry](#phase-61-localization-engine-nativelangspeaker-npplocalization-native-english-resource-parity-2026-12-05) | — |
| 62 | Plugin API design for macOS bundles + `docs/PLUGIN_API.md` | ✅ | [entry](#phase-62-plugin-api-design-for-macos-bundles-docsplugin_apimd-2026-12-05) | — |
| 63 | PluginsManager port | ✅ | [entry](#phase-63-pluginsmanager-port-scan-dlopen-register-disable-2026-12-06) | — |
| 64 | Plugin menu/messages integration | ✅ | [entry](#phase-64-plugin-menu-message-integration-the-dispatcher-becomes-the-plugin-host-2026-12-06) | — |
| 65 | Plugin Config + plugin import/index mechanism + **Plugins  | ✅ | [entry](#phase-65-plugins-admin-the-plugin-index-the-compatibility-gate-the-dialog-and-the-importer-2026-12-06) | — |
| 66 | Sample macOS plugin + test harness | ✅ | [entry](#phase-66-the-example-plugin-and-the-harness-that-installs-it-for-real-2026-12-06) | [`qa/phase66`](../qa/phase66/) |
| 67 | Plugin migration guide | ✅ | [entry](#phase-67-the-migration-guide-and-the-windows-idiom-plugin-that-proves-it-2026-12-06) | [`qa/phase67`](../qa/phase67/) |
| 68 | Single-instance + open-with + drag-drop of files/folders | ✅ | [entry](#phase-68-the-command-line-the-single-instance-and-the-four-roads-a-file-takes-in-2026-12-07) | [`qa/phase68`](../qa/phase68/) |
| 69 | Command-line interface 1:1 | ✅ | in 68 | — |
| 70 | Finder/Services/Quick Look/Status-bar-item integration | ✅ | [entry](#phase-70-the-menu-bar-icon-and-the-services-verb-2026-12-07) | [`qa/phase70`](../qa/phase70/) |
| 71 | Auto-update mechanism + crash-safe session recovery | ✅ | [entry](#phase-71-the-auto-update-mechanism-and-the-crash-safe-tail-2026-12-08) | [`qa/phase71`](../qa/phase71/) |
| 72 | Context-menu customization + tab-context-menu XML | ✅ | [entry](#phase-72-context-menu-customization-tab-context-menu-xml-2026-12-08) | [`qa/phase72`](../qa/phase72/) |
| 73 | Segment I hardening sweep + docs update | ✅ | [entry](#phase-73-segment-i-hardening-sweep-docs-update-2026-12-08-09) | [`qa/phase73`](../qa/phase73/) |
| 74 | Extract & wire all original icons 1:1 | ✅ | [entry](#phase-74-extract-wire-all-original-icons-11-2026-12-09) | [`qa/phase74`](../qa/phase74/) |
| 75 | Screenshot-diff harness vs reference app; fix visual delta | ✅ | [entry](#phase-75-screenshot-diff-harness-vs-reference-app-fix-visual-deltas-2026-12-09) | [`qa/phase75`](../qa/phase75/) |
| 76 | Behavior parity golden tests | ✅ | [entry](#phase-76-behaviour-parity-golden-tests-search-encodings-udl-sessions-2026-12-09) | [`qa/phase76`](../qa/phase76/) |
| 77 | Performance pass: large files, memory, startup | ✅ | [entry](#phase-77-performance-pass-large-files-memory-startup-2026-12-09) | [`qa/phase77`](../qa/phase77/) |
| 78 | Full-feature checklist regression vs Windows version | ✅ | [entry](#phase-78-full-feature-checklist-regression-vs-windows-version-2026-12-09) | [`qa/phase78`](../qa/phase78/) |
| 79 | Accessibility | ✅ | [entry](#phase-79-accessibility-voiceover-keyboard-navigation-2026-12-10) | [`qa/phase79`](../qa/phase79/) |
| 80 | Documentation completion: user guide, plugin dev guide, ph | ✅ | [entry](#phase-80-documentation-completion-user-guide-plugin-dev-guide-phase-log-2026-12-10) | [`qa/phase80`](../qa/phase80/) |
| 81 | Packaging: signed `.app`, entitlements, DMG | ✅ | [entry](#phase-81-packaging-signed-app-entitlements-dmg-2026-12-10) | [`qa/phase81`](../qa/phase81/) |
| 82 | Final regression + side-by-side screenshot report | ✅ | [entry](#phase-82-final-regression-side-by-side-screenshot-report-2026-12-10) | [`qa/phase82`](../qa/phase82/) |
| 83 | Release polish + handover | ✅ | [entry](#phase-83-release-polish-handover-2026-12-10) | [`qa/phase83`](../qa/phase83/) |

**84 of 84 rows ✅.** 83 entries, 1 of them merged into another phase's work as their row says. 17 harness folders, 56 evidence folders. The tables above are the authority this index is generated from, and `qa/phase80/docs.py log` fails if a row loses its entry, an entry loses its row, or the header's progress count stops matching the table. A harness link is a folder whose `run.sh` re-runs that phase's gate; the early phases left screenshots and logs instead, and those are not linked because they do not run.
<!-- END GENERATED: index -->

## Phase 0 — Source audit ✅ (2026-11-19)

**Scope:** Read-only audit of the Windows reference source; produce the porting map and project documentation baseline.

**What was done:**
- Verified reference repo untouched (`git status` clean — confirmed before and after).
- Inventoried the codebase: Scintilla **5.6.9** (with native Cocoa/Quartz frontend in `scintilla/cocoa/`), Lexilla **5.5.5** (128 lexers), Notepad++ app code **~159,700 LOC / 285 files** (`PowerEditor/src`), **569** `IDM_` command IDs, **70** Win32 dialogs across 26 `.rc` files, **327** `.ico` icons + light/dark/standard PNG sets, **96** languages in `langs.model.xml`, **253** `NPPM_` plugin messages, **96** localization packs, third-party: pugixml, uchardet, nlohmann/json, Boost.Regex, MD5/SHA/HMAC/CRC16.
- Classified every module into port tiers (1: compile as-is · 2: portable C++ logic · 3: platform replacement · 4: AppKit recreation) and mapped every feature to its target phase.
- Created project documentation baseline: `README.md`, `AGENTS.md` (read-only host rule, documentation-during-development rule, phase workflow), `docs/PORTING_MAP.md`, this log.

**Files created:** `README.md`, `AGENTS.md`, `docs/PORTING_MAP.md`, `docs/PHASE_LOG.md`.

**Verification:** Reference repo `git status` clean after all work; no host file touched.

**Decisions locked (from user):** Objective-C++/AppKit UI · Windows-style **in-window** menu bar · macOS 15 Sequoia only · app name **Notepad++**.

**Known gaps:** none — audit deliverable only; no code yet (starts Phase 1).

---

## Phase 1 — Xcode project skeleton ✅ (2026-11-19)

**Scope:** Create `NotepadPlusPlus.xcodeproj` with an app target + `NppCore` C++ static-library target; build and launch a bare window.

**What was done:**
- Added `project.yml` — the declarative **XcodeGen** source of truth for the project (`xcodegen generate` regenerates `NotepadPlusPlus.xcodeproj` deterministically). This keeps the `.xcodeproj` reproducible and reviewable rather than hand-editing `project.pbxproj`.
- **`NppCore` target** (static lib): platform-independent C++ core. Placeholder `NppCore::version()` / `versionString()` in `NppCore/include/NppCore.h` + `NppCore/src/NppCore.cpp`. Documented rule: **no `<windows.h>` and no `<AppKit/*>` may be included in NppCore** — OS services are injected from the Obj-C++ layer.
- **`Notepad++` app target** (Objective-C++ / AppKit): `Sources/App/main.mm` (NSApplication bootstrap — the `winmain.cpp`/`WinMain` equivalent), `AppDelegate.{h,mm}` (creates the top-level `NSWindow` — the `Notepad_plus_Window.cpp::runInit()` equivalent), `Info.plist` (bundle id `org.notepadpp.macos`, `CFBundleName=Notepad++`, min macOS 15.0, Retina-capable).
- Window title uses the Windows pattern `new 1 - Notepad++`. `applicationShouldTerminateAfterLastWindowClosed` returns `YES` to match Windows (closing the window exits).
- Minimal system menu bar installed (⌘Q) — macOS-required; the real Windows-style **in-window** menu bar arrives in Phase 11.
- Fixed a Cocoa framework autolink issue by adding `-framework Cocoa` to `OTHER_LDFLAGS`.

**Files created:** `project.yml`, `NotepadPlusPlus.xcodeproj`, `NppCore/{include/NppCore.h,src/NppCore.cpp}`, `Sources/App/{main.mm,AppDelegate.h,AppDelegate.mm,Info.plist}`, `qa/phase1/phase1_main_window.png`.

**Verification:**
- `xcodegen generate` → succeeds.
- `xcodebuild -scheme "Notepad++" -configuration Debug` → **BUILD SUCCEEDED**.
- Launched the built `Notepad++.app`; runtime log confirmed the C++ core is linked: `Notepad++ v1.0.0-macos-phase1 — NppCore linked, C++ ABI OK`.
- Screenshot `qa/phase1/phase1_main_window.png` shows the titled window `new 1 - Notepad++` rendering the version string.
- Reference host repo `git status` still clean.

**Known gaps (by design, later phases):** no editor view (Phase 2/6), no in-window menu bar/toolbar/status bar (Phases 11–16), no document model (Phase 8).

---

## Phase 2 — Vendor Scintilla + Cocoa frontend ✅ (2026-11-19)

**Scope:** Vendor the Scintilla 5.6.9 engine + its native Cocoa/Quartz frontend into `Vendor/scintilla/`, build it as `ScintillaLib`, and prove the real engine renders and edits text in the app.

**What was done:**
- Studied the reference Cocoa build (`scintilla/cocoa/Scintilla.xcodeproj`): it compiles the 33 `src/*.cxx` engine files + exactly 4 Objective-C++ files (`PlatCocoa.mm`, `ScintillaCocoa.mm`, `ScintillaView.mm`, `InfoBar.mm`); `QuartzTextLayout.h`/`QuartzTextStyle.h` are **header-only** in 5.6.9 (no `.mm` — confirmed via `git ls-files` and the Sources build phase). Mirrored its settings: **C++17, ARC, Cocoa + QuartzCore, no special defines**. Confirmed the engine `src/` has **no link dependency on Lexilla** (only self-contained `CharacterCategoryMap`).
- Vendored into `Vendor/scintilla/` (read-only copy): `src/` (33 `.cxx` + 41 `.h`), `include/` (public `Scintilla.h`, `ScintillaTypes.h`, `ILexer.h`, …), the 4 Cocoa `.mm` + headers, `cocoa/res/` images, `License.txt`, `version.txt`. Provenance recorded in `Vendor/scintilla/VENDORED.md` (source commit `289282a6e36fddfbb0f3a0a4f29d840597bc5373`). **Byte-for-byte copies, zero modifications.**
- Added a **`ScintillaLib`** static-library target to `project.yml` and made the app target depend on it (`-framework Cocoa`+`QuartzCore`, header search paths to `Vendor/scintilla/{src,include,cocoa}`).
- `AppDelegate.mm`: replaced the placeholder label with a real **`ScintillaView`** (the Cocoa counterpart of `ScintillaEditView`), set `STYLE_DEFAULT` font (Menlo 12, provisional until Phase 7), sample text, and made it first responder so typing/selection/⌘Z work.
- Fixed message-name slip: 5.6.9 uses `SCI_GETTEXTLENGTH` (not `SCI_GETTEXTLEN`).

**Files created/changed:** `project.yml` (ScintillaLib target + app deps), `Vendor/scintilla/**` (107 files + `VENDORED.md`), `Sources/App/AppDelegate.mm`.

**Verification:**
- `xcodebuild -scheme "Notepad++"` → **BUILD SUCCEEDED** (ScintillaLib compiles all 37 translation units; app links).
- Launched: runtime log `Phase 2 engine check: SCI_GETTEXTLENGTH = 138, SCI_GETLINECOUNT = 3` — the engine processed real `SCI_*` messages through the Cocoa frontend.
- Screenshot `qa/phase2/phase2_scintilla_engine.png`: real editor area, Menlo text, caret at line 1, Scintilla left margin visible.
- Host repo `git status` still clean.

**Known gaps (by design):** default styling is provisional (Phase 7 = `configureSciEdit()` 1:1); no lexers yet (Phase 3); no margins/markers/folding config (Phase 7); sample text is placeholder (real `Buffer` arrives Phase 8).

---

## Phase 3 — Vendor Lexilla + syntax highlighting ✅ (2026-11-19)

**Scope:** Vendor Lexilla 5.5.5 (128 lexers + `lexlib`) as `LexillaLib`, install a real language lexer, and prove syntax highlighting works.

**What was done:**
- Studied the reference Lexilla build: `src/Lexilla.cxx` (registry + `CreateLexer`), `lexlib/` (12 `.cxx`), `lexers/` (128 `.cxx`), `include/` (`Lexilla.h`, `SciLexer.h`). `CatalogueModules.h` is header-only, so this set is the complete library. Confirmed the Scintilla core does **not** call `CreateLexer` itself — the app installs a lexer via `CreateLexer(name)` → `SCI_SETILEXER` (the exact pattern the Cocoa `ScintillaTest` uses, equivalent to Windows `ScintillaEditView`).
- Vendored into `Vendor/lexilla/` (read-only copy): `src/Lexilla.cxx`, `lexlib/`, `lexers/`, `include/`, `License.txt`, `version.txt`. Provenance in `Vendor/lexilla/VENDORED.md` (source commit `289282a`). **Byte-for-byte copies.**
- Linked **statically** (added `LexillaLib` static target; app depends on it). On macOS `LEXILLA_CALL` is empty so `CreateLexer` is a plain global `extern "C"` symbol — no `dlopen` needed.
- **`windows.h` shim** (`Vendor/lexilla/winshim/windows.h`, new file): Notepad++'s own UDL lexer `LexUser.cxx` (`lmUserDefine`) includes `<windows.h>` but an audit proved it uses **zero Win32 API** — only `NULL` and `_itoa` (for building `userDefine.nesting.NN` property names). The shim provides exactly those two (a faithful portable `_itoa`), keeping `LexUser.cxx` byte-identical to Windows. This is the documented pattern for Windows-only includes: satisfy the *actual* dependency, never fake Win32.
- `AppDelegate.mm`: `CreateLexer("cpp")` → `SCI_SETILEXER`; set keyword classes **0/1** from `kCppKeywordsInstre1`/`kCppKeywordsType1` (copied **verbatim** from Windows `langs.model.xml` `<Language name="cpp">`, verified set-equal); applied cpp style colors copied **verbatim** from Windows `stylers.model.xml` `<LexerType name="cpp">` (comment `#008000`, number `#FF8000`, instruction word `#0000FF` bold, type word `#8000FF`, string `#808080`, preprocessor `#804000`, operator `#000080`).

**Files created/changed:** `project.yml` (LexillaLib target + app dep + winshim header path), `Vendor/lexilla/**` (163 files + `VENDORED.md` + `winshim/windows.h`), `Sources/App/NppLexerKeywords.h` (new — the keyword tables live in
`Sources/App/NppEditorView.mm` today, pushed with `SCI_SETKEYWORDS`), `Sources/App/AppDelegate.mm`.

**Verification:**
- `xcodebuild` → **BUILD SUCCEEDED** (141 Lexilla `.cxx` + Scintilla + app link).
- Runtime: `Phase 3 lexer check: CreateLexer=OK styleAt('int')=16 (want 16=SCE_C_WORD2) styleAt('return')=5 (want 5=SCE_C_WORD)` — the real C++ lexer is running and classifying tokens.
- Screenshot `qa/phase3/phase3_syntax_highlighting.png`: C++ sample with green comments, blue keywords, purple type words, orange numbers, gray strings, brown `#include` — real syntax highlighting.
- Host repo `git status` still clean.

**Bugs found & fixed (documented for reuse):**
- `SCI_COLOURISE` takes **both** `startPos` and `endPos`; `wParam:-1` (start) with a valid `endPos` crashes the lexer at a negative position. Correct call is `SCI_COLOURISE, 0, -1` — confirmed this is exactly what Windows `ScintillaEditView.cpp:2320` does.
- Screenshot harness: launch the app binary **directly** (not via `cmd && app &`, which makes `$!` the wrapper shell's PID, not the app's). Poll for `window 1` with a loop before `AXRaise` + `screencapture -R`.

**Known gaps (by design):** only `cpp` is exercised (all 128 lexers are linked and available); lexer application is wired properly per-buffer in Phase 36; keyword/style data are hard-coded here and move to the `langs.model.xml`/`stylers.model.xml` runtime parser in Phases 35–37.

---

## Phase 4 — Port base utilities into NppCore ✅ (2026-11-19)

**Scope:** Port the platform-independent base utilities the whole app depends on into the `NppCore` C++ library, with a runtime self-test.

**What was done:**
- **`menuCmdID.h`** — copied **byte-for-byte identical** to Windows (all 569 `IDM_*` command IDs). Verified via `diff -q`.
- **`Utf8.h`** — copied verbatim; only added `#include "NppBaseTypes.h"` (for `UCHAR`). Diff = 3 lines.
- **`Utf8_16.{h,cpp}`** — copied verbatim (Scott Kirkwood / Jens Lorenz conversion engine that Windows uses for all file encoding). Adaptations (all documented in-file): `Parameters.h`→`NppConstants.h`+`NppBaseTypes.h`; `Win32_IO_File`→`POSIX_IO_File`; `INT`→`int`; Win32 `IsTextUnicode`→`NppText::IsTextUnicode`. Diff is a handful of lines.
- **`keys.h`** — copied; `<winuser.h>`→`WindowsVKCodes.h`.
- **`WindowsVKCodes.h`** (new) — data-only port of the standard Windows `VK_*` virtual-key codes (the values from `winuser.h`). These are Notepad++'s *internal key model* (what `shortcuts.xml` and the macro chain store), so keeping them preserves Windows shortcut-file compatibility; Phase 45 adds the VK→macOS `kVK_*` mapping.
- **`NppConstants.h`** — ported the platform-independent enums verbatim (`UniMode`, `EolType`, `ChangeDetect`, `BackupFeature`, `TextCase`, `NumBase`, `folderStyle`, `lineWrapMethod`, `urlMode`, …). Win32-only constants (WM_USER messages, `RGB()`, `REBARBANDINFO`, UAC `L"…"` markers) intentionally omitted. One deliberate platform change: `EolType::osdefault = unix` (macOS) vs `windows` (Windows) — documented inline.
- **`NppBaseTypes.h`** (new) — scalar-type + compiler-primitive bridge (`UCHAR`/`USHORT`/`UINT`/`DWORD`, `_countof`, `_byteswap_ushort`, `<cassert>`). Not a Win32 emulation — just the portable equivalents of names that arrived transitively via `<windows.h>` on Windows.
- **`FileInterface.{h,cpp}`** — Tier-3 port: `Win32_IO_File`→`POSIX_IO_File` (CreateFileW/WriteFile/FlushFileBuffers/CloseHandle → `open`/`write`/`fsync`/`close`, errno-based errors). Windows-only ADS-probe / network-timeout / SetFileTime branches documented and dropped; write-until-complete, flush-on-close, error-capture order, non-copyable, close-on-destruct all ported 1:1.
- **`NppTextUnicode.{h,cpp}`** (new) — native port of the Win32 `IsTextUnicode(...IS_TEXT_UNICODE_STATISTICS)` heuristic (the only flag Notepad++ uses, for UTF-16LE-without-BOM detection). Documented, conservative (≥95 % zero high bytes, no 0x0000 unit).
- **`NppSelfTest.{h,cpp}`** (new) — 35 runtime checks over the ported code; wired into `main.mm` startup.

**Files created/changed:** `NppCore/include/{NppBaseTypes,NppConstants,WindowsVKCodes,FileInterface,NppTextUnicode,NppSelfTest,NppCore}.h`, `NppCore/include/{Utf8.h,Utf8_16.h,keys.h,menuCmdID.h}` (ported copies), `NppCore/src/{Utf8_16,FileInterface,NppTextUnicode,NppSelfTest,NppCore}.cpp`, `Sources/App/main.mm`.

**Verification:**
- `xcodebuild` → **BUILD SUCCEEDED**.
- Runtime: **`NppCore self-test: ALL 35 checks passed ✅`** — UTF-8 classification, BOM table + `determineEncodingFromBOM`, UTF-8↔UTF-16 round-trip incl. astral char (surrogate pair), UTF-16LE no-BOM heuristic, and `Utf8_16_Write`+`POSIX_IO_File` file round-trips (UTF-8 no-BOM, UTF-16LE+BOM, UTF-8+BOM).
- `qa/phase4/selftest.log` + `qa/phase4/phase4_app_still_launches.png` (no regression — app still launches with the Phase 3 editor).
- `menuCmdID.h` byte-identical; `Utf8.h`/`Utf8_16.*`/`keys.h` diffs captured and documented.
- Host repo `git status` still clean.

**Known gaps (by design):** `Common.h`'s Win32-coupled helpers (path/registry/messagebox helpers) are ported case-by-case in the phases that need them (19, 28, …), not blanket-copied; `verifySignedfile` (Authenticode) has no macOS analogue and will be re-implemented in the macOS plugin system (Phase 62); `SortLocale` depends on `ScintillaEditView` so it arrives with the language pipeline (Phase 35+).

---

## Phase 5 — Docs infrastructure + QA screenshot harness ✅ (2026-11-19)

**Scope:** Finish the documentation infrastructure and add a reusable build→launch→screenshot QA tool so every later phase has the same verification cycle. Completes Segment A (foundations).

**What was done:**
- **`tools/build_and_screenshot.sh`** (new, executable) — canonical QA cycle: `xcodegen generate` → `xcodebuild` (to `build/DerivedData`) → launch the app binary directly (so `$!` is the app PID) → poll the Accessibility API for window 1 → `AXRaise` → `screencapture -x -o -R<window>` → clean kill (`wait` reaps the job so no "Terminated" noise). Writes `qa/<phase>/build.log`, `console.log`, `screenshot.png`. Supports `--no-build`. Exit codes 0/1/2 (ok/build-fail/no-window). Encodes the hard-won notes from Phases 2–4 (direct launch, AXRaise-before-capture, Scintilla API gotchas) in its header, and `docs/BUILD.md` repeats them.
- **`docs/PLATFORM_MAPPING.md`** (new) — authoritative Windows-mechanism→macOS-equivalent table (message loop, menus, dialogs, registry→XML, `WM_COPYDATA`→Mach ports, `FindFirstFile`→`opendir`, `ReadDirectoryChangesW`→FSEvents, DLL plugins→`.bundle`, Authenticode→`SecCode`, DPI→backing scale, dark mode→`NSAppearance`, GDI print→`NSPrintOperation`, tray→`NSStatusItem`, …), each row tagged with the phase that realizes it; ✅ for the mappings already landed (Phases 1–4).
- **`docs/PORTING_CONVENTIONS.md`** (new) — the rulebook future phases follow: read-only host; copy-first-with-minimal-documented-diffs; GPL headers preserved; no Win32 emulation (shims only for provably behaviour-free compile-time names); same data model (`IDM_*`/`SCI_*`/`NPPM_*`/XML schemas/`VK_*`); `NppCore` purity rule; the four port tiers; the 7-step per-module procedure (study→copy→adapt→prove→verify→diff-capture→document); naming/layout; licensing; the phase workflow itself.
- **`docs/BUILD.md`** (new) — requirements, project layout, build commands, target/link-order notes, run instructions, QA-harness usage + rationale, troubleshooting table.
- **`README.md`** — documentation table now lists all six docs + QA harness quick-start.
- **`.gitignore`** (new) — `build/`, DerivedData, xcuserdata, `.DS_Store`.

**Files created/changed:** `tools/build_and_screenshot.sh`, `docs/{PLATFORM_MAPPING,PORTING_CONVENTIONS,BUILD}.md`, `README.md`, `.gitignore`, `docs/PHASE_LOG.md`.

**Verification:**
- Harness full run `./tools/build_and_screenshot.sh phase5` → `** BUILD SUCCEEDED **`, window found at (364,117,1000,672), artifacts written to `qa/phase5/` (`build.log` 753 KB, `console.log`, `screenshot.png`).
- Harness quick run `--no-build` → exit 0, same artifacts, no job-control noise.
- `console.log` green: `NppCore self-test: ALL 35 checks passed ✅` + Phase 3 lexer check (`styleAt('int')=16`, `styleAt('return')=5`).
- `qa/phase5/screenshot.png` visually confirmed: main window with syntax-highlighted demo text — no UI regression.
- Host repo `git status` still clean.

**Known gaps (by design):** the harness screenshots the *main window* only (right for all upcoming phases); multi-window/dialog QA will add per-window capture when dialogs arrive (Phase 25+). Windows-reference comparison screenshots are taken manually from the Crossover reference container when a phase needs visual parity proof (Phases 11+).

---

## Phase 6 — `NppEditorView` wrapper over ScintillaView ✅ (2026-11-19)

**Scope:** Start Segment B (Editor core). Create the macOS equivalent of the Windows `ScintillaEditView` class — the typed wrapper every other Notepad++ module calls — over the vendored Scintilla 5.6.9 Cocoa frontend: message dispatch, text API, undo/redo (incl. batch grouping), the selection API, input policy, and the notification bridge.

**Architecture discovery (drove the design):** the Cocoa frontend splits the editor into two NSViews — the outer `ScintillaView` (API + scroll view) and the inner `SCIContentView` (the *real* first responder: `keyDown:`, `insertText:replacementRange:`, `cut:/copy:/paste:`, `undo:/redo:`, `canUndo/canRedo`, `validateUserInterfaceItem:`). The frontend explicitly documents `+[ScintillaView contentViewClass]` as the subclassing point for input behaviour. That mirrors Windows exactly, where `ScintillaEditView` subclasses the Scintilla *window procedure* itself.

**What was done:**
- **`Sources/App/NppEditorView.h/.mm`** (new) — `NppEditorView : ScintillaView`, method names mirroring `ScintillaEditView` for later-phase traceability:
  - `execute:withW:withL:` — Windows `execute(UINT,WPARAM,LPARAM)` incl. its try/catch → `-1` guard.
  - Text: `getCurrentDocLen`, `getText`, `setText:`, `appendText:`, `insertText:atPosition:`, `replaceSelWith:` (Windows `getCurrentDocLen`/`SetText`/`insertGenericTextFrom`/`replaceSelWith`).
  - Undo/Redo: `performUndo`/`performRedo` (Windows `IDM_EDIT_UNDO→WM_UNDO`, `IDM_EDIT_REDO→SCI_REDO`), `emptyUndoBuffer`, `setUndoCollection:`, `beginUndoAction`/`endUndoAction` (batch grouping used all over the Windows code). `canUndo`/`canRedo` forward to the inner content view — the same state `validateUserInterfaceItem:` uses, which *is* the macOS form of Windows `checkUndoState()` (enable menu item from `SCI_CANUNDO/CANREDO`).
  - Selection: `getSelection` (`Sci_CharacterRangeFull`), `hasSelection`, `setSelectionStart:end:`, `selectAllText`, `getSelectedTextToNSString:selCharNumber:` (port of `getSelectedTextToWChar` — expand-to-word, `SCI_COUNTCHARACTERS`, `SCI_GETSELTEXT`), `expandWordSelection`/`getWordRange`, `getUnicodeSelectedLength`, `getSelectionLinesRange:`, `getSelectedCharsAndLinesCount` (verbatim port of the Windows status-bar counting incl. its line-reorder dedup rule). One documented adaptation: the selection's byte length (`cpMax-cpMin`) is used for the `SCI_GETSELTEXT` buffer instead of trusting the return value, whose NUL-inclusion convention differs between the Win32 and Cocoa frontends (same result, unambiguous).
  - Input policy: `noInputC0` (default `YES` = Windows `Parameters.h:936 _npcNoInputC0 = true`) — the WM_CHAR C0 control-char filter ported to the two Cocoa text-entry paths on a private `NppEditorContentView : SCIContentView` subclass (installed via `+contentViewClass`): `keyDown:` swallows Control-modifier C0 combos before the engine sees them; `insertText:replacementRange:` strips C0 from IME/interpreted text but keeps Tab/CR/LF (matching the Windows comment "don't need to be concerned about Tab or CR or LF here"); paste stays unfiltered on both platforms (WM_PASTE bypasses WM_CHAR).
  - Notification bridge: `-notification:` override re-broadcasts every `SCNotification` as `NSNotification` named `+nppEditorNotification` (userInfo code/position/modifiers) — the macOS equivalent of `WM_NOTIFY → Notepad_plus::notify()`; `setModEventMask:` (`SCI_SETMODEVENTMASK`). Subscribers arrive in their phases (Buffer dirty 8/9, status bar 16).
  - `delete:` responder (forward delete → `SCI_CLEAR`) — Cocoa Edit-menu necessity.
  - Local category re-declares `SCIContentView.owner` + undo-protocol methods (implemented at runtime by the vendored frontend; no vendored file modified).
- **`Sources/App/NppEditorSelfTest.h/.mm`** (new) — 34-check runtime suite on a scratch off-screen editor + 3 live checks on the window's editor (which restore the demo document): text round-trips incl. UTF-8 byte-vs-char accounting ("wörld"), full undo/redo state machine, batch grouping (one undo removes two grouped appends), selection/word-expand/char-and-line counts/multi-selection sums, C0 filter (synthesized Ctrl+G `keyDown:`, `insertText:` U+0001/U+007F strip, `noInputC0=NO` passthrough), notification bridge (`SCN_MODIFIED` observed after `SC_MODEVENTMASKALL`).
- **`Sources/App/AppDelegate.mm`** — editor instance is now `NppEditorView`; minimal system menu bar gains a standard Edit menu (Undo ⌘Z, Redo ⇧⌘Z, Cut/Copy/Paste, Delete, Select All ⌘A) whose enablement is driven automatically by the frontend's `validateUserInterfaceItem:` (macOS equivalent of `checkUndoState()`/`checkClipboard()`).

**Debug story (recorded for future phases):** an ObjC exception (`unrecognized selector` — `canUndo` lives on `SCIContentView`, not the outer `ScintillaView`) thrown inside `applicationDidFinishLaunching` is caught by AppKit's notification dispatch and *not printed to stderr* — the app kept running silently with no clue in the console. Diagnosis path: `sample` showed the run loop idle (so no hang) → temporary `@try/@catch` revealed the exception. Lesson: wrap new runtime-check entry points in `@try/@catch` while developing. Also learned: Scintilla caret positions must be UTF-8 character boundaries (a caret mid-`ö` changes `SCI_WORDSTARTPOSITION` results — same on Windows); `SCI_CLEARSELECTIONS` leaves one empty selection; `SCI_SETTEXT` is itself undoable (Windows clears the stack after load — tests must too).

**Files created/changed:** `Sources/App/NppEditorView.{h,mm}` (new), `Sources/App/NppEditorSelfTest.{h,mm}` (new), `Sources/App/AppDelegate.mm`.

**Verification:**
- `tools/build_and_screenshot.sh phase6` → `** BUILD SUCCEEDED **`.
- Console: `NppEditorView self-test: ALL 37 checks passed ✅` (plus NppCore 35/35 and the Phase 3 lexer check still green).
- `qa/phase6/screenshot.png` — demo document visually intact after the live checks (self-restoring), caret visible at end of document.
- Host repo `git status` still clean.

**Known gaps (by design):** the Windows `wndProc`'s multi-caret-DEL special case (EOL-aware delete across selections, `ScintillaEditView.cpp:706+`) and the `SCI_GETSELTEXT`-adjacent clipboard helpers land with the editing-features phases (30–34) since they depend on Preferences (`_columnSel2MultiEdit`, Phase 43). Full `configureSciEdit()` (margins/caret/fold/colors 1:1) is the next phase (7). The `noInputC0` Preferences toggle UI arrives in Phase 43.

---

## Phase 7 — `ScintillaEditView` configuration 1:1 ✅ (2026-11-20)

**Scope:** Port the Windows editor *configuration* 1:1: the static block in `ScintillaEditView::init()` (`ScintillaEditView.cpp:395-478`, "configureSciEdit"), the `Notepad_plus::configView()` startup sequence (`Notepad_plus.cpp:353-460`), `performGlobalStyles` (`cpp:3177-3385`), the `defineDocType` global-styles head/tail (`cpp:1753-1759`, `2158-2178`, `1003-1007`) and the margin/marker/caret/colour helpers, so the app opens with the exact Windows factory look: line-number + symbol + change-history + fold margins, BOX fold markers with the factory colours, bookmark/hide-lines RGBA marker images, Courier New 10 default style, E8E8FF current-line hilite, 8000FF caret, C0C0C0 selection, dithered fold margin.

**NppCore additions (portable data/logic):**
- `NppColors.h` — `COLORREF` semantics + `RGB()` constexpr + the named colours (`grey`, `liteGrey`, `veryLiteGrey`, `darkGrey`, `orange`, …) from `PowerEditor/src/ScintillaComponent/colors.h`. **Key finding:** Scintilla's colour messages are COLORREF byte-order (`0x00BBGGRR`) on *all* platforms (`ColourRGBA::GetRed()` = low byte; the Cocoa frontend feeds that straight into `CGColor`), so every ported COLORREF constant passes through unchanged.
- `NppScintillaViewParams.h` — `ScintillaViewParams` struct verbatim with the Windows defaults (`Parameters.h:902-972`): line-number margin on + dynamic width, bookmark/indent-guide/scroll-beyond/multi-selection on, folder style BOX, line hilite HILITE, wrap SAME, padding 0, zoom 0, border edge on. Phase 43 replaces the default instance with the config.xml-loaded one.
- `NppGlobalStyles.{h,cpp}` — the factory style model: `NppStyle`/`NppStyleArray`/`NppGlobalOverride` + the 53-entry `<GlobalStyles>` seed table compiled from `stylers.model.xml` (this reference version ships no `.theme` files; Windows seeds the same values from the model XML at first run). Colour attrs use `hexToColorref` (RRGGBB→COLORREF swap). Phase 37 swaps in XML/theme loading.
- `NppCommon.{h,cpp}` — `nbDigitsFromNbLines` (`MISC/Common/Common.cpp`) verbatim.
- `NppConstants.h` — extended: `FontStyle`, `STYLE_NOT_USED`, `COLORSTYLE_*`, `MARK_*`, `folderStyle`/`lineWrapMethod` enums, `SC_MARKNUM_HISTORY_*` usage.

**NppEditorView (App side):**
- Constants: `NB_FOLDER_STATE`, `MARK_BOOKMARK/HIDELINESBEGIN/HIDELINESEND`, `URL_INDIC`, `FINDDLG_HIGHLIGHT_INDIC`, `NppMarginNumber` enum; `_markersArray` (`cpp:90-96`) verbatim (diff-verified token-for-token); `g_nonPrintingChars`/`g_ccUniEolChars` tables verbatim (already UTF-8 `const char*`); `NppRgbaIcons.h` byte-identical (diff-verified) bookmark/hidelines bitmaps.
- `configureEditor` — init-block port: idle styling ALL, fold/symbol/change-history margin masks + widths, history-modified marker orange, bookmark alpha 70, hidden-lines element colour, RGBA marker images (14px variants — Windows' 18px branch is DPI≥150%-only and macOS logical points have no DPI scaling: documented Tier-3), mouse-sensitive margins, fold flags, scroll-width tracking, the 11 smart-highlight/find indicators (`INDIC_ROUNDBOX`+alpha 100+under), default mod-event mask (`Parameters.h:2010`).
- `applyScintillaViewParams` — `configView()` sequence in Windows order, incl. the `NPPM_INTERNAL_*` re-sends ported inline at their Windows positions (caret width 1→CARETSTYLE_LINE, edge-multiset clear+NONE, multi-selection, `SCI_SETADDITIONALSELECTIONTYPING`, virtual space, `SC_MULTIPASTE_EACH`+`SC_MULTIAUTOC_EACH`, rectangular switch, automatic fold, padding, `SCI_STYLESETCHECKMONOSPACED`, undo selection history).
- `applyGlobalEditorStyles` — `defineDocType` head (`STYLE_DEFAULT` forced `COLORSTYLE_ALL` + `SCI_STYLECLEARALL`) + tail (indent-guide/brace-light/brace-bad via `setStyle:`, line-number via `setSpecialStyle:`). `setLexerCommonProperties` — `defineDocType` tail `cpp:1003-1007` (`fold=1`, `fold.compact=0`, `fold.html=1`, `fold.hypertext.comment=1`) — without it the lexer never assigns fold levels and the fold margin stays empty.
- `performGlobalStyles` — full port incl. the intentional fg/bg swap in `nppGetFoldColor` (`cpp:4649`), the missing-style fallback colours, fold marker definitions, change-history markers + insertion/deletion indicators, URL-hover indicator, WS symbol colour, and `setCRLF:-1`/`setNpcAndCcUniEOL:-1`.
- Helpers verbatim: `setStyle:` (GlobalOverride pass-through), `setSpecialStyle:` (`isInFontList()`→`NSFont fontWithName:`, fallback `DEFAULT_FONT_NAME "Courier New"` — ships with macOS), `setElementColour:` (`|0xFF000000`), `showMargin:shown:` (16/14/3 widths), `updateLineNumbersMargin:`, `updateLineNumberWidth` (dynamic: widest visible line, min 3 digits; static: doc lines, min 4), `setMakerStyle:`, `defineMarker:…`, `showIndentGuideLine:` (LOOKBOTH; python-doc branch documented for Phase 36), `wrap:`, `setWrapMode:`, `showEOL:`, `showWSAndTab:`, `setWhitespaceSize`, `showWrapSymbol:`, `setBorderEdge:` (WS_EX_CLIENTEDGE → `NSScrollView.borderType` bezel), `setCRLF:`/`setNpcAndCcUniEOL:` (Windows `L"\x0d"` wchar keys == UTF-8 `"\x0d"` — documented byte trick).
- Notification bridge: `SCN_PAINTED` → `updateLineNumberWidth` inside `-notification:` — the per-view `notifyView->updateLineNumberWidth()` of `NppNotification.cpp:600`, so every editor recomputes the dynamic line-number width on scroll/resize/fold like Windows.

**AppDelegate:** provisional Menlo-12 styling replaced by the real sequence — editor joins the window content first, then `configureEditor` + `applyScintillaViewParams` (the Windows order assumes an already-sized Scintilla child window; `SCI_LINESONSCREEN` must be non-zero for the dynamic width), then the lexer demo + `setLexerCommonProperties` before `COLOURISE`.

**Debug stories (recorded for future phases):**
1. **Colour returns are sign-extended** — `ColourRGBA::AsInteger()` returns `int` (`Geometry.h:235`), so `SCI_GETELEMENTCOLOUR`-style getters sign-extend the 32-bit colour on *every* platform (Win64 included). Windows code reads them as `COLORREF`; ported tests must compare `(unsigned int)`.
2. **`-getLexerProperty` is a vendored trap** — it sends `Message::SetProperty` with a *null* value (`ScintillaView.mm:1975`), wiping the property and raising on the nil return; the exception was swallowed by AppKit (again) and the app ran on silently. Read back with `SCI_GETPROPERTY` directly.
3. **`SCI_SETPROPERTY` needs a lexer** — stored in the lexer state; a null-lexer document silently ignores it (`ScintillaBase.cxx:707`). Property assertions therefore live in the *live-editor* checks, not the scratch editor.
4. **The dithered fold margin is native** — `MarginView.cxx:147-165` paints the fold margin as a 2px dither of `foldmarginColour`/`foldmarginHighlightColour` in shared engine code; Windows shows the identical pattern. Not a port bug.
5. **Layout timing** — the Cocoa frontend only calls backend `Resize()` from `-[setFrame:]` on an *actual* frame change; an off-screen test host window needs a forced frame change (or it has zero visible lines and `updateLineNumberWidth` computes nothing). `-[NSWindow display]` + a short run-loop spin then fires `SCN_PAINTED` synchronously for the post-config recompute.
6. **QA harness** — `pkill -x "Notepad++"` silently fails (regex metacharacters; use `pkill -f "MacOS/Notepad\+\+"`); the screenshot tool must pick the largest *on-screen* window and capture its bounds *before* `AXRaise` (raising reorders the front-to-back AX window list, so a post-raise `window i` lookup can hit a different window).

**Files created/changed:** `NppCore/include/NppColors.h`, `NppScintillaViewParams.h`, `NppGlobalStyles.h`, `src/NppGlobalStyles.cpp`, `NppCommon.h/.cpp` (new), `NppCore/include/NppConstants.h` (extended); `Sources/App/NppRgbaIcons.h` (new), `NppEditorView.h/.mm` (extended), `NppEditorSelfTest.h/.mm` (`NppEditorConfigSelfTest`), `AppDelegate.mm`; `tools/build_and_screenshot.sh` (window selection).

**Verification:**
- `tools/build_and_screenshot.sh phase7` → `** BUILD SUCCEEDED **`, zero warnings.
- Console: `NppCore self-test: ALL 35 checks passed ✅` · `NppEditorView self-test: ALL 87 checks passed ✅` (37 Phase-6 + 45 config + 5 live incl. fold-header-level and fold-property checks).
- `qa/phase7/screenshot.png` — Windows factory look confirmed: grey-on-E4E4E4 line numbers (dynamic width 8+3·w8), E0E0E0 symbol margin, dithered fold margin with ⊖ toggle + fold line + corner tail on the `main()` block, dotted indent guide, E8E8FF current-line hilite, Courier New 10.
- Host repo `git status --porcelain` clean.

**Known gaps (by design):** margin-click fold/bookmark handling (`marginClick`) arrives with the fold/bookmark phases (30+); the python-doc `LOOKFORWARD` branch of `showIndentGuideLine:` and the per-language `defineDocType` body land in Phase 36; dark-mode border-edge branch in Phase 55; `_defaultCharList` capture Phase 25; `ScintillaViewParams` instance stays factory-default until config.xml loading (Phase 43).

## Phase 8 — `Buffer` data model ✅ (2026-11-20)

**Scope:** Port `PowerEditor/src/ScintillaComponent/Buffer.h/.cpp` — the document model (`Buffer`: encoding/`UniMode`, EOL, user/file read-only, language + UDL name, dirty/status/timestamp state, backup & unsync flags, per-view `Position`/fold-state referees, tab-name normalization + compact label, large-file feature gates) and the `FileManager` basics (`init` scratch-doc setup, buffer-change notification plumbing, `docLength`, `removeHotSpot`, trivial accessors). `FileManager`'s buffer-set machinery (create/close/load/save/backup) is Phase 9 + 19–24; `checkFilesystemChanges` and the rest land there.

**Key porting decisions (recorded for all later phases):**
- **`std::wstring` stays `std::wstring`.** Windows `wchar_t` is UTF-16; macOS is UTF-32. Ported code that copies/compares/positions strings is unchanged; `NppCommon` provides `string2wstring`/`wstring2string` (UTF-32 ↔ UTF-8) at OS boundaries. One documented semantic delta: a non-BMP char counts 1 unit here vs 2 on Windows (affects only label-truncation lengths). Chosen over UTF-8 strings to keep every future phase (Parameters, BufferSet, Finder…) 1:1-diffable.
- **FILETIME kept as the timestamp representation** (`NppFileTime` = 100-ns ticks since 1601 UTC, `NppFileStatus.h`), fed by POSIX `stat()` (`st_mtimespec`/`st_birthtimespec`/`st_atimespec`). `CompareFileTime`→`nppCompareFileTime` verbatim; session.xml timestamps stay byte-compatible with the Windows format (data-format interchange constraint). `getFileAttributesExWithTimeout`'s worker-thread/timeout wrapper is dropped — it exists only because Win32 network-drive access can hang; POSIX `stat` cannot (the network-issue log branch it feeds is inert: flag off by default, no UNC paths; `PathIsNetworkPath`→false, documented Tier-3).
- **`ScintillaEditView` becomes an abstract seam** (`NppScintillaEditView.h`): identity pointer + `virtual execute(int Msg, uptr_t, sptr_t)` + `getCurrentDocLen()`. NppCore gets `Scintilla.h` *constants* only (pure C header added to its search path) — no engine dependency. The App layer implements it with a thin adapter over `NppEditorView` (wired for real in Phase 9; the Phase-8 tests use a fake engine).
- **`Notepad_plus*` back-pointer → `NppNotepadPlusHost`** abstract host (`NppNotepadPlusHost.h`): `notifyBufferChanged(buf, mask)`; App installs itself via `FileManager::setHost`-style init (Phase 11+); null host = notifications dropped (matches Windows' pre-init `_canNotify=false` window).
- **`NppParameters` god-singleton → `NppAppDefaults` seam** (`NppAppDefaults.h`): the *types* Buffer reads (`NewDocDefaultSettings`, `LargeFileRestriction`, `Lang`, `Position`, `MapPosition`) ported verbatim from `Parameters.h` with inline Windows defaults; one mutable singleton holds factory values. Replacement schedule: config.xml → Phase 21, Preferences UI → Phase 43, langs.model.xml → Phase 35 (the `nppLangFromExt`/`nppUserDefinedLangNameFromExt`/`nppGetLangFromIndex` stubs), RTL locale → Phase 58.
- **`LangType` enum** ported verbatim into `NppConstants.h` (Windows defines it in `Notepad_plus_msgs.h`; the enum is core data, the plugin messages come later).
- **Win32 file-name APIs → `NppCommon` helpers**: `PathFindFileName`/`PathFindExtension` (pointer-into-buffer contract preserved), `PathCompactPathEx` (character-count truncation vs Windows pixel-width — documented Tier-3; result ≤ `cchMax-1` incl. NUL contract kept), `PathIsNetworkPath` (→false), `pathAppend` (`'/'` separators), `trim`/`writeLog` verbatim/POSIX, `_wcsicmp` ASCII-fold (all call sites compare ASCII file names).
- **Windows-only, deferred (documented in Buffer.h):** `setHideLineChanged` (view callbacks, fold/hide phases 30+); monitoring `HANDLE` event → FSEvents port Phase 22 (flag ports 1:1); WoW64 fs-redirection retry block dropped (32-bit-Windows-only); `EolType::osdefault` = unix on macOS (per-platform enum value, documented in NppConstants.h).

**NppCore files:** `include/Buffer.h`, `src/Buffer.cpp` (new — full `Buffer::` implementation + `FileManager` init/dtor/notify/docLength/removeHotSpot/accessors); `include/NppFileStatus.h`, `src/NppFileStatus.cpp`; `include/NppAppDefaults.h`, `src/NppAppDefaults.cpp`; `include/NppScintillaEditView.h`, `include/NppNotepadPlusHost.h` (new); `include/NppCommon.h` + `src/NppCommon.cpp` (string/path/log helpers); `include/NppBaseTypes.h` (`sptr_t`/`uptr_t`, `_wcsicmp`); `include/NppConstants.h` (`LangType`, `NPP_CP_DOS_437`, `NPP_STYLING_FILESIZE_LIMIT_DEFAULT`, `NB_LIST`, `nppLogNetworkDriveIssue`, `langNameLenMax`); `include/NppCore.h` (status).

**Verification:**
- `tools/build_and_screenshot.sh phase8` → `** BUILD SUCCEEDED **`, zero warnings (also fixed two pre-existing warnings: `@selector(undo:)`→`NSSelectorFromString` responder-chain actions; `-Wdeprecated-declarations` pragma around the only fabricated-`NSEvent` test call).
- Console: `NppCore self-test: ALL 35 checks passed ✅` · **`NppBuffer self-test: ALL 112 checks passed ✅`** (new `NppBufferSelfTest.{h,cpp}`: FILETIME/stat bridge, path/string helpers, factory defaults, notification masks per setter, special-file-name→language table, full DOC_REGULAR↔DOC_MODIFIED↔DOC_DELETED lifecycle on real temp files incl. R/O-bit + monitoring + grave + reload, referees/positions/fold-states, large-file gates, FileManager init/docLength/removeHotSpot via fake engine) · `NppEditorView self-test: ALL 87 checks passed ✅` · lexer check OK.
- `qa/phase8/screenshot.png` — unchanged UI (core-logic phase) still Windows factory look.
- Host repo `git status --porcelain` clean.

**Test bug found during the phase (kept as lesson):** `PathCompactPathEx`'s `cchMax` counts the terminating NUL — first implementation computed the tail from `cchMax` instead of `cchMax-1` and produced a 9-char label for `len=8`; caught by the new self-test.

**Known gaps (by design):** `_id` is assigned by `FileManager` after construction (friend) — tests pass `BUFFER_INVALID`; `Buffer::docLength()`/`getID` become meaningful when Phase 9 registers buffers; `_referees` views arrive with the split-view phases (9–10); language-from-extension table Phase 35; config.xml-backed settings Phase 21/43.

## Phase 9 — `BufferSet` / FileManager buffer machinery ✅ (2026-11-20)

**Scope:** The buffer set — this reference has no separate `BufferSet` class; the pipeline item maps to `FileManager`'s buffer machinery in `Buffer.cpp` plus the view-side membership (`ScintillaEditView`'s buffer members). Ported: `checkFilesystemChanges`, `addBufferReference`, `closeBuffer` (reference-driven dealloc + `SCI_RELEASEDOCUMENT`), `nextUntitledNewNumber` (invisible-referee number reuse), `newEmptyDocument` (SCI_CREATEDOCUMENT + UDL-validation fallback), `bufferFromDocument`, `getBufferFromName`, `getBufferFromDocument`, `getFileNameFromBuffer`, `createEmptyFile`; view side: `attachDefaultDoc`, `bufferUpdated`, `restyleBuffer`, `foldAll`, `_currentBuffer`/`_currentBufferID`/`_isMainEditZone`. First real app wiring: the window's editor document is now a `Buffer` ("new 1") attached via the Windows boot path, and the window title derives from it.

**Deferred (documented at the declarations):** `newPlaceholderDocument` (its "file inaccessible" message box needs the dialog phases; driven by session.xml = Phase 23); `loadFile`/`reload*`/`saveBuffer`/`backup*`/`deleteFile`/`moveFile` + search-doc fill (Phases 19–24/47); `Notepad_plus::loadBufferIntoView`/`removeBufferFromView`/`activateBuffer` tab-order logic (Phases 10–11 — FileManager's `_buffers` order *is* the tab order, as on Windows); `hideMarkedLines` inside `foldAll(expand)` (30+); CJK `_codepage` branch inside `bufferUpdated(BufferChangeUnicode)` (58).

**Seam extensions:**
- `ScintillaEditView` abstract seam + `isVisible()` (Windows `WinControls/Window.h:85` virtual `IsWindowVisible`) — used by `nextUntitledNewNumber`/`getBufferFromName`.
- `NppNotepadPlusHost` + `getCurrentBuffer()`/`getInactiveBuffer()` — the two view-resolution queries `checkFilesystemChanges` needs; `getInactiveBuffer()` returns nullptr exactly when Windows' `viewVisible(otherView())` is false (2nd view arrives Phase 10).
- `NppAppDefaults`: `nppGetNbUserLang()`/`nppUserLangNameFromIndex()` (UDL table, Phase 39 — zero entries = fresh-install Windows path) and `nppLocalizedStr(id, default)` (NativeLangSpeaker dictionary, Phase 58 — returns the English default).
- `NppBaseTypes.h`: `_wtoi` (wcstol, same 0-on-garbage contract).

**App-side first real wiring (the seams from Phase 8 now carry live traffic):**
- `NppEditorViewEngine` (`NppEditorView.mm`) — C++ adapter implementing the abstract `ScintillaEditView` seam over the view: `execute()` → `-execute:withW:withL:`, `isVisible()` → window visibility. Held in a `unique_ptr` ivar, handed to NppCore wherever Windows passes `ScintillaEditView*` (`FileManager::init`, `addBufferReference`, referees).
- Hidden scratch editor (`AppDelegate._scratchEditor`) = Windows' `scratchTilla` (a real Scintilla view that never joins a window → `isVisible()` false, matching `IsWindowVisible`).
- `NppAppBufferHost` implements `NppNotepadPlusHost`: `notifyBufferChanged` fans out to `bufferUpdated` (Windows `Notepad_plus.cpp:6815` order — sub view/tab bar/status bar join their phases) and refreshes the window title on `BufferChangeFilename`; `getCurrentBuffer` → editor's buffer; `getInactiveBuffer` → nullptr until Phase 10.
- Boot order mirrors Windows `initScintilla`: `configureEditor` (view static block) → `FileManager::init(host, scratch)` → `isMainEditZone = YES` → `attachDefaultDoc` (ADDREFDOCUMENT + `bufferFromDocument` + `addBufferReference` + `bufferUpdated(BufferChangeMask)`) → `applyScintillaViewParams` (configView) → demo lexer/text land in the *buffer's* document (same document object — screenshot unchanged, title "new 1 - Notepad++" now derived from the buffer).
- `bufferUpdated` ported verbatim: language → (partial) defineDocType + `foldAll(expand)`; lexing → `restyleBuffer` (CLEARDOCUMENTSTYLE + COLOURISE + needsLexing=false); format → `SCI_SETEOLMODE`; readonly → `SCI_SETREADONLY`; unicode → `SCI_SETCODEPAGE` (CP_ACP → 0, unicode → `SC_CP_UTF8`; CJK branch documented for Phase 58).

**Windows invariant recorded:** `nextUntitledNewNumber` dereferences `_referees[0]` of every untitled buffer in `_buffers` — safe because Windows references each new buffer via `loadBufferIntoView` before the next creation; the port keeps the invariant (self-test obeys it, comment in `NppBufferSelfTest.cpp`).

**Singleton note recorded:** the FileManager singleton is `init()`ed twice at startup — the NppCore self-test (fake engine, leaves `_nbBufs == 0`) then `AppDelegate` with the real scratch view + host before any other FileManager use.

**Verification:**
- `tools/build_and_screenshot.sh phase9` → `** BUILD SUCCEEDED **`, zero warnings.
- Console: `NppCore self-test: ALL 35 ✅` · **`NppBuffer self-test: ALL 140 ✅`** (112 + 28 new: numbering incl. invisible-referee reuse, getBufferFromName case-insensitivity + referee visibility, closeBuffer dealloc + document release via fake engine, UDL fallback path, aux-zone invisible title, `createEmptyFile` round-trip, dirty counting, `checkFilesystemChanges` both paths through the host seam) · `NppEditorView self-test: ALL 90 ✅` (87 + 3 live: editor backed by the registered "new 1" buffer with derived title, `buffer->docLength()` round-trip through the **real** scratch view, scratch `isVisible()` false + `getBufferFromName` finds the live buffer).
- `qa/phase9/screenshot.png` — unchanged Windows-factory look (expected: model-phase, no visual change).
- Host repo `git status --porcelain` clean.

**Known gaps (by design):** buffer↔view tab management (`loadBufferIntoView`/`activateBuffer`/`duplicateBuffer`-clone) lands with the split view (10) and shell/tab bar (11/15); dirty tracking from `SCN_MODIFIED` arrives with the mod-event wiring (15/16 use it); file-I/O paths Phase 19–24.

## Phase 10 — Dual view & split ✅ (2026-11-20)

**Scope label corrected:** the pipeline said "Ctrl+Tab view switch" — on Windows **F8** is `IDM_VIEW_SWITCHTO_OTHER_VIEW` "Focus on Another View" (`Parameters.cpp:360`, `Notepad_plus.rc:819`); Ctrl+Tab is `IDC_NEXT_DOC` (document cycling — arrives with the tab bar, Phase 15). This phase ports the F8 semantics.

**What was ported:**
- `NppDocTabModel` (`NppCore`) — the data half of `DocTabView`+`TabBar`/`TabBarPlus` (`addBuffer`/`closeBuffer`/`deletItemAt`/`setBuffer`/`getIndexByBuffer`/`getBufferByIndex`/`activateBuffer`/`activeBuffer`/`findBufferByName`/`exchangeTabItemData`/`tabToStart`/`tabToEnd`). Windows stores tab membership *inside the Win32 tab control* (TCITEM lParam + TCM_GETCURSEL); macOS has no Win32 tab control, so membership lives in this model and the Phase-15 tab-bar UI will render it. Win32 auto-selection semantics mirrored: first insert selects, removing the current tab selects the right neighbour (left when last), empty control → cursel -1.
- `NppViewManager` (`Sources/App/`) — the App-layer view machinery of `Notepad_plus` (the members/methods live on Notepad_plus itself, which is App code): `_mainDocTab`/`_subDocTab` + swapped `_pDocTab`/`_pNonDocTab`/`_pEditView`/`_pNonEditView` pairs, `_activeView`/`_mainWindowStatus` (init `MAIN_VIEW`/`WindowMainActive`, `Notepad_plus.cpp:300`). Verbatim ports: `switchEditViewTo` (:5039, std::swap switcheroo), `viewVisible` (:4846), `showView` (:4813), `hideView`/`hideCurrentView` (:4856/:4851), `canHideView` (:4900), `isEmpty` (:4909), `loadBufferIntoView` (:4923, incl. the clean-single-doc flicker-free substitution), `removeBufferFromView` (:4962), `activateBuffer(whichOne,force)` (:5264), `doClose` (NppIO.cpp:852 reduced — deferred parts each commented, none reachable today), `docGotoAnotherEditView` (:5180, incl. the caret-position copy + pinned `tabToStart`), `notifyBufferActivated` (:7025), `syncZoom` (:5940), `focusOnAnotherView` (NppCommands.cpp:3568).
- `NppEditorView` Phase-10 additions: `defineDocTypePartial:` (global styles head/tail + demo cpp lexer install — moved out of AppDelegate so `STYLECLEARALL` can no longer wipe the demo colors on doc switch), `activateBuffer:force:` (save/restore position around `SCI_SETDOCPOINTER`), `saveCurrentPos`/`restoreCurrentPos*` + `getCurrentFoldStates`/`syncFoldStateWith`/`fold:mode:notify:`/`isFolded:` (ScintillaEditView.cpp:2210–2454/2654), `maintainStateForNpc`/`showNpc:`/`showCcUniEol:`, `isWrap`/`scrollColumn:line:`, `grabFocus`, `nppSharedSvp()`, `SCN_PAINTED` → `restoreCurrentPosPostStep` (NppNotification.cpp:577), `becomeFirstResponder` → focus notification, `bufferUpdated(Language)` → `defineDocTypePartial`.
- Zoom sync: `SCN_ZOOM` observer → `setWhitespaceSize` + `_zoomSync` propagation to the other view (NppNotification.cpp:512), `IDM_VIEW_ZOOM_SYNC` toggle (NppCommands.cpp:2786) on `nppSharedSvp()._zoomSync`.
- Layout: one vertical `NSSplitView` (divider horizontal) with a main + sub pane. Hidden == **detached**: at startup only the main pane is in the splitter (Windows: `_subEditView` created but `display(false)`), `showView` attaches the pane + centers the divider, `hideView` detaches it — the AppKit equivalent of Windows attaching/detaching the sub splitter window. A one-subview `NSSplitView` draws no divider and fills the frame (Windows single-view layout), and the detached editor reports `isVisible()` false through the seam (no window == `IsWindowVisible` false on the hidden child). Keeping a `.hidden` pane *inside* the split view was tried and rejected: the divider stays drawn and `setPosition:` re-shows a collapsed pane.
- View menu with the exact Windows labels: "Move/Clone Current Document > Move to Other View / Clone to Other View" (`Notepad_plus.rc:781-786`), "Focus on Another View" (F8, :819), "Zoom > Synchronize Across Views" (:778), enablement = `dynamicCheckMenuAndTB` (`!curBuf->isInaccessible()`, :2828-2829).
- Boot order now mirrors `Notepad_plus::init` exactly: window shown **before** `attachDefaultDoc` (so the main view is a visible referee → main doc "new 1", sub doc "new 2"), scratch editor also attaches its default doc (Windows `scratchTilla::create` → `attachDefaultDoc`, ScintillaEditView.cpp:528) → **3 buffers at startup** (invisible scratch title + new 1 + new 2), then `loadBufferIntoView`×2 + `activateBuffer`×2 (Notepad_plus.cpp:944-947).

**Platform mapping decisions (details in PLATFORM_MAPPING.md):**
- Focus follows first responder: the inner `SCIContentView` posts `nppEditorFocusNotification` on `becomeFirstResponder`; the manager maps that to `switchEditViewTo` — the Cocoa equivalent of `Notepad_plus::notify()` switchEditViewTo-ing on hwnd notifications (NppNotification.cpp:155-157).
- `NppEditorViewEngine::isVisible()` = window visible **and** `!isHiddenOrHasHiddenAncestor` — the detached sub pane's editor has no window, so it reports invisible through the seam, matching `IsWindowVisible` on the hidden Windows child (its "new 2" is therefore *not* findable by `getBufferFromName`, exactly like the hidden Windows referee).
- NSSplitView caveat found while QA-ing: a `.hidden` pane kept *inside* the split view leaves the divider drawn mid-frame, and `setPosition:ofDividerAtIndex:` **un-hides** a collapsed pane on the next layout pass — hence the detach/attach design (the divider is only positioned in `showView`, which also matches Windows, where the splitter position only matters once both views show).

**Verification:**
- `tools/build_and_screenshot.sh phase10` → `** BUILD SUCCEEDED **`, zero warnings.
- Console: `NppCore self-test: ALL 35 ✅` · **`NppBuffer self-test: ALL 158 ✅`** (140 + 18 new `NppDocTabModel` checks: dup/invalid add, first-tab auto-select, index lookups, activate present/absent, exchange + range guard, tabToStart/tabToEnd, findBufferByName, deletItemAt auto-select right/left, closeBuffer reselect + empty, setBuffer substitution + guard) · `NppEditorView self-test: ALL 99 ✅` (90 + 9 live dual-view checks: clone shares the buffer + substitutes clean "new 2", focus switches the active view both ways, zoom sync propagates, move collapses the source pane, `isEmpty`, layout restore).
- `qa/phase10/screenshot.png` — unchanged factory look; `qa/phase10-split/screenshot.png` (`NPP_QA_SPLIT=1` = programmatic "Clone to Other View") — split view, both panes render the same buffer with margins/folding/highlighting.
- Host repo `git status --porcelain` clean.

**Known gaps (by design):** tab-bar UI + Ctrl+Tab doc cycling + `beSwitched` user-dialog rebinding → Phase 15/39; dirty-prompt on close lives at `IDM_FILE_CLOSE` → Phase 11; snapshot mode (24), reload (20), document-map/monitoring/doc-list panel (45), plugins (47), styleMRU (43), autocomplete (27), smartHighlighter (26) — each deferred with a comment at its Windows call site.

## Phase 11 — In-window Windows-style menu bar + File menu ✅ (2026-11-20)

**What was ported:**
- `NppMenuBarView` (`Sources/App/`) — the locked Phase-0 design: Notepad++'s menus live *inside* the window on Windows (`::SetMenu` + `IDR_M30_MENU`, `Notepad_plus.rc:443+`); the macOS system menu bar cannot reproduce the 13-menu layout/labels/enablement, so the bar is a custom NSView strip under the title bar. All 13 top-level titles in rc order: File Edit Search View Encoding Language Settings Tools Macro Run Plugins Window `?` (the rc's `POPUP "&?"` IS the Help menu in this version; the trailing "＋/▼/✕" title-bar items are the Windows-11 custom-caption extras — macOS keeps its native title bar, documented delta). Click → `NSMenu popUpMenuPositioningItem:` (the `TrackPopupMenu` counterpart); hold-and-slide along the bar opens neighbouring menus via a local event monitor + `cancelTracking` (Windows menu-bar behaviour); active-title gray highlight (Windows, not macOS blue).
- `NppCommandDispatcher` — the `Notepad_plus::command(int)` port (`NppCommands.cpp:157`): one IDM_ switch, every menu item's `tag` = its Windows `IDM_*` (the "menu id == command id" identity), target-action → `command:`. Implemented commands: `IDM_FILE_NEW` → `fileNew` (NppIO.cpp:2416 verbatim: `newEmptyDocument` + `loadBufferIntoView(dontClose=YES)` + `switchToFile` — `switchToFile` itself ported verbatim to `NppViewManager`, Notepad_plus.cpp:5995), `IDM_FILE_CLOSE` → `fileClose` (NppIO.cpp:1139: cloned-buffer check, untitled+empty skip, dirty → `doSaveOrNot` prompt, `doClose`; the prompt's YES branch aborts while `fileSave` is Phase 19), `IDM_FILE_EXIT` → `performClose` (WM_CLOSE; full quit/session flow Phase 21), plus the Phase-10 `IDM_VIEW_*` quartet. Commands of later phases are explicit stub cases naming their phase — the switch mirrors the Windows shape.
- `doSaveOrNot` single-file branch (Notepad_plus.cpp:2612-2620) — verbatim English strings `Save file "$STR_REPLACE$" ?` / title "Save" through a Yes/No/Cancel `NSAlert` (`MB_YESNOCANCEL|MB_ICONQUESTION|MB_APPLMODAL` → app-modal warning alert; macOS has no question-icon style — documented approximation; localization Phase 58).
- File menu 1:1 with `Notepad_plus.rc:445-486`: all 23 entries in order incl. the "Open Containing Folder" and "Close Multiple Documents" submenus, separators at the rc positions, labels with `&` mnemonics stripped. Runtime recent-file insertion (`LastRecentFileList::initMenu`, Notepad_plus.cpp:682) joins Phase 21.
- Enablement — `dynamicCheckMenuAndTB` (Notepad_plus.cpp:2771-2829) ported into `validateMenuItem:` (AppKit's `WM_INITMENUPOPUP` moment): SAVE←isCurrentDirty, SAVEALL←isSeveralDirty(buffer-set scan), DELETE/OPEN_CMD/OPEN_POWERSHELL/OPEN_FOLDER/RELOAD/CONTAININGFOLDERASWORKSPACE←isFileExisting, OPEN_DEFAULT_VIEWER←isFileExisting&&association, SAVEAS/RENAME←!isInaccessible, GOTO/CLONE←!isInaccessible, ZOOM_SYNC check mark. New NppCore seam: `nppDoesFileExist`/`nppDoesDirectoryExist` (Common.cpp:2240 on `nppGetFileAttributesEx`; the network-timeout thread dropped as documented). `isAssoCommandExisting` (HKCR registry) → native `NSWorkspace URLForApplicationToOpenURL` equivalent.
- Accelerators — the Windows default table (`Parameters.cpp:108-134`) translated (Ctrl→⌘, Alt→⌥, Shift→⇧, VK_F8→\uF70B): items carry them for display (Windows `accelerateMenu` appends the same "\t…" text) and `NppShellContentView.performKeyEquivalent:` consults the same table as a pre-pass — the AppKit slot matching Windows' accelerator check in `run_message_loop` before key dispatch (the in-window menus are not the system menu bar, so AppKit installs no key equivalents itself). ⌘N/⌘O/⌘R/⌘S/⌥⌘S/⇧⌘S/⌘W/⇧⌘W/⌘P/F8 ported; table grows per command phase.
- Window client area: `NppShellContentView` = menu bar strip pinned top + the document split below (Windows client rect under the menu bar). The Phase-10 system-menu "View" bridge was removed; the system bar keeps only the macOS-required App (⌘Q) + responder-chain Edit menus.

**Deferred (documented at the dispatch cases):** Open/Save/SaveAs/SaveCopyAs/SaveAll/Reload + the close-multiple batched prompt loop (Phases 19-20), Rename/Delete (23), Sessions (21), Print (24), Folder-as-Workspace (45), Explorer/cmd/PowerShell → Finder/Terminal native equivalents (20), Alt+F4 (no Cocoa equivalent — ⌘Q in the app menu is the macOS exit, documented delta), Alt-mnemonics (no macOS convention for custom views), panel menus Edit/Search (12), Encoding/Language/Settings/Tools/Macro/Run/Plugins/Window/Help (13).

**Platform deltas found (documented in PLATFORM_MAPPING.md):** AppKit normalizes `keyEquivalentModifierMask` to 0 for function-key characters (Function is implicit in the U+F70B char) — the real F8 dispatch rides the accelerator table, not the item; `NSColor.selectedMenuItemColor` deprecated → Windows-gray highlight via `unemphasizedSelectedContentBackgroundColor`.

**Verification:**
- `tools/build_and_screenshot.sh phase11` → `** BUILD SUCCEEDED **`, zero warnings.
- Console: `NppCore self-test: ALL 35 ✅` · `NppBuffer self-test: ALL 158 ✅` · `NppEditorView self-test: ALL 117 ✅` (99 + 18 new Phase-11 checks: 13 rc-order titles; File menu 23 items + IDM tag sequence + submenu composition; labels + accelerators incl. ⌥⌘S/⇧⌘S masks; View menu items + F8 char + later menus empty; accelerator table incl. "s" disambiguation + extra-modifier/bare-key rejection; IDM_FILE_NEW end-to-end (number reuse "new 2" + tab growth + title); IDM_FILE_CLOSE clean-untitled + neighbour activation; last-clean-untitled stays open (Windows rule); enablement clean/dirty/untitled; zoom-sync check mark).
- `qa/phase11/screenshot.png` — menu bar strip with all 13 menus; `qa/phase11-menu/screenshot.png` (`NPP_QA_MENU=0`) — File dropdown 1:1 incl. correct greyed items; `qa/phase11-split/screenshot.png` — clone split still 1:1 with the bar in place.
- Host repo `git status --porcelain` clean.

**Known gaps (by design):** most dropdowns populate in Phases 12/13; the bar's font/padding is tuned to Windows' visual rhythm, exact metrics differ (Segoe UI 9pt vs system font); menu tracking on macOS closes on outside-click without reopening the hovered menu (Windows reopens on click) — refined with the shell phase if it proves annoying.

## Phase 12 — Edit + Search menus ✅ (2026-11-20)

**What was ported:**
- **Edit menu 1:1** with `Notepad_plus.rc:487-644` — 35 top-level entries (Undo/Redo, Cut/Copy/Paste/Delete, Select All, Begin/End Select pair, 14 popups, Multi-select Undo/Skip, Column block, Read-Only block) with separators at the rc positions; submenu sizes exact: Insert 3, Copy to Clipboard 6, Indent 2, Convert Case to 8, Line Operations 29 (incl. the rc order quirk: "Remove Duplicate Lines" = ANY-duplicates before "Remove Consecutive…"), Comment/Uncomment 5, Auto-Completion 6, EOL Conversion 3, Blank Operations 9, Paste Special 6, On Selection 7, Multi-select All/Next 4+4, Read-Only in Notepad++ 3.
- **Search menu 1:1** with `Notepad_plus.rc:646-741` — 30 top-level entries; submenus Change History 3, Style All Occurrences 5, Style One Token 5, Clear Style 6, Jump Up 6, Jump Down 6, Copy Styled Text 7, Bookmark 10.
- **Accelerators** — the winKeyDefs Edit (`Parameters.cpp:141-236`) + Search (`:251-305`) rows joined the `kAccels` table: ⌘X/⌘C/⌘V (last-entry-wins display like Windows `accelerateMenu`: Cut shows ⌘X not ⇧⌫), ⇧⌘B/⌥⇧B, case family (⇧U/⌥U/⌥⇧U/⌥⌘U/⌥⌘⇧U + ⌘U), ⌘I/⌘J, ⌘⇧↑/↓, ⌥⌘↩/⇧⌥⌘↩, ⌘K/⇧⌘K/⌘⇧Q, autocomplete/calltip family, ⌥C; ⌘F/⇧⌘F, F3/⇧F3/⌘F3/⌘⇧F3/⌥⌘F3/⌥⌘⇧F3, ⌥⌘I, F7, F4/⇧F4, ⌘G, ⌘B/⌥⌘B, ⌘0-5/⇧⌘0-5 jump styles, F2/⌘F2/⇧F2 bookmarks. F-key chars SDK-verified against `NSEvent.h` (F2=U+F705 F3=U+F706 F4=U+F707 F7=U+F70A). Windows-only accels omitted (⌘H/⌘Q/⌘M macOS-reserved, Ctrl+Ins/Shift+Ins — no Insert key, Ctrl+Q): documented deltas.
- **Edit commands** (`NppCommands.cpp`/`ScintillaEditView.cpp` ports, verbatim structure): Undo/Redo (performUndo/Redo), Cut/Copy/Paste/Delete/Select All (Copy/Cut without selection copies/cuts the line via `svp._lineCopyCutWithoutSelection`), Begin/End Select + Column Mode (state on the view: `_beginSelectPosition`/`_beginSelectKind`, mirror of `ScintillaEditView.h:333-335`; check mark + twin greyed via `validateMenuItem:`), Insert Date Time short/long (`GetTimeFormatEx` → `NSDateFormatter`, default order TIME+" "+DATE, `NppAppDefaults` gained `_dateTimeFormat`/`_dateTimeReverseDefaultOrder` = `Parameters.h:806-807`), Copy to Clipboard submenu (`str2Clipboard` → `nppStr2Clipboard`, `pathRemoveFileSpec` POSIX), Indent/Unindent (`doIndent`/`doUnindent` → `setLineIndent`), Convert Case to all 8 (`changeCase`/`caseConvertRange` port — Win32 `CharUpper/CharLower` → `towlower/towupper`), Line Operations: Duplicate Line, Remove Consecutive/Any Duplicate Lines (`removeAnyDuplicateLines` verbatim), Split/Join Lines (EDGE_NONE→wrap width / EDGE_LINE→`textWidth('P')*(edgeCol+1)` / EDGE_MULTILINE→`svp._edgeMultiColumnPos.back()`), Move Line Up/Down (`currentLinesUp/Down`), Insert Blank Line Above/Below (`insertNewLineAbove/BelowCurrentLine`), Sort Lines 14 variants (vendored `Sorters.h` byte-identical + `ISorter` selection + `SortingError` → `messageBoxOk` alert), Comment/Uncomment (`doBlockComment` line-symbol mode verbatim — advanced per-line block mode is L_USER-only → Phase 36; `doStreamComment` standard-lexer branch), EOL Conversion (`convertText` + `enableConvertMenuItems`), Multi-select All/Next/Undo/Skip (**pure Scintilla** — `SCI_MULTIPLESELECTADDEACH/ADDNEXT` + `SCI_DROPSELECTIONN` + `_multiSelectFlag` ivar; the Windows body needs no Finder engine, superseding the earlier Phase-22 deferral note), Read-Only submenu (`setUserReadOnly`, `changeReadOnlyUserModeForAllOpenedTabs` both tab models), Toggle Read-Only Attribute (POSIX mode bits).
- **Search commands**: Go to / Select Matching Braces (`findMatchingBracePos` port), Bookmark engine (toggle/present/next/previous with wrap, clear-all, Cut/Copy/Paste-to(Remove)/Remove/Remove-Non-Bookmarked/Inverse — all 10 submenu items live, `getMarkedLine`/`deleteMarkedline`/`replaceMarkedline`, `markedTextToClipboard`), Style One Token + Jump Up/Down 1-5/0 + Clear Style + Copy Styled Text (indicator runs via `SCI_INDICATORSTART/END`, `SCE_UNIVERSAL_FOUND_STYLE_EXT*`), Copy Styled Text submenu (all 7).
- **`NppEditorView` helpers** (ScintillaEditView ports): `getCurrentLineNumber`, `lastZeroBasedLineNumber`, `getEOLString`, `getLine:`, `getGenericTextAsString:end:`, `replaceTarget:from:to:`, `setLineIndent:indent:`, `beginOrEndSelect:` + beginSelect state, `insertNewLineAbove/BelowCurrentLine`, `currentLinesUp/Down`, `convertSelectedTextToUpperCase/LowerCase/NewerCase:`, `clearIndicator:`, `markedTextToClipboard:doAll:`, `removeAnyDuplicateLines`, `sortLines:toLine:sorter:`, `nppStr2Clipboard`.
- **`NppCore`**: `stringReplace`/`stringTakeWhileAdmissable`/`stodLocale` (`Common.cpp` verbatim) + `Sorters.h` vendored byte-identical + `NppLocaleCompat.h` (Tier-3 compile shim `_locale_t`/`_create_locale`/`_free_locale` → POSIX `newlocale`/`freelocale`).
- **Enablement** (`validateMenuItem:`): `checkUndoState` (SCI_CANUNDO/CANREDO), `checkClipboard` (selection-gated case items + Delete + Redact, paste←SCI_CANPASTE), `checkDocState` (Read-Only enable+check, TOGGLESYSTEMREADONLY state, untitled → greyed), `enableConvertMenuItems` (item matching current EOL format greyed), Begin/End Select check + twin grey.
- **Boot EOL sync** (documented adaptation): after the first `activateBuffer` (which early-returns — `attachDefaultDoc` already assigned the buffer), the view applies the buffer's `SCI_SETEOLMODE`. Invisible on Windows (default buffer format == Scintilla's CRLF document default); macOS maps osdefault→unix (`PLATFORM_MAPPING`), so without the sync the demo document kept CRLF while the buffer said unix, breaking every EOL-derived edit.

**Deferred (documented at the dispatch cases):** Finder-engine commands — Find/Replace/Mark dialogs, Find Next/Prev family, Next/Previous Search Result + Search Results Window (F4/F7), Incremental Search, Style All Occurrences of Token (MARKALL), FindCharsInRange, Remove Empty Lines, Trim*, EOL↔WS, TAB↔Space (Phases 22/31); Paste Special + Copy/Cut Binary (23); Open Selected File/Folder (20); Search-engine web query via `NSWorkspace` (20); Autocomplete/CallTips (27); Change History (26); Smart Highlighting (26); UDL comment engine (36); Sort Lines in Locale (Win32 collation + internal keyDefs table) (13 leftovers); Column Editor/Character Panel/Clipboard History (45); Insert Date Time dialog (22).

**Platform deltas found (documented in PLATFORM_MAPPING.md):** Windows Ctrl→⌘ / Alt→⌥ in the ported accelerator table (F-keys stay F-keys); `accelForCommand` last-entry-wins; `NSMenu itemWithTag:` does not search submenus (Windows `CheckMenuItem`/`EnableMenuItem` MF_BYCOMMAND does); `LayoutLine` clamps wrap width to ≥20 px; Cocoa `SCI_SELECTALL` leaves the caret at the anchor end; `towlower/towupper` for `CharUpper/CharLower`; `newlocale` for `_create_locale`; `NSDateFormatter` for `GetTimeFormatEx`.

**Verification:**
- `tools/build_and_screenshot.sh phase12` → `** BUILD SUCCEEDED **`, zero warnings.
- Console: `NppCore self-test: ALL 35 ✅` · `NppBuffer self-test: ALL 158 ✅` · `NppEditorView self-test: ALL 159 ✅` (117 + 42 new Phase-12 checks; **163** under `NPP_QA_PHASE12=1`, which additionally exercises the 4 clipboard-branch checks — a normal launch never touches the user's pasteboard): Edit 35-entry tag/separator sequence + 14 submenu sizes + Line-Ops rc order + labels/accels (Undo carries NO accel 1:1 — winKeyDefs has no Undo/Redo rows, ⌘Z stays on the responder chain); Search 30-entry sequence + 8 submenu sizes + labels/accels; 10 accelerator-table lookups (F3 family, F4/F7, F2 family, ⌘1/⇧⌘1, ⌥⇧B); live commands on the demo buffer (Undo/Redo, Delete, Select All, Begin/End arm→select→disarm, blank lines, dup+move lines, any/consecutive dedup, split/join via EDGE_LINE column 3, indent ±, five case conversions, sort ±/integer/reverse, bookmark toggle/next-wrap/clear/delete/inverse, matching braces 0↔4 and select [0,5), style-one token + jump down/up + clear, multi-select 2 runs + undo, date-time append, EOL round-trip, R/O toggle + check); enablement flips (undo/redo after `emptyUndoBuffer`, case items on selection, paste←canPaste, EOL format grey-out, Begin/End twin grey); startup-state restoration check (demo text, buffer identity, clean, EOL format, no markers/indicators).
- `qa/phase12/screenshot.png` (baseline) · `qa/phase12-edit/screenshot.png` (`NPP_QA_MENU=1` — Edit dropdown 1:1: Undo bare, Redo greyed, Cut ⌘X, ⇧⌘B, ⌥⇧B, 11 popups with Windows-gray highlight) · `qa/phase12-search/screenshot.png` (`NPP_QA_MENU=2` — Search dropdown 1:1: ⌘F/⇧⌘F, F3 family incl. ⌥⌘⇧F3, F7/F4, ⌘G/⌘B/⌥⌘B, Change History + 6 style/bookmark popups).
- Host repo `git status --porcelain` clean.

**Known gaps (by design):** the greyed items above populate as their phases land (22/23/26/27/31/36/45); Edit menu's "Read-Only Attribute in Windows" label stays verbatim (Windows wording, POSIX mode-bit backend); Find/Replace dialogs' Ctrl→⌘ text will be localized in Phase 58.

---

## Phase 13 — View / Encoding / Language / Settings / Tools / Macro / Run / Plugins / Window / Help menus ✅ (2026-11-20)

**What was ported:**
- **View menu 1:1** with `Notepad_plus.rc:746-871` — 37 top-level entries; popup sizes exact: View Current File in 4 (Firefox/Chrome/Edge/IE), Show Symbol 8, Zoom 5, Move/Clone Current Document 4, Tab 26 (incl. the Apply Color 1-5 + Remove Color block), Fold Level 8, Unfold Level 8, Project Panels 3; F8 "Focus on Another View" joins the rc position.
- **Encoding menu 1:1** with `rc:872-997` — 12 top-level entries (5 "Encode in" radios + "Character sets" popup + separator + 5 "Convert to"); Character sets = 16 letter groups / 46 codepage items in rc order (Arabic 3 … Unicode 1). Radios live; the 46 charset items stay greyed until the EncodingMapper/fileReload phases (19/20) — structure + labels 1:1 now.
- **Language menu 1:1** with `rc:1102-1265` compact form — 27 top-level entries incl. the rc's top-level quirks (KIXtart after the J popup, XML + YAML after the V popup); 19 letter popups 1:1 (A 7, B 3, C 9, D 2, E 4, F 4, G 3, H 3, I 3, J 5, L 3, M 5, N 3, O 2, P 8, R 7, S 9, T 6, V 4 = 90 langs) + "User Defined Language" popup 3 + "User-Defined". Flat-alternative menu is the rc's other form → Phase 43.
- **Settings 7** (`rc:1266-1280`, Import popup 2), **Tools 4 hash popups × 3 items** (`rc:1281-1308`), **Macro 5** (`rc:1309-1317`), **Run 3** (`rc:1318-1324`), **Plugins 1** (`rc:1325-1329` — Open Plugin Home Directory), **Window 4** (`rc:1330-1348` — Sort By 10 + "Windows..." + separator + MRU), **Help 12** (`rc:1350-1364` — the "?" popup).
- **Accelerators** — the winKeyDefs View/Window/Run/Help rows joined `kAccels`: ⌥H Hide Lines, ⌥0/⇧⌥0 Fold/Unfold All, ⌃⌥F/⌃⌥⇧F Fold/Unfold Current Level, ⌥1-8 + ⇧⌥1-8 Fold/Unfold Level 1-8, ⌃PgDn/⌃PgUp tab nav, ⌃⇧PgDn/⌃⇧PgUp tab move, ⌃Tab/⌃⇧Tab next/prev doc, F11/F12 full-screen/Post-It, F5 Run, F1 About, ⌃⌥R/⌃⌥L RTL/LTR. **PgUp/PgDn chars are `NSPageUpFunctionKey` U+F72C / `NSPageDownFunctionKey` U+F72D** (SDK-verified — the first draft used U+F70C/F70D, which are F9/F10; fixed). `nppUnshiftDigitRow` folds ⌥⇧-shifted digits back onto the base digit (AppKit applies Shift to `charactersIgnoringModifiers`, the Windows table keys on VK_1…VK_0).
- **View commands** (`NppCommands.cpp:2417-2930` verbatim): Show Symbol toggles (WS+Tab/EOL/NPC/CcUniEol — both views + `svp` flags), Show All Characters (4-flag round trip), Indent Guide, Word Wrap (+ wrap-symbols variant), Wrap Symbol, Zoom In/Out/Restore (`SCI_GETZOOM`/`SETZOOM`), Fold Current/Unfold Current (`fold:mode:notify:` — GETFOLDPARENT + TOGGLEFOLD), Fold/Unfold All (`SCI_FOLDALL`), Fold/Unfold Level 1-8 (`foldLevel`), **Hide Lines** — the *new* Windows mechanism (`ScintillaEditView.cpp:4130 hideLines`: selection bracketed with MARK_HIDELINESBEGIN(19)/END(18) markers + `Buffer::setHideLineChanged`, restore via `showHiddenLines` + `setHideLineChanged(false)` — the Phase-9 `🔜30` seam lands here), Always on Top (`NSWindow.level` NSFloating/Normal toggle), Focus on Another View (F8, Phase 10), Switch Active Meta (caret-key swap via `SCI_ASSIGNCMDKEY` — `SCI_SETLAYOUTRTL` is not implemented by the vendored Cocoa frontend, pixel mirroring documented as a visual delta), tab next/prev/move (docTab reorder), sync scroll V/H (`checkSyncState` ported to `NppViewManager` — flags reset + items greyed while the other view is hidden, called from `removeBufferFromView` + the GOTO/CLONE commands), Open File in Firefox/Chrome/Edge/IE (`NSWorkspace` bundle-Id launch), Summary/Document Map/Function List/Panel commands stubbed with their phase comments (46-50, 57).
- **Encoding commands** (`NppCommands.cpp:3000-3432` verbatim): the 5 "Encode in" radios (dirty per the Windows `shouldBeDirty` rules) + all 5 "Convert to" branches **with the Windows early-`return` semantics** — every non-uni8Bit branch returns without the clipboard round trip; CONV2_ANSI's `break`-into-round-trip is unreachable (item disabled). The uni8Bit branch ports the copy→clear→re-encode→paste round trip exactly: `NSPasteboard` string save + `clearContents`/`setString` restore replaces `OpenClipboard`/`EmptyClipboard`/`SetClipboardData`.
- **Language command** `setLanguage` (`Notepad_plus.cpp:4123`): buffer lang + `defineDocTypePartial` re-lex + the `doCheck` radio move (App-layer `nppMenuID2LangType`/`nppLangTypeToCommandID` mapping; UDL name scan joins Phase 39).
- **Tools hash commands** (`NppCommands.cpp:3603-3730`): MD5/SHA-1/SHA-256/SHA-512 — Generate Into Clipboard / Generate / Generate on File; Win32 CryptoAPI → **CommonCrypto** (`CC_MD5`/`CC_SHA1`/`CC_SHA256`/`CC_SHA512`), verified against the NIST "abc" vectors.
- **Window commands**: Sort By all 10 (`WindowsDlg::refreshMap`/`sort` + `NppBigSwitch` WDT_SORT port — `numstrcmp`, stable_sort over a `BufferEquivalent` view, then `activateDoc` keeps the active document; Type column falls back to the path until `nppGetLangFromID` lands in Phase 35); **Recent Window** rebuilt on `menuNeedsUpdate:` (the `WindowsMenu::initPopupMenu` RemoveMenu/AppendMenu pair — `BuildMenuFileName(60,pos,name,true)` + dirty `*` + 40-item cap + check on the active tab + `IDM_WINDOW_MRU_FIRST+pos` dispatch → `activateDoc`); IDC_NEXT_DOC/PREV_DOC (`activateNextDoc`, dirUp/dirDown, wraps into the other view).
- **Help commands**: Command Line Arguments/Online Doc/Forum/Homepage/Project Page/Support Update via `NSWorkspace openURL` (verbatim Windows URLs), About → `NSAlert` (the selection "quote" easter egg needs the quotes table → Phase 58), Conf Update Proxy/Debug Info stubs with phase comments (68).
- **Enablement** (`validateMenuItem:` = `dynamicCheckMenuAndTB`/`checkDocState`/`checkUnicodeMenuItems`/`checkLangsMenu`/`checkMacroState`/`checkSyncState`): show-symbol checks from the live view queries; browser/monitoring/new-instance greyed for untitled buffers; ANSI + CONV2-ANSI permanently disabled (macOS system codepage is always UTF-8 — the Windows "UTF-8 Beta" branch `Notepad_plus.cpp:727-731`); charset group greyed (19/20); tab colours greyed (Phase 15 tab bar); all 5 Macro items greyed (`checkMacroState` — the Macro engine arrives in Phase 43, which makes the first of the five live); ZOOM_SYNC/SYNSCROLL greyed + flags reset while the second view is hidden; Language radio = range test `IDM_LANG < cmd ≤ IDM_LANG_USER_LIMIT` before the switch (the `checkLangsMenu(-1)`/doCheck equivalent).
- **Fidelity fixes found by the Phase-13 tests** (all three are Windows-parity bugs, not test artifacts):
  1. **uni8Bit codepage**: `bufferUpdated BufferChangeUnicode` mapped uni8Bit → Scintilla codepage 0; on macOS CP_ACP *is* UTF-8 (the port's own system-codepage premise), and codepage 0 makes the Cocoa clipboard conversion treat UTF-8 bytes as Latin-1 — the CONV2 uni8Bit round trip double-encoded the demo's em dash (306 → 309 bytes). Now always `SCI_SETCODEPAGE(SC_CP_UTF8)`.
  2. **Change-history margin** (pre-existing since Phase 12 — the orange full-width band in the screenshots): the port enabled `SC_CHANGE_HISTORY_MARKERS` but never sized the change-history margin, so the orange `SC_MARKNUM_HISTORY_MODIFIED` marker fell into Scintilla's `maskInLine` fallback and painted whole lines. Ported `showChangeHistoryMargin:` (9pt, Windows DPI scale 1) and call it where the enable flag is applied — mirroring the Windows startup `NPPM_INTERNAL_ENABLECHANGEHISTORY` batch (`Notepad_plus_Window.cpp:343` → `NppBigSwitch.cpp:3652-3660`), which pairs SETCHANGEHISTORY with the margin show.
  3. **PgUp/PgDn accelerator chars** U+F70C/F70D → **U+F72C/F72D** (see above).

**Deferred (documented at the dispatch cases):** Post-It / Distraction Free / full-screen chrome details (45/18); monitoring tail -f (22); Summary (57); Document Map/Doc List/Function List/FAW/panels (46-50); Settings dialogs (Preferences 51-54, Style Configurator 37, Shortcut Mapper 45, context-menu editor 69, import plugin 59-64); Windows... dialog (21 data half done); Run dialogs (57); Macro recorder (44); MultiMacro (44); plugin loading (59-64); charset apply = EncodingMapper + fileReload (19/20); UDL + External Languages (39); Update N++ / Conf Update Proxy / Debug Info (68); cmdline-args dialog (66); localization of all labels (58).

**Verification:**
- `tools/build_and_screenshot.sh phase13` → `** BUILD SUCCEEDED **`, zero warnings.
- Console: `NppCore self-test: ALL 35 ✅` · `NppBuffer self-test: ALL 158 ✅` · `NppEditorView self-test: ALL 181 ✅` (**186** under `NPP_QA_PHASE13=1` + `NPP_QA_PHASE12=1`, which additionally exercise the 5 clipboard-branch checks — a normal launch never touches the user's pasteboard): 23 new Phase-13 checks — the 9 menus' tag/separator sequences + all popup sizes (Encoding 12 + charset 16/46, Language 27 + 19 letter popups + UDL 3, Settings 7 + Import 2, Tools 4×3, Macro 5, Run 3, Plugins 1, Window 4 + Sort By 10, Help 12); 12 accelerator lookups (⌥H/⌥0/⌥⇧0/⌃⌥F/⌥1/⌥⇧1, ⌃PgDn/⌃⇧PgDn/⌃⇧PgUp, ⌃Tab/⌃⇧Tab, F11/F12/F5/⌃⌥R — incl. the U+F72C/F72D fix); live commands (show-symbol + ALL_CHARACTERS + wrap + wrap-symbol toggles with check marks, zoom ×2 + restore, fold/unfold current + all on the cpp demo, Hide Lines marker bracket + restore, Always-on-Top window level, RTL/LTR, tab next/prev/move across temp docs, Sort By name asc/dsc + restore, MRU populate/activate, encoding radios + CONV2 all branches incl. the uni8Bit clipboard round trip with sentinel restore, Language HTML↔CPP + radio move, Tools MD5/SHA-256 NIST vectors); enablement (ANSI/CONV2-ANSI/charset/tab-colours/Macro greyed, untitled browser/monitoring/new-instance greyed, Settings/Run/Tools/Help/Sort-By enabled); startup-state restoration (demo text, clean, uniUTF8_NoBOM, L_CPP, zoom 0, wrap/RTL/window-level/flags all back, 2 buffers, 1 tab).
- Screenshots: `qa/phase13/` (main window — change-history strip now renders like Windows, no band) + `qa/phase13-{view,encoding,language,settings,tools,macro,run,plugins,window,help}/` (`NPP_QA_MENU=3..12` — every dropdown 1:1, greyed items per the enablement rules, Encoding radios + Character sets popup, Window MRU "✓ 1: new 1").
- Host repo `git status --porcelain` clean.

**Known gaps (by design):** greyed items populate with their phases (15/18/19/20/21/22/37/39/44/45/46-50/51-54/57/58/59-64/66/68/69); charset labels stay the Windows rc wording; F11/F12 need the user to free them from macOS (System Settings) — bindings kept for parity, documented in the kAccels comments.

---

## Phase 14 — Standard toolbar ✅ (2026-11-20)

**What was ported:**
- **Button model 1:1** with `toolBarIcons[]` (`Notepad_plus.cpp:110-184`): 41 entries — 32 command buttons + 9 separators in the exact Windows order (New/Open/Save/SaveAll/Close/CloseAll/Print · Cut/Copy/Paste · Undo/Redo · Find/Replace · Zoom In/Out · Sync V/H · Wrap/All-Characters/Indent-Guide · UDL/Doc Map/Doc List/Func List/Folder-as-Workspace · Monitoring · Macro Start/Stop/Playback/MultiMacro/Save). Flat owner-drawn strip (`NppToolbarView` + cells), no gripper (`RBBS_NOGRIPPER`), shown by default (`NppGUI::_toolbarShow = true`, `Parameters.h`), same position: the band directly under the menu bar (Windows rebar band).
- **Five icon sets** (`toolBarStatusType`, `Parameters.h:655-730`): TB_STANDARD (classic colorful 16px BMPs — the Windows light-mode default, `_tbIconSet = TB_STANDARD`), TB_SMALL/TB_LARGE (16/32px "regular" ICOs), TB_SMALL2/TB_LARGE2 (16/32px "filled" ICOs). Dark-mode sets join with Phase 55 (dark defaults are TB_SMALL there). Strip height 26pt (16px sets) / 42pt (32px sets) — Tier-3 metrics documented in PLATFORM_MAPPING.
- **Icon pipeline** (`tools/convert_toolbar_icons.py` → `Resources/toolbar/`, 252 PNGs): reference BMPs (4/8/32bpp, palette index 0 = transparency color key) + ICOs (PNG entries; 16px→1x, 32px→@2x) converted to `std-*`/`reg-*`/`fil-*` PNGs (`_off`/`_dis` pairs for the ICO sets); NSImage `imageNamed:` auto-pairs @2x.
- **Tooltips = menu labels** (Windows `getNameStrFromCmd`/`GetMenuString` + `TTN_GETDISPINFO`, `NppNotification.cpp:1282`): `NppCommandDispatcher.commandTooltip:` searches the built menu tree recursively for the command id and returns its title — same single source as the menus.
- **Enablement + check states** (the TOOLBAR branch of `enableCommand` — `checkDocState`/`checkClipboard`/`checkUndoState`/`checkMacroState`/`checkSyncState`, `dynamicCheckMenuAndTB` feeding menu and toolbar alike): `NppCommandDispatcher.commandState:enabled:checked:` probes the same `validateMenuItem:` switch with an ephemeral item, so menu and toolbar can never diverge. Refresh passes mirror Windows' post-`WM_COMMAND` + Scintilla-notification handling: `NppCommandDidDispatchNotification` (posted after every dispatcher command, mirroring e.g. `if (fileClose()) checkDocState()`), `SCN_MODIFIED`/`SCN_UPDATEUI`/`SCN_CHARADDED`/savepoint notifications, view focus switches, `viewManagerDidUpdateActiveBuffer:`.
- **ALL_CHARACTERS dropdown** (`BTNS_DROPDOWN` + arrow half "⏷", `TBN_DROPDOWN` → `NppBigSwitch.cpp:2359`): the Show-Symbol popup — Show Tab and Space / Show End of Line / Show Print and Break Space / Show All Characters for Cc UniEOL + separator + Show All Characters, enabled/checked via the same dispatcher query.
- **Chevron when clipped** (`RBBS_USECHEVRON`, `ToolBar::doPopup`, `ToolBar.cpp:655`): the strip fits buttons two-pass (all-fit, else reserve the 16pt chevron slot); the chevron popup lists every hidden entry with the same enablement, dispatching through the dispatcher.
- **Shell layout**: `NppShellContentView` now stacks menu bar (22pt) / toolbar band / document area and re-stacks on `NppToolbarHeightDidChangeNotification` (Windows `ToolBar::reset` → rebar re-new → `NppBigSwitch.cpp:821` re-move). Icon-set switching is wired (QA hook `NPP_QA_TB=standard|small|large|small2|large2`; the Settings-UI toggle lands with Preferences Phase 51-54).
- **Fidelity fix found by the Phase-14 tests — savepoint → dirty wiring** (real gap since Phase 12, caught by "SAVE disabled while clean"): `SCN_SAVEPOINTLEFT`/`SCN_SAVEPOINTREACHED` now set `Buffer::setDirty` exactly like `NppNotification.cpp:94-148` (`isDirty = (code == SAVEPOINTLEFT)`, forced by `isUnsync`/`isSavePointDirty`; snapshot-mode branch defers with its feature), and the window title refreshes with it. Windows brings every freshly loaded document to the save point via the scratch-til tail (`Buffer.cpp:2305-2306` `SCI_EMPTYUNDOBUFFER` + `SCI_SETSAVEPOINT`) — the macOS port applies the same tail to the boot demo document and to the test `load()` helpers, so the first keystroke crosses the save point and the dirty flag tracks Scintilla from frame one (Scintilla 5.6.9 `SCI_EMPTYUNDOBUFFER` silently re-arms the save point — `UndoHistory::DeleteUndoHistory` — so the explicit `SETSAVEPOINT` is what emits the sync notification).

**Deferred (documented at the cells):** toolbar hide/show + float/rebar drag (17/18 — Windows has no menu toggle for it in current master, only `NPPM_HIDETOOLBAR` for plugins); dark icon sets + dark-mode strip colors (55); tab-colour-aware icons (15); "customization" dialog (69); pixel-perfect hot-tracking chrome polish (18, same batch as the menu renderer).

**Verification:**
- `tools/build_and_screenshot.sh phase14` → `** BUILD SUCCEEDED **`, zero warnings.
- Console: `NppCore self-test: ALL 35 ✅` · `NppBuffer self-test: ALL 158 ✅` · `NppEditorView self-test: ALL 214 ✅` (**219** under `NPP_QA_PHASE12=1 NPP_QA_PHASE13=1`): 21 new Phase-14 checks — 41-entry command order + 32/9 counts, factory TB_STANDARD, strip heights 26/42pt, all 32 icons present, tooltips == menu labels (every button + 6 spot checks), startup enablement (SAVE/SAVEALL/UNDO/REDO/MONITORING/sync/macro greyed, CUT/COPY on via `_lineCopyCutWithoutSelection`, 18 always-on buttons), disabled click does not fire, dirty → SAVE/SAVEALL/UNDO enable then back after undo+empty, factory check states (WRAP/ALL_CHARS/MONITORING off, INDENT_GUIDE on — `Parameters.h:915`), Wrap/Indent/All-Characters toggle round trips, Show-Symbol dropdown 6 entries, zoom clicks ±1 + restore, all four icon-set swaps (image names `reg-*`/`fil-*`/`std-newFile` + strip heights), chevron clip at 300pt (popup lists exactly the hidden entries) + full-width restore, startup-state restoration.
- Screenshots: `qa/phase14/` (TB_STANDARD — classic colorful icons, greyed disabled buttons), `qa/phase14-small/` (TB_SMALL 16px regular set, all 32 buttons fit), `qa/phase14-large/` (TB_LARGE 32px set on the 42pt band — tail clipped behind the chevron at this width, exactly the Windows `RBBS_USECHEVRON` behavior).
- Host repo `git status --porcelain` clean.

**Known gaps (by design):** macro/sync/monitoring buttons stay greyed until their feature phases (44/10-partial/22); Settings toggles for icon set + toolbar visibility land with Preferences (51-54).

## Phase 15 — Document tab bar ✅ (2026-11-21)

**What was ported:**
- **Owner-drawn tab bar per view** (`NppTabBarView` inside each pane above the editor — the Windows `_docSplitter` stack: tab control on top, editor below; `NppViewManager` pins it via the MinYMargin and tracks the focused bar per `_activeView`). `TabBarPlus::drawItem` (`TabBar.cpp:1459`) paints 1:1: 24pt strip, 4px active-tab top bar `#FAAA3C` focused / `#FAD296` unfocused, active background `#F0F0F0`, inactive `#C0C0C0` (or the individual colour), inactive label grey RGB(128), hover lightens the "darker" inactive tab by HLS +15 (`toRGB4DarkModeWithTuning(15,0)`). `NppAppDefaults._tabStatus` = factory `TAB_DRAWTOPBAR|TAB_DRAWINACTIVETAB|TAB_DRAGNDROP|TAB_REDUCE|TAB_CLOSEBUTTON|TAB_PINBUTTON` (`Parameters.h`).
- **Model-change refresh**: `nppSetDocTabModelChangedHandler` C hook in `NppDocTabModel` (fires on addBuffer/deletItemAt/setBuffer/activateBuffer/exchangeTabItemData/setCurrentTabIndex) → `NppDocTabModelDidChangeNotification` → the bars reload — the equivalent of the Windows tab control repainting synchronously inside every TCM_* call.
- **`exchangeTabItemData` corrected from swap to ROTATION** (verified against `TabBarPlus::exchangeTabItemData`, `TabBar.cpp:1893`): the items between old/new shift one step, the source lands on newTab and is selected; moves across the pinned boundary are refused (`isPinned` mismatch → false). Core self-test updated + new pinned-boundary check.
- **Labels + status icons** (`DocTabView::bufferUpdated` :190-206): label = `getCompactFileName()` (the '&' doubling is decoded at draw time like `drawItem`); 16px status icon with the Windows precedence monitoring > file-R/O > user-R/O > dirty (`tab-status-monitoring/-readonly-sys/-readonly/-unsaved/-saved`).
- **Close + pin buttons** (11px art with hover-in/hover-on-tab/pushed states): close shows on the active tab always, on inactive tabs only while hovering unless `TAB_INACTIVETABSHOWBUTTON`; pin art mapping per `drawItem` :1660-1737 (active shows the pinned/unpinned art, pin-hover shows the hover art, pushed shows the opposite-state art, inactive un-hovered shows empty unless the flag; `TAB_SHOWONLYPINNEDBUTTON` → no pin zone for unpinned tabs).
- **Icon pipeline** (`tools/convert_tab_icons.py` → `Resources/tabbar/`, 15 PNGs): ico entries verbatim when PNG-compressed, else decoded from the 32bpp DIB + AND mask (bit 1 = transparent); close/pin art collapse to 6 shared files; verified pixel-identical against PIL reference reads.
- **Click/drag/wheel reactions** (`TabBar.cpp` + `NppNotification.cpp`): tab click = TCN_SELCHANGE + NM_CLICK merged (`switchEditViewTo:` always + `activateBuffer:` when changed; empty-strip click passes index -1); close button / middle-click = TCN_TABDELETE (dirty tabs activate first so the save prompt shows the right document, then `fileClose:` with the second-getBufferByIndex guard); pin click = TCN_TABPINNED (tabToStart/tabToEnd + `setPinned` + activation mirroring the `setActiveTab` tail — `tabToStart` early-returns without it at position 0, the Windows quirk); drag reorder = `exchangeItemData` rotation with the anti ping-pong guard and live document follow; double-click on the empty strip = IDM_FILE_NEW; wheel matrix (`TabBar.cpp:715`): Ctrl = prev/next with wrap, Shift = move the current tab (wrapped, through the model), Ctrl+Shift = first/last, plain = horizontal scroll.
- **Drag-drop-out** (TCN_TABDROPPEDOUTSIDE): drop on the bar's own editor → Move/Clone popup (`tabDropPopup`, 2 items); on the other view's bar/editor → `docGotoAnotherEditView:` (Ctrl = Clone) + checkSyncState refresh; elsewhere in the window → nothing; outside the app → new-instance spawn (deferred with the multi-instance phase).
- **Context menu built fresh per right-click** (dispatcher `tabContextMenu`, `NppNotification.cpp:1037-1247`): 17 top-level entries + 5 submenus (Close Multiple Tabs 5 · Open into 4+sep+Default Viewer · Copy to Clipboard 3 · Move Document 2+sep+4 · Apply Color to Tab 5+Remove) in the default order; enablement runs automatically through the same `validateMenuItem:` switch the Windows `enableItem` overrides pass over (proved identical for this menu, incl. `nppDoesFileExist` and `NppHasDefaultViewer` gating); only build-time extras: saturated colour swatch images + Pin/Unpin title swap.
- **Tab colours** (`NppParameters::getIndividualTabColor` + `HLSColour::toRGB` port): hue {37,210,150} → RGB(229,87,89) raw / RGB(240,60,63) saturated (the top-bar/focused variant); IDM_VIEW_TAB_COLOUR_1..5 + NONE are now **enabled** (Windows has no `checkDocState` branch for them — the Phase-13 greyed expectation flipped) and set `Buffer::setDocColorId` on the current tab; the active tab paints the saturated colour, inactive tabs the raw one.
- **bufferUpdated fan-out**: `NppAppBufferHost::notifyBufferChanged` now reaches both tab bars' `bufferUpdated:mask:` in the Windows order (main editor, sub editor, main tab bar, sub tab bar — `Notepad_plus.cpp:6810`).
- **Tooltip** = full file path; untitled documents append the tab-created-time line (`TTN_GETDISPINFO`, `NppNotification.cpp:1263`).

**Deferred (documented at the call sites):** drop-outside-app → spawning a second Notepad++ instance (multi-instance phase); dark tab theme + `*_DM` art (55); TAB_MULTILINE/TAB_VERTICAL layouts, TAB_ALTICONS selection (the alt art converts today, the flag lands with Preferences 51-54) and the tab-behaviour settings UI (51-54); the context menu renders as a native `NSMenu` until the Windows-style popup renderer (18).

**Verification:**
- `tools/build_and_screenshot.sh phase15` → `** BUILD SUCCEEDED **`, zero warnings.
- Console: `NppCore self-test: ALL 35 ✅` · `NppBuffer self-test: ALL 159 ✅` (+1 pinned-boundary check, rotation semantics) · `NppEditorView self-test: ALL 252 ✅` (**257** under `NPP_QA_PHASE12=1 NPP_QA_PHASE13=1`): 38 new Phase-15 checks — bar-per-pane model binding + 24pt strip + pane-top placement, startup membership/focus/label/icon, fileNew tab order + auto-select, tab rects + hit-test (empty strip → -1), click activates, dirty→user-R/O→file-R/O→clean icon transitions, drag 0→2 rotation + activation + restore, Ctrl/Shift/Ctrl+Shift wheel matrix, tab colour raw/saturated RGB values + menu enablement + Remove Color, pin click to-start + activate + unpin boundary quirk, IDM_PINTAB pin/unpin at position 0, context-menu 17-entry order + submenu entry counts 5/6/3/7/6 + untitled-clean enablement set + user-R/O check mark + colour swatch images + Unpin-Tab title, drop popup 2 entries, double-click-new, close-through-bar + neighbour activation, startup-state restoration.
- Screenshots: `qa/phase15/` (single active tab — orange focused top bar, saved icon, pin art, close button), `qa/phase15-tabs/` (new QA hook `NPP_QA_TABS=1`: active tab + green inactive colour-2 tab + dirty unsaved icon), `qa/phase15-ctxmenu/` (new QA hook `NPP_QA_TABCTX=1`: the 17-entry tab context menu popped over the first tab).
- Host repo `git status --porcelain` clean.

**Known gaps (by design):** monitoring icon stays unused until file-change monitoring (22); pin persistence across sessions + "Pin tab" preference gating (21/51-54); multi-line/vertical tab modes (51-54); per-monitor DPI scaling of the strip metrics (18).

## Phase 16 — Status bar ✅ (2026-11-21)

**What was ported:**
- **Owner-drawn status strip** (`NppStatusBarView` pinned to the window bottom by `NppShellContentView` — the Windows `STATUSCLASSNAME` control at the client-area bottom edge; `getMainClientRect` arithmetic: document area = client minus menu/rebar band minus status height). Flat `#F0F0F0` (COLOR_BTNFACE) strip, 22pt Tier-3 height, 1px part dividers at part-right−2 (`StatusBarSubclass` Polyline geometry, `StatusBar.cpp:115-119`), left-inset vertically-centered system-11 text (`DrawText DT_SINGLELINE|DT_VCENTER|DT_LEFT`).
- **Six parts in the reference numbering** (`Notepad_plus_msgs.h:185-190`): 0 DOC_TYPE (language long name, stretch), 1 DOC_SIZE (`length: N    lines: M`), 2 CUR_POS (`Ln: L    Col: C    ` + Pos/Sel fragment), 3 EOF_FORMAT (`Windows (CR LF)`/`Unix (LF)`/`Macintosh (CR)`/`Unknown`), 4 UNICODE_TYPE (encoding name), 5 TYPING_MODE (`INS`/`OVR`). This 7.9.x reference has **no charset and no zoom part** (the phase-table "charset, zoom" wording predates the audit — the port is 1:1 with the shipped 6-part control).
- **Part-width arithmetic 1:1**: `Notepad_plus::init` widths (DOC_SIZE 220, CUR_POS 260, EOF_FORMAT 110, UNICODE_TYPE 120, TYPING_MODE 45, DOC_TYPE default 5) + `StatusBar::adjustParts` (`StatusBar.cpp:303-317`): `nWidth = clientWidth − 20` (size-grip zone), walking back from the last part so DOC_TYPE absorbs the slack; runs on every resize (`setFrameSize:` — Windows WM_SIZE → `adjustParts(rc.right)`, `NppBigSwitch.cpp:822`).
- **`updateStatusBar` port** (`Notepad_plus.cpp:4600-4697`): DOC_SIZE + CUR_POS + TYPING_MODE with every selection fragment — 1-sel empty → `Pos: <pos+1>`; 1-sel → `Sel: chars | lines`; rectangle → `Sel: N x max = chars` vs `X -> chars` (the `sameCharCountOnEveryLine` scan); multi-stream → `Sel N : chars | lines` with the `maxSelsToProcessLineCount = 99` "..." cap. Character counts run through `SCI_COUNTCHARACTERS` (verified live: a 37-byte ASCII+em-dash span reports `Sel: 35 | 1`, exactly the Windows UTF-8-aware count). All formats come from the `nppLocalizedStr` seam with the shipped default strings (`statusbar-length-lines`, `statusbar-Pos/Sel/Sel-number/Ln-Col`); numbers through the new `commafyInt` (`std::locale("")` stream — verbatim).
- **Buffer-driven parts**: `setLangStatus` (`:3255` — DOC_TYPE = `_langNameInfoArray._longName`, the `L_USER` " - <udl>" suffix reads the buffer's UDL name), `setDisplayFormat` (`:3260` — the four EOL strings), `setUniModeText` (`:3274` — the `encoding == -1` UniMode branch: UTF-8-BOM / UTF-16 BE BOM / UTF-16 LE BOM / UTF-16 Big Endian / UTF-16 Little Endian / UTF-8 / ANSI). New `NppCore` module `NppLangNames` carries the verbatim 107-row `LanguageNameInfo` table + `nppGetLangName`/`nppGetLangDesc` (external-lang branch → Phase 39).
- **Update triggers** (same slots as Windows): SCN_UPDATEUI with `SC_UPDATE_SELECTION|SC_UPDATE_CONTENT` (the updated mask rides the notification's `position` field, `NppNotification.cpp:497-503`) → `updateStatusBar`; `NppAppBufferHost::notifyBufferChanged` mask branches (`BufferChangeLanguage` → DOC_TYPE; `Format|Language|Unicode` → CUR_POS/UNICODE_TYPE/EOF_FORMAT) guarded on the active view's buffer (`Notepad_plus.cpp:6991-7016`); `viewManagerDidUpdateActiveBuffer:` = `notifyBufferActivated` full refresh; one-time fill after boot (the macOS boot `activateBuffer` early-returns — documented adaptation).
- **Click reactions** (`NppNotification.cpp:994-1075`): **double-click** CUR_POS → IDM_SEARCH_GOTOLINE, DOC_SIZE → IDM_VIEW_SUMMARY, DOC_TYPE → Language menu popup, EOF_FORMAT → Edit > EOL Conversion submenu popup, UNICODE_TYPE → Encoding menu popup; **right-click** pops the same three menus (Language/EOL/Encoding); the 20px size-grip zone hit-tests to −1 (no `dwItemSpec`). The menus popped are the live dispatcher menus, so `validateMenuItem:` enablement runs on open. The Go To/Summary bodies stay deferred stubs (dialogs, Phase 22).
- **Show/hide**: `setStatusBarShown:` = the NPPM_HIDESTATUSBAR path (`NppBigSwitch.cpp:3533-3548`) — `_statusBarShow` (new `NppAppDefaults` field, factory true) + `hidden` + shell re-stack (document area grows/shrinks by the bar height). No menu item exists for this in the reference rc — the plugin message + Preferences dialog (51+) are the Windows entry points.

**Deferred (documented at the call sites):** the codepage branch of `setUniModeText` (EncodingMapper `encoding_table` + menu-string read — 🔜19/20, unreachable until file loading can carry a real codepage); external-UDL DOC_TYPE names (39); dark-mode strip repaint (55); the real size-grip drag-to-resize (window resize affordance is native on macOS — Tier-3 mapping); the Find-dialog owner-draw bar variant (`nbParts == 0`, Phase 25); Go To / Summary dialogs (22).

**Verification:**
- `tools/build_and_screenshot.sh phase16` → `** BUILD SUCCEEDED **`, zero warnings.
- Console: `NppCore self-test: ALL 35 ✅` · `NppBuffer self-test: ALL 159 ✅` · `NppEditorView self-test: ALL 273 ✅` (**278** under `NPP_QA_PHASE12=1 NPP_QA_PHASE13=1`): 21 new Phase-16 checks — 22pt strip + bottom placement + startup visibility, adjustParts right edges (980/935/815/705/445/225 @ 1000px), part hit-test incl. grip zone → −1, all six startup part texts (`C++ source file` / `length: 306    lines: 11` / `Ln: 1    Col: 1    Pos: 1` / `Unix (LF)` / `UTF-8` / `INS`), commafyInt locale forms, `nppGetLangDesc`/`nppGetLangName`, INS↔OVR round-trip, `Sel: N | lines` → `Pos:` fragment swap, EOF_FORMAT Windows/Macintosh/Unix strings, UNICODE_TYPE UTF-8-BOM / UTF-16 LE BOM / UTF-8 branches, DOC_TYPE Python↔C++ swap, live `BufferChangeFormat` notification fan-out, click wiring (EOL submenu 3 items + Language/Encoding menu lookups), show/hide + document-area re-grow, startup-state restoration.
- Screenshots: `qa/phase16/` (startup — all six parts, Windows separator geometry), `qa/phase16-sel/` (new QA hook `NPP_QA_STATUSBAR=1`: multi-line selection → `Ln: 1  Col: 39  Sel: 35 | 1` + `OVR` typing mode).
- Host repo `git status --porcelain` clean.

**Known gaps (by design):** codepage/charset names need EncodingMapper (19/20); zoom is not a status-bar part in this reference (the phase-table wording predates the audit); summary/Go To dialogs (22); dark-mode repaint (55).

## Phase 17 — Docking framework ✅ (2026-11-21)

**What was ported:**
- **Headless geometry model** (`NppCore/include/NppDocking.h` + `src/NppDocking.cpp`, no AppKit): `CONT_LEFT/RIGHT/TOP/BOTTOM/FLOAT` + `DOCKCONT_MAX`, the `DWS_*` docking-state masks (`DWS_DF_CONT_*`, `DWS_ICONTAB`, `DWS_ADDTOTITLE`, `DWS_DF_FLOATING`, …), `NppDockRect`/`NppDockPoint` in the Windows y-down form, `NppDockedWidgetData` (the `DockedWidgetData` record), `NppDockingManagerData` (`DockingManagerData` — `_pluginDockInfo`, `_leftWidth/_rightWidth/_topHeight/_bottomHeight`, `getFloatingRCFrom`) adopted as the new `NppAppDefaults._dockingData` (factory: 200/200/200/200, empty dock-info list — the `Notepad_plus::init` :892-895 preset), **`nppDockLayout`** = `DockingManager::reSizeTo` (`DockingManager.cpp:404-563`) verbatim including the reference's quirk that `rcRegion.right/bottom` are read as **width/height** (size form) and the TOP/BOTTOM/LEFT/RIGHT order with each edge's `+= region + SPLITTER(4)` arithmetic, and **`nppDockWorkHitTest`** = `Gripper::workHitTest` (the four edge zones + the `_vOthers`/floating-widget exclusion rects).
- **Container** (`NppDockingContainerView.h/.mm`) — one flipped owner-drawn view = caption + `TCS_BOTTOM | TCS_OWNERDRAWFIXED` tab strip + client host (the reference's `IDD_CONTAINER_DLG`: owner-draw caption button + `SysTabControl32` + `IDC_CLIENT_TAB`). `doDialog` (create/show/hide, float-window creation on first float), `createDockedWidget` (float `reSizeToWH(rcFloat)` when the container's first tab lands — `DockingCont.cpp:129-133`), `removeDockedWidget` (loop re-checks size, :148-165), `setActiveTb`/`getActiveTb`/`getDataOfAllTb` (:193-261), `selectTab` with the full `DMN_SWITCHOFF`/`DMN_SWITCHIN` flow (:1561+), `viewDockedWidget`/`hideDockedWidget` (:1432-1559), **`onSize`** (:1255-1367) ported with the reference's coordinate-form RECT math — docked: caption `top += h; bottom -= h` (yes, both), tab strip `top = (bottom+top) − (tabH+gap)`, client `top += gap; bottom -= (tabOff+gap)`; floating: `rcFloat` refresh for every member + `bottom -= (nbTab==1 ? 0 : tabH)`; `DMN_FLOATDROPPED` to every tab on each pass (:1347-1365). Caption painting = `WM_DRAWITEM` on `IDC_BTN_CAPTION` (:491-560): active `COLOR_ACTIVECAPTION` #000080 + white text, inactive #F0F0F0 + BTNSHADOW grid; close button art is the **pixel-verbatim `CloseUp.bmp`/`CloseDown.bmp`** (16×14, extracted by `tools/convert_dock_icons.py` → `Resources/docking/dock-close-up|down(@2x).png`); caption text zone `left+2, width−16`, `DT_SINGLELINE|DT_VCENTER|DT_END_ELLIPSIS` with the truncation-tooltip hook.
- **Tab strip** (`drawTabItem` :976-1051 1:1): fixed width for all tabs (the `TCS_OWNERDRAWFIXED` model — `TCM_SETMINTABWIDTH` floor), unselected tab = **icon only, centered**; selected tab = 4px `RGB(250,170,60)` bar at the bottom + icon left + text; `TCS_BOTTOM` rows at the strip bottom; `TCM_HITTEST` → `selectTab` on mouse-up, double-click on a tab = `DMM_TOGGLE_DOCK_FLOAT`, middle-click closes the tab (`runProcTab` WM_MBUTTONUP :782-809), drag-out hands over to the gripper with `dragFromTab` (:821-849).
- **Manager** (`NppDockingManager.h/.mm`) — the `DockingManager` port: `_iContMap` (CONT_MAP_MAX 50), four base containers + four splitters created hidden (the reference creates the container windows hidden until a panel docks), `reSizeToWork` = `reSizeTo` + `SetWindowPos` of containers/splitters + `(*_ppMainWindow)->reSizeTo(_rcWork)` (the manager's root view IS the shell content view — wrapping the split view as `_clientView`, so the WM_SIZE → `reSizeTo` → `reSizeTo(_rcWork)` chain of `NppBigSwitch.cpp:815-835` runs on every window resize); `registerDockablePanel:` = the `NPPM_DMMREGASDCKDLG` path (`NppBigSwitch.cpp:3221-3260`) — `getIntegralDockingData` (`Notepad_plus.cpp:6562`, reads `_dockingData._pluginDockInfo`) + `createDockableDlg` (:565-665: default `rcFloat`, first-create `iCont = −1` → `DWS_DF_FLOATING` float-container allocation or `uMask >> 28` base container, `iPrevCont` bookkeeping, `_iContMap` allocation for persisted float ids, `DMN_DOCK`/`DMN_FLOAT`); the toggle engine `dockFloatSwitch`/`toggleWidget`/`toggleActiveWidget`/`toggleVisWidget` (:772-943) with `findEmptyContainerIndex` (:968-1013, honors the `iPrevCont` reservation) and `doesContExist`/`getContainerIndex` (:945-966); `dmmClose` → `DMN_CLOSE` veto (`SendNotify` :741); `showDockablePanel` = `NPPM_DMMSHOW`/`NPPM_DMMHIDE`/`NPPM_DMMTGG` (`showDockableDlg` :726-750); `set/getDockedContSize` (:752-770); `DMM_MOVE_SPLITTER` with the min-visibility clamp to `DOCK_CONT_HIGH_CAPTION`; `refreshActiveStates` = the `focusWndProc` CBT focus hook (`DockingManager.cpp:36-60`) + `DMM_LBUTTONUP` (:271-283) port — container active = contains the focused window's first responder (`IsChild`), app-deactivated → all inactive (the hook's WM_SETFOCUS/WM_KILLFOCUS pair becomes the `NSWindowDidBecome/ResignKey` notifications + `focusClient` re-run, non-blocking Tier-1 mapping).
- **Splitters** (`NppDockingSplitterView.h/.mm`) — the 4px `SPLITTER_WIDTH` strips (`display(false)` while the container is hidden), `WM_LBUTTONDOWN` capture + `WM_MOUSEMOVE` → `DMM_MOVE_SPLITTER(old−new)` (`DockingSplitter.cpp` delta form) → `setDockedContSize` + full `reSizeTo` re-stack live; resize cursor (col/horiz arrows).
- **Gripper** (`NppDockGripper.h/.mm`) — the `Gripper.cpp` port (937 lines): the `SetWindowsHookEx(WH_MOUSE)` message pump becomes paired local+global `NSEvent` monitors (non-blocking Tier-1 mapping); the click-through gray overlay (`CreateWindowEx`/`UpdateLayeredWindow`, 3px frame + 50%-dot dither) is a borderless `ignoresMouseEvents` `NSPanel` with the dot pattern drawn verbatim; `GripMousePoint` = union-of-screens top-origin screen coords (y-down, `primaryH` flip); `getMovingRect` keeps the reference's rcFloat-for-docked / windowRect-for-float split; `contHitTest` keeps the `rcCorr`-shrink-of-rcFloat quirk (`{x, y, w−x, h−y}`) and the "after last tab" probe (strip-client vs screen `pt.x` — effectively always fires, kept); float-container `contHitTest` = top-24px band, same container → `NULL`; `workHitTest` via `nppDockWorkHitTest` with the floating-widget exclusion rects; free-drop rect always from the **active widget's** `rcFloat` (`onButtonUp`); `doTabReordering` keeps the `_iItemOld` re-read-after-re-init quirk; ESC (keycode 53) cancels; `DMN_FLOATDROPPED` on drop-back; public `onMoveAtScreenPoint:`/`onButtonUpAtScreenPoint:`/`movingRectAtScreenPoint:` drive the headless self-test.
- **Float window** (`NppDockFloatWindow`, in `NppDockingContainerView.mm`) — borderless, `canBecomeKey YES`, resizable mask, shadow (`WS_POPUP | WS_THICKFRAME | WS_EX_TOOLWINDOW` Tier-4 mapping: macOS titled windows force traffic lights, so the internal owner-drawn caption doubles as the title bar — `onSize` insets the client below it, the reference hides the internal caption and uses the native `WS_CAPTION` instead, `DockingCont.cpp:98`); caption drag → gripper free-move, caption double-click → `DMM_DOCK_ALL` (`WM_NCLBUTTONDBLCLK` :1159-1178), `windowShouldClose` → `doClose` (returns NO — the window is reused, `doDialog(NO)` hides).
- **Panel seam** (`NppDockablePanel` protocol + `NppDemoDockPanel.h/.mm`) — the plugin-dockable surface (`panelName`/`panelIcon`/`panelAddInfo` incl. `DM_NOFOCUSWHILECLICKINGCAPTION`, `panelShouldClose` = `DMN_CLOSE` veto, `DMN_DOCK/FLOAT/SWITCHIN/SWITCHOFF/FLOATDROPPED` into a `dmnLog` for the self-test, `uMaskOverride`, `panelDefaultFloatRect` centered on screen — the reference's first-float position is the plugin dialog's own `GetWindowRect`, arbitrary per dialog, `DockingManager.cpp:590-593`). `NPP_QA_DOCK=<left|right|top|bottom|float|tabs>` registers QA panels at launch (float = `DWS_DF_FLOATING`, tabs = two panels sharing the LEFT container).

**Deferred (documented at the call sites):** the full `NPPM_DMM*`/`NPPM_DMMSHOW` plugin message surface lands with the plugin host (🔜59+); `rcFloat`/container-state persistence to `config.xml` `<GUIConfig docking>` + `<WidgetDlg>` (🔜21 — `getIntegralDockingData` already reads the in-memory `DockingManagerData`); the tab-strip overflow scroll buttons (`_hTabUpdown` `NppTabUpDown` control) — overflow currently clips (reachable only with long panel names, no plugin panels yet); float-window frame resize (`WS_THICKFRAME` edge-drag — caption drag-move + double-click-dock are in); dark-mode container repaint + `DWS_USEOWNDARKMODE` (🔜55).

**Verification:**
- `tools/build_and_screenshot.sh phase17` → `** BUILD SUCCEEDED **`, zero warnings.
- Console: `NppCore self-test: ALL 35 ✅` · `NppBuffer self-test: ALL 159 ✅` · `NppEditorView self-test: ALL 301 ✅`: 23 new Phase-17 checks — layout engine (all-hidden → full work rect; LEFT → 204 inset + splitter at x=200 w=4; all-four → the verbatim asymmetric `204/592/204/192` arithmetic), `workHitTest` edge zones (L/R edges hit, centre misses, bottom edge hits), container registry (LEFT panel → base LEFT container; second panel shares it tabbed; single tab → strip hidden, two tabs → shown), `DMN` flow (`DOCK:0`, `SWITCHIN`, `SWITCHOFF`, `FLOAT:4`), tab selection (`setActiveTabAtIndex`), float/dock toggle engine (float → index ≥ `DOCKCONT_MAX`, `iPrevCont` recorded, dock-back reuses `iPrevCont`, source tab counts), splitter clamp (`dmmMoveSplitter` huge offset → min visibility `DOCK_CONT_HIGH_CAPTION`), `set/getDockedContSize` (+ invalid id ignored), show/hide (hiding last tab hides the container), `findEmptyContainerIndex` reservation semantics (`iPrevCont`-reserved empty float → −1, freed after teardown), `doesContExist` bounds, startup-state restoration (all containers empty/hidden, sizes 200).
- Screenshots: `qa/phase17/` (startup — no ghost containers), `qa/phase17-dock-left|right|top|bottom/` (panel + caption + close button + splitter + work-area inset per edge), `qa/phase17-dock-float/` (borderless float window, **active blue caption** while key, main window inactive), `qa/phase17-dock-tabs/` (two panels one container — fixed-width tabs, unselected icon-only, selected icon+text+orange bar).
- Host repo `git status --porcelain` clean.

**Known gaps (by design):** plugin `NPPM_DMM*` surface (59+); config.xml docking persistence (21); tab overflow scroll buttons; float frame-resize edges; dark mode (55).

## Phase 18 — DPI scaling seam + Windows-style dropdown renderer + app icon ✅ (2026-11-21)

**Goal:** port the `dpiManagerV2` scaling model, polish the window chrome palette, and replace every native popup with our own owner-drawn Windows-dark dropdown ("NppMenuPopupRenderer", user decision 2026-11-20 "Pixel Perfect"), plus the original app icon.

**Delivered:**
- `NppCore/include/NppDpiManager.h` + `src/NppDpiManager.cpp` — the `dpiManagerV2.h/.cpp` port: `mulDivRounded` (MulDiv semantics), `scale/unscale/scaleFont/scaleFontForFactor` statics, `FontType` (NONCLIENTMETRICS), `guiFontHeight` (Segoe-UI-9pt -12px at 96 dpi), singleton `nppDpiManager()`. **Tier-3 mapping:** AppKit is resolution-independent (points + @2x/@3x), so the system DPI pins the 96 baseline (`setDpiWithSystem`) and the whole surface stays live as the scaling seam every chrome metric authoring calls through (`MpS()` in the renderer); a future user scale preference (Phase 51+) just drives `setDpi()`. `getTextScaleFactor()` (HKCU Accessibility registry) has no macOS equivalent → returns the 100 default through the same documented seam.
- `Sources/App/NppMenuPopupController.h/.mm` — the owner-drawn dropdown replacing all native popups. **Windows menu anatomy:** flat dark background (`#2B2B2B`), 1px square border (`#4D4D4D`), 22px rows, 24px glyph column (✓ checks / ▪ mixed squares / 16px images), text, 24px gap, right-aligned accelerator column formatted Windows-style (`Ctrl+Shift+S`, `Alt+F4` — the ⌘/⌥/⇧ mapping inverted, incl. function keys and F1–F31), 18px submenu-arrow column, dimmed disabled rows (`#6E6E6E`), flat hover band (`#3D3D3D`), inset separators (`#3A3A3A`) — all colors centralized in one palette table (single tuning point; the reference has no owner-drawn menu code — NppDarkMode dark menus are system-drawn — so the palette encodes the Windows dark-menu spec and every value is adjustable in one place). All metrics pass through the DPI seam.
- **Tracking model (TrackPopupMenu semantics):** modal polling loop (the `NppDockGripper` precedent) owning a stack of borderless key windows; sticky menus; submenu hover-open with `SM_SUBMENUSHOWDELAY` (400 ms) and immediate sibling switch while a child is open; menu-bar slide-along (pointer or ←/→ onto a neighbour title); keyboard model (↑/↓ skipping separators+disabled, → opens submenu / →← switch titles, Enter/Space executes, Esc closes, type-ahead — unique first-letter match fires, repeated letters cycle); click-outside dismisses; scroll triangles + wheel scrolling when a menu exceeds the screen; screen-edge clamping with left-flip for submenus. Actions route through `[menu update]` (→ `validateMenuItem:` enablement) + `NSApp sendAction:` — the live `NSMenu` stays the single data source, so command routing is unchanged.
- Call sites swapped from native popups: menu bar (`NppMenuBarView _trackFromIndex:`), tab context menu + tab-drop popup + status-bar part menus (`AppDelegate`), toolbar show-symbol + chevron menus (`NppToolbarView`). The menu-bar strip now paints from the same palette (dark strip, hover-band title highlight, border hairline) so strip and dropdowns match.
- **App icon:** `tools/convert_app_icon.py` — `PowerEditor/src/icons/npp.ico` → `Resources/AppIcon.icns` (manual 32bpp-DIB + AND-mask decoder + verbatim PNG entries; legacy 8bpp entries skipped, richest entry per size kept; 16/32/48/64/128/256 → iconset 16–512 px), registered via `CFBundleIconFile` + resource entry. Pixel-verbatim original artwork.
- QA seam: `describeMenu:` (row model of a live menu without showing it) + `NPP_QA_MENU_ROW` (auto-open a root submenu for captures).

**Verification:**
- Console: `NppCore self-test: ALL 47 ✅` (12 new DPI checks: MulDiv rounding incl. half-away, scale/unscale, `scaleFont` 9pt→-12/-15, `scaleFontForFactor` 150 %, `getTextScaleFactor` 100, system dpi 96, instance rescale 144 → 22→33 + menu font -18, reset) · `NppBuffer 159 ✅` · `NppEditorView 315 ✅` (14 new Phase-18 checks: accelerator formatting ×7 incl. `Ctrl+Alt+S`/F1/Del, live File-menu row model incl. disabled `Open in Default Viewer` + submenu flags, Window-menu MRU exactly-one-checked, palette+font seam). Baseline 35→47 / 301→315, zero warnings.
- Screenshots: `qa/phase18-menu/` (File menu — dark flat dropdown, Ctrl-accelerators, disabled dimming, arrows, separators), `qa/phase18-submenu/` (two-level layout, right-flush anchored at the row), `qa/phase18-lang/` (Language menu — letter submenus, arrow column), `qa/phase18-window/` (MRU with Windows ✓), `qa/phase18-tabctx/` (tab context menu at cursor). Interactive (synthesized events): hover band follows the pointer (`/tmp/p18-hover.png`), submenu auto-opens after 400 ms (`p18-subhover.png`), slide-along File→Edit (`p18-slide.png`), click executes (File→New creates `new 2`, `p18-exec.png`), ↓×3 keyboard band + Esc dismiss (`p18-kbd.png`/`p18-esc.png`).
- Host repo `git status --porcelain` clean.

**Known gaps (by design):** user-facing scale preference (51); scroll-triangle look is minimal (no NPP screenshot evidence — palette is the single tuning point); native macOS Services/appearance menus untouched (system surface, not the in-window bar).

---

## Phase 19 — File loading + encoding auto-detect ✅ (2026-11-21)

**Goal:** make `File ▸ Open…`, drag-and-drop, `open -a Notepad++`, the `NPP_QA_OPEN` seam and `File ▸ Reload` work end-to-end with the reference's exact load pipeline: BOM/UTF-16 transcoding, uchardet charset detection, `EncodingMapper` name→codepage, codepage→UTF-8 ingest, EOL + language detection, and clean reload.

**Delivered:**
- `Vendor/uchardet/` — the reference `PowerEditor/src/uchardet` tree vendored **verbatim** (26 `.cpp` + headers + the `.tab` frequency tables, which `CharDistribution.cpp` `#include`s at compile time), built as the static `UchardetLib` target; zero patches (see `Vendor/uchardet/VENDORED.md`).
- `NppCore/src/EncodingMapper.cpp` + `include/EncodingMapper.h` — the `EncodingMapper` port byte-identical (the full charset-name table, `getEncodingFromString`, `isInListA`), plus `_stricmp` in `NppBaseTypes.h` (ASCII fold, documented).
- `NppCore/src/WcharMbcsConvertor.cpp` + `include/WcharMbcsConvertor.h` — the iconv-backed converter (Tier-3): strict decode → retry with `lenIn−1` (truncated multibyte tail) → lenient pass with U+FFFD; UTF-8 pass-through with tail carry; unmapped legacy DOS codepages fall back to raw pass-through (documented gap — macOS iconv lacks CP 437/720/737/775/852/855/857/858/860/861/863/865/869). BSD iconv returns `EILSEQ` (not `EINVAL`) for truncated tails — handled.
- **Load pipeline** in `NppCore/src/Buffer.cpp` 1:1 with the reference: `loadFile`, `reloadBuffer`(+`-Deferred`), `setLoadedBufferEncodingAndEol`, `resolveLoadedEncoding`, `detectCodepage` (uchardet + the TIS-620 skip), `detectLanguageFromTextBeginning`, `loadFileData`, `copyFileContentToScintilla` (POSIX `void* fp`), `getHtmlXmlEncoding`. macOS is always UTF-8 ⇒ `isCurrentSystemCodepageUTF8()` is true, so the reference's UTF-8-system branch governs `copyFileContentToScintilla` (Tier-3, documented at the call site); `currentSystemCodepage`/`defaultCodepage` resolve to 65001; ASCII ⇒ 65001 ⇒ `resolveLoadedEncoding` ⇒ −1 + `uniUTF8_NoBOM`. `getHtmlXmlEncoding` runs on a scratch view with a throw-away document — the Tier-2 seam for Windows' `_invisibleEditView`.
- `nppGetFullPathName` (lexical `GetFullPathName` port: CWD resolve, `.`/`..` collapse, no symlink resolution — keeps dedup semantics) and `nppIsUnsupportedFileName` (Tier-1 with `PATH_MAX` 260→1024; control chars + `<>\"|` kept; trailing `.`/` ` + `CON`/`PRN`/`COMn` reserved-name rejection dropped as Tier-4) in `NppCommon`.
- **App layer** in `NppCommandDispatcher.mm`: `doOpen:` (dedup via `getBufferFromName`, unsupported-name box, create-new-file prompt, `loadFile`, `loadBufferIntoView`, `_isFileOpening`), `fileOpen` (multi-select `NSOpenPanel` + `doOpen` per pick + `switchToFile(lastOpened)` — `fileOpen`'s exact tail), `fileReload`/`doReload:alert:` (doc swap-out/in, `SCI_SETMODEVENTMASK` dance, save/restore current pos, change-history clear), `dropURLs:intoView:` (ports `Notepad_plus::dropFiles` incl. `_isFolderDroppedOpenFiles`). `IDM_FILE_OPEN`/`IDM_FILE_RELOAD` wired.
- **Drops & launch-by-file:** the editor surface drop arrives as `SCN_URIDROPPED` from the vendored Cocoa frontend (path in `scn->text` — the notification bridge now carries a `@"text"` field); the tab strip registers an `NSDraggingDestination` → `tabBar:droppedURLs:`; `application:openURLs:` loops `doOpen`.
- **Host seams** (`NppNotepadPlusHost.h`): `messageBoxYesNo`/`messageBoxOk` → `NSAlert` (headless runs answer IDNO/record); `ScintillaEditView::createLexer` (Lexilla is linked only at the App target, so `loadFileData`'s `SCI_SETILEXER` routes through the view).

**Verification:**
- Console: `NppCore self-test: ALL 73 ✅` (26 new Phase-19 checks: EncodingMapper aliases/index, `isInListA`, iconv cp1251 + Shift-JIS→UTF-8, UTF-8 tail carry, unknown-cp passthrough, `nppGetFullPathName`, `nppIsUnsupportedFileName`) · `NppBuffer 159 ✅` · `NppEditorView 333 ✅` (18 new Phase-19 checks: UTF-8-BOM+CRLF open incl. BOM strip, dedup, ASCII→−1/`uniUTF8_NoBOM`, UTF-16LE→4-byte UTF-8, Shift-JIS→932 + iconv ingest, cp1251→1251 + iconv ingest, shebang→`L_PYTHON`, clean reload, every opened document closed). Baseline 47→73 / 315→333, zero warnings.
- Standalone harness: uchardet detections cp1251 sample→1251, Shift-JIS sample→932, pure ASCII→−1, UTF-8 (no BOM)→65001.
- Screenshot `qa/phase19-load/` — `NPP_QA_OPEN` on a UTF-8-BOM CRLF text file: tab title, BOM-stripped content with CJK/Cyrillic/emoji rendering, status bar `Windows (CR LF)` + `UTF-8-BOM`.
- Host repo `git status --porcelain` clean.

**Two bugs this phase's suite caught (both fixed):**
1. The notification bridge built its `userInfo` with `stringWithUTF8String:scn->text` — `scn->text` is **not** NUL-terminated/valid UTF-8 for every notification (`SCN_MODIFIED` points into the document bytes), so a nil dictionary value threw an ObjC exception straight through the notifying `SCI_APPENDTEXT`, and Scintilla's catch-all turned it into `SC_STATUS_FAILURE` — every file load failed with "An error occurred while loading the file!". Fixed by coalescing the text field to `@""`.
2. The suite's own Shift-JIS/cp1251 sample bytes were fabricated hex that decoded to something else (`0xFB` is `ы`, not `и`), masking the real converter behaviour until the samples were regenerated from the target strings via `shift_jis`/`cp1251` encoders.

**Known gaps (by design):** session/workspace files + monitoring + the recent-file list (21); snapshot mode (24); `NPPN_*` plugin notifications (59+); `.lnk`/raw-namespace paths (Tier-4); large-file word-wrap deactivation (51+); external lexers (35); `nppLangFromExt` stays a stub until the Phase-35 `langs.model.xml` loader, so `getHtmlXmlEncoding` keeps returning −1 and extension-based language detection lands with Phase 35; folder-drops/globbing land with Phase 21; the status-bar codepage branch is now reachable (`getEncoding()` can be a real codepage).

---

## Interlude — Light menu chrome (factory Windows scheme) ✅ (2026-11-21, before Phase 20)

**Trigger:** user pixel-comparison against the live reference (CrossOver, 100 % scaling) — the Phase-18 dropdown was tuned to the DARK scheme (Preferences → Theme), but the factory default is the LIGHT Windows menu; the strip also lacked the rc mnemonic underlines and the right-aligned ＋/▼/✕ shortcuts, and the geometry had been authored from a mis-scaled capture (the old "toolbar band #F5F5F5 144..191 @2x" is actually the tab band; the toolbar is white and the strip is 18 px).

**Measured ground truth (live reference, 2× captures, 1 pt = 1 Win px):**
- Strip: `#FFFFFF`, 18 pt tall (2× 58..93), no bottom border; titles contiguous cells (label + 7 px/side), first cell at x = 0; active title = full-cell `#4F94F3` box, white text; right shortcuts ＋ ▼ ✕ = 23 pt cells flush to the right edge (glyph centers 806/829/852 in the 864 px window; `＋` U+FF0B → `IDM_FILE_NEW`, `▼` = drop list, `✕` U+2715 → `IDM_FILE_CLOSE` — all three are real `Notepad_plus.rc` items, `hideMenuRightShortcuts` default "no").
- Dropdown: `#FFFFFF`, 1 px `#A6A6A6` border, row 17 pt (26-row File menu fits 26·17 + 5·9 + borders exactly), separator band 9 pt with a full-width 1 px `#A6A6A6` line, text x = 20 (glyph column), **accelerator column left-aligned** at `20 + maxTextWidth + 5` (every File-menu accel starts at x = 237), submenu arrow right edge at width − 4.5, hover band `#4F94F3` full row (text/accel/check/arrow white), disabled `#808080`, separators full-bleed.
- Mnemonics: every `.rc` `&` label draws its underline **always** (not Alt-gated) — positions per the Win32 menu-resource rule.
- Colors: GDI colors are untagged and land raw in the display buffer; an sRGB-tagged NSColor gamut-maps (`#4F94F3` → `#5F90E9` in captures). Palette now authored in `CGDisplayCopyColorSpace(CGMainDisplayID())` → capture reads (79,146,240) ≈ reference (79,148,243).
- Toolbar band: reference reads `#FFFFFF` (the old `#F0F0F0`/`#F5F5F5` readings were the tab band); `NppToolbarView stripColor` → white.

**Delivered:**
- `tools/gen_menu_mnemonics.py` — parses the `IDR_M30_MENU` block of `Notepad_plus.rc` with the `IDM_` values resolved by compiling a dumper against `menuCmdID.h`, implements the `&`/`&&` rule, and emits `Sources/App/NppMenuMnemonics.h` (header-only, generated: 93 cmd-ID → underline-index entries, 38 POPUP-title entries, 13 menu-bar indices; the duplicate `&Language` POPUP and the `▼` shortcut handled per the runtime's `RemoveMenu`).
- `NppMenuPopupController`: light palette + `colorTitleBox`/`colorTitleBoxText`; display-color-space palette; metrics retuned (row 22→17, separator 8→9, glyph col 24→20, gap 24→5, arrow col 18→13, right margin 12→5, padV 1→2); menu font 13→12 pt (Segoe UI 9 pt = 12 px em); Windows accelerator-column model (fixed left edge via `NppMenuLevel.accelX`); arrow right-aligned; mnemonic underlines via `NppMenuItemSetMnemonic`/`NppMenuItemMnemonic` (associated object) + `+mnemonicString:index:font:color:`; type-ahead now matches the mnemonic char (falls back to first char); `describeMenu:` exposes `mnemonic`.
- `NppMenuBarView`: 18 pt strip, cells from x = 0 (7 px padding, contiguous), active-title blue box (white text + white underline), right-aligned ＋▼✕ cells with delegate additions `menuBarView:didInvokeCommand:` (IDM_FILE_NEW/IDM_FILE_CLOSE) and `dropListMenuForMenuBarView:`.
- `NppCommandDispatcher`: mnemonic association in `_addItemTo:`/`_popupInMenu:` + MRU rows; `dropListMenuForMenuBarView:` = `WindowsDlg.cpp:1339` `updateWindowsMenu` isDropListMenu port (`BuildMenuFileName(60,pos,…)`, dirty `*`, MF_CHECKED current, `IDM_DROPLIST_MRU_FIRST + pos`); `command:` handles the droplist range → `activateDoc` (`NppCommands.cpp:4417`).
- Alt-mnemonic *activation* stays a documented platform delta (no Alt-key convention for custom views on macOS); the underlines + type-ahead reproduce the user-visible half.

**Verification:** 73 + 159 + 351 self-tests green (18 new checks: 7 palette colors, 7 mnemonic-table probes, attributed-string underline range, drop-list ids/one-check). Live: File menu open + hover band (80,148,242 ≈ ref 79,148,243), idle strip with underlines + ＋▼✕, ＋ creates `new 2`, ▼ shows `new 1`/`✓ new 2` and switching works, ✕ closes the active doc. Toolbar band white. Host repo `git status --porcelain` clean.

**Remaining deltas (documented, candidates for the Phase-55 theme pass or a later polish interlude):** SF 12 pt vs Segoe UI 9 pt glyph widths (menu bars ~10 % wider — Tier-3 font delta); tab-band background 240 vs reference 245; toolbar band 26 pt vs reference 24 pt; editor-top lavender band 11 pt vs 16 pt; dark-scheme menu palette deferred to Phase 55 (the palette is now the light default, one tuning point).

---

## Phase 20 — File saving ✅ (2026-11-22)

**Goal:** make `⌘S`, `File ▸ Save`, `Save As…` and `Save a Copy As…` work end-to-end with the reference's exact save pipeline: `FileManager::saveBuffer` (Buffer.cpp:1549, 8.991), `WcharMbcsConvertor`'s save direction (UTF-8 document → target codepage, BOM, `?` default char), backup-before-save (simple/verbose), read-only/disk-full/already-opened guards, and the reference's verbatim error boxes.

**Scope decisions (documented):** `Save As…`/`Save a Copy As…` were **pulled forward from Phase 23** — they are the same `doSave` pipeline, and an untitled buffer cannot be persisted without them. `fileSaveAll`'s Save-to-All/No-to-All loop, rename/delete/move-to stay in 23; snapshot & periodic backup 24; recent-file list 21; `NPPN_FILEBEFORESAVE`/`NPPN_FILESAVED` 59.

**Delivered:**
- `WcharMbcsConvertor` **save direction** — `convert()` gained the W→A leg: lenient UTF-8→UTF-32LE (invalid bytes → `?`, matching `WideCharToMultiByte`'s default char), then UTF-32→codepage via iconv; a cut UTF-8 tail is reported through `pBytesNotProcessed` and never emitted; unmappable legacy DOS pages pass the UTF-8 bytes through (same documented gap as the load direction).
- `FileManager::saveBuffer` ported 1:1 (incl. the reference's file-scope `save_mutex`): full-read-only gate, `nppGetFullPathName` normalization, disk-space pre-check (`nppGetDiskFreeSpace` — Tier-3 `statvfs`, timeout thread dropped), `Utf8_16_Write`/`POSIX_IO_File` write with the BOM/UTF-16 LE/BE branches, codepage-conversion chunk loop, `isCopy` tail, post-save bookkeeping (`DOC_REGULAR`, clean, file-time sync, snapshot-backup delete on success — Buffer.cpp:1824-1830). v8.991 has no "safe save" temp file (removed in the 8.x refactor) — the target is written in place, like Windows. Tier-4 drops (documented at the call site): `\\?\` raw-namespace probe + 8.3 short-name dance, hidden/system attribute clear/restore around `CREATE_ALWAYS`, ADS probe + `SetFileTime` creation-time restore, and the `ERROR_ACCESS_DENIED` → UAC "runas" elevated-save machinery (shared-memory mapping + elevated second instance) — an unwritable target fails `SaveOpenFailed` and the app layer reports it; `::DeleteFile(backup)` → `::unlink`.
- `NppAppDefaults` backup section — `NppGUI::_backup`/`_useDir`/`_backupDir` (Parameters.h:815-817, factory `bak_none`); config.xml `<Backup/>` 21, Preferences UI 43, snapshot fields 24.
- **App layer** (`NppCommandDispatcher.mm`): `doSave:filename:isCopy:` (NppIO.cpp:681 — `SavingStatus` → the reference's verbatim boxes: BufferInvalidWarning, read-only/disk-full/locked-file advice with `strerror(errno)` replacing `GetLastErrorAsString` — Tier-3), `fileSave:` (1768 — backup-before-save: `bak_simple` rename-over vs `bak_verbose` `nppBackup/` + timestamped copy, `ExpandEnvironmentStrings` Tier-3 drop, FileBackupFailed `MB_YESNO | MB_ICONERROR` box, `FileAlreadyOpenedInNpp` guard, untitled → Save As), `fileSaveAs:isSaveCopy:` (1994 — `CustomFileDialog` → `NSSavePanel` Tier-2 with the current filename prefilled, duplicate guard `MB_OK | MB_ICONSTOP` "The file is already opened in Notepad++." → OK switches to the open tab, copy tail leaves the original untouched), `messageBoxWarning:title:` (MB_ICONWARNING `NSAlert`). `IDM_FILE_SAVE`/`IDM_FILE_SAVEAS`/`IDM_FILE_SAVECOPYAS` wired; `doSaveOrNot`'s YES branch now really saves.
- **Title-after-save:** the reference's `SCN_SAVEPOINT*` handlers only set the dirty flag — the window title flows through `notifyBufferChanged(BufferChangeDirty)` guarded by mainActive/subActive/currentView; the port now matches exactly (`NppAppBufferHost::notifyBufferChanged` → `updateWindowTitleFromBuffer:`), so Save/Save As rename the tab + title the way Windows does.

**One bug this phase's live QA caught (fixed + regression-checked):** the menu bar went dead whenever an **existing file** was the current buffer. `NppHasDefaultViewer` (validateMenuItem for `IDM_FILE_OPEN_DEFAULT_VIEWER`) reinterpreted the UTF-32 `wchar_t*` path as `unichar*`, corrupting the `NSString` → nil `NSURL` → `NSWorkspace URLForApplicationToOpenURL:` threw its `url != nil` assertion inside `[NSMenu update]`, which unwound the popup tracking loop and left it stuck in `_popUpInProgress` — every later menu click was ignored. (This retroactively explains the Interlude's "popup sometimes doesn't render" mystery: untitled buffers short-circuited the check via `nppDoesFileExist`.) Fixed with `NppNSStringFromW` (`wstring2string`) + empty-path/nil-URL guards; a self-test now runs `[NSMenu update]` with an existing file current and asserts no throw + the item enabled.

**Verification:**
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView 377 ✅` (26 new Phase-20 checks: save round trip + dirty clear, UTF-8-BOM / UTF-16 LE / UTF-16 BE BOM+unit order, cp1251 save bytes (Р→D0, €→88), converted CRLF lands verbatim (no save-time EOL dance), `isCopy` renames/dirties nothing, unwritable target → `SaveOpenFailed`, full-read-only gate, snapshot-backup delete on success, empty doc + BOM-only file, save-direction encode probes (1252 €→80, 1251 `?` default char, cut tail via `pBytesNotProcessed`, Shift-JIS 82 A0, invalid-UTF-8 `?`, unmappable page pass-through), post-save bookkeeping, the File-menu `[NSMenu update]` regression). Baseline 351→377, zero warnings.
- Live QA (macOS app): ⌘S on a dirty file writes it and clears the tab dot; ⌘S on `new 1` opens the `NSSavePanel`, saving renames tab + title and the doc goes clean; Save As onto a file already open in another tab shows the verbatim "The file is already opened in Notepad++." / "ERROR" stop box (matches `NppIO.cpp` `MB_OK | MB_ICONSTOP`) and OK switches to that tab without touching the file; "Save a Copy As" writes the copy and leaves the original dirty as-is; File menu renders fully with an existing file current (post-fix). Screenshots `qa/phase20-save/`.
- Host repo `git status --porcelain` clean.

**Known gaps (by design):** `fileSaveAll` + Save-to-All/No-to-All loop, rename/delete/move-to (23); snapshot/periodic backup modes + their config (24/43/21); recent-file list update + config.xml persistence of the backup prefs (21); UAC elevated save (Tier-4 — locked files get the advice box instead); Save As language-filter combo + "Append extension" checkbox (need 35's extension tables + 21's config); `%VAR%` expansion for custom backup dirs (Tier-3 — paths arrive literal); `NPPN_FILEBEFORESAVE`/`NPPN_FILESAVED` (59); function-list reload after save (34); external-change pause around the dialog (22).

---

## Phase 21 — Recent files + config.xml persistence ✅ (2026-11-22)

**Goal:** make the closed-file history behave exactly like the reference: `LastRecentFileList` (`lastRecentFileList.cpp`) — files enter the list when **closed** (`doClose`, NppIO.cpp:946), leave it when re-opened (`doOpen`, :297) or saved-as under a new name; bump-to-front, tail eviction with menu-id reuse, user cap; the File-menu recent region in both modes (flat rows, or a "Recent Files" submenu — `inSubMenu` config), plus `Restore Recent Closed File`, `Open All Recent Files`, `Empty Recent Files List`; and `config.xml` persistence — `<History nbMaxFile inSubMenu customLength><File filename=…/></History>` loaded at startup and written on quit, same file format as Windows.

**Delivered:**
- **pugixml vendored** — `Vendor/pugixml/` is the reference's own `PowerEditor/src/pugixml/` tree (1.16, MIT) copied verbatim; one documented patch (`PUGIXML_CHARCONV_FLOAT` off — `std::from_chars` float support is macOS-26-gated in libc++, this port targets 15; `strtod` branch is pugixml's own default — `VENDORED.md`). `NppXml.h` (the reference's TinyXML→pugixml shim, copied verbatim) gives ported code the reference's XML call surface, so same parser ⇒ byte-identical config-file semantics for `config.xml` and later `shortcuts.xml`/`session.xml`.
- **`lastRecentFileList.{h,cpp}` ported Tier-2 1:1** (`NppCore/`): `add`/`remove`/`clear`/`isFileInList`/`getIndex`/`getSize`/`setUserMaxNbLRF`/`lock`, bump-to-front with `popFirstAvailableID` id reuse, evicted tail's id inherited by the new row, `NB_MAX_LRF_FILE` (30) cap, `switchMode` seam. **Tier-4 replacement:** `initMenu(HMENU, idBase, existPos, accel, doSubMenu)` → `init(int idBase, bool doSubMenu)` + an App-side region rebuild — Win32's in-place `InsertMenu`/`DeleteMenu` around `IDM_FILEMENU_EXISTCMDPOSITION` has no macOS analog, so the dispatcher rebuilds the File-menu region from the live model on every open.
- **`NppParameters` core** (`NppCore/Parameters.{h,cpp}`): `load()` (the "config.xml: for per-user" chapter, Parameters.cpp:1493 — Tier-2 user dir `nppAppDefaults()._userPath` = `~/Library/Application Support/Notepad++`, `mkdir` if missing; `CopyFile(config.model.xml)` Tier-4 dropped); `getUserParametersFromXmlTree` (Parameters.cpp:2858 slimmed to the Phase-21 section — the `feed*` family joins in its own phase: GUIParameters 43, FindHistory 25, ProjectPanels/FileBrowser 30–32; the History erase/recreate dance kept verbatim); `feedFileListParameters` (:3756 verbatim — `nbMaxFile` clamp, `customLength`, `inSubMenu`, `<File>` rows); `writeRecentFileHistorySettings` (:5534), `writeHistory` (:5731), `saveLRFL` (reverse-order rewrite), `saveConfig_xml` (:1973) — all verbatim. **Port seam** `resetLRFileList()` (marked in Parameters.h): the reference never clears the list because it loads config once per process; the seam exists only for suite determinism.
- **App layer** (`NppCommandDispatcher`): owns the list (`Notepad_plus._lastRecentFileList`); `initRecentFileList` after `NppParameters::load` (Notepad_plus.cpp:680-692 — `init(IDM_FILEMENU_LASTONE + 1, putRecentFileInSubMenu())`); doOpen/doClose/fileSaveAs hooks; `saveRecentFilesOnQuit` (NppBigSwitch.cpp:3030-3036); commands `IDM_FILE_RESTORELASTCLOSEDFILE`/`IDM_OPEN_ALL_RECENT_FILE`/`IDM_CLEAN_RECENT_FILE_LIST` (NppCommands.cpp:4075/4092/4285 — the Empty-list confirm box verbatim); `_recentRowAt` = `BuildMenuFileName` truncation (`customLength` → `…` + tail, `RECENTFILES_SHOWFULLPATH` default) + mnemonic.
- **File-menu layout ground truth** (settled this phase): the menu is built with the rc's **23 static entries** (`Notepad_plus.rc:445-486`, Exit at index 22 == `IDM_FILEMENU_EXISTCMDPOSITION`); `_rebuildFileMenuRecentRegion` trims back to that shape and re-inserts — flat mode: `sep | rows | sep | Restore | Open All | Empty | sep | Exit`; submenu mode: the block lives inside a fresh "Recent Files" popup (`rows | sep | R | O | E | sep`) with a separator attached at the same position. Verified against the reference code path (`lastRecentFileList.cpp:86-160`) and pixel-for-pixel at the block bottom.
- **AppDelegate:** config bootstrap at launch (`_userPath` + `NppParameters::load` + `initRecentFileList`, list locked outside self-tests) and `applicationWillTerminate` → `saveLRFL` + `saveConfig_xml` — graceful quit persists (force-kill doesn't, same as Windows).

**Three lessons this phase (documented deltas):**
1. **`[NSMenu update]` does not fire `menuNeedsUpdate:` for a menu that is not on-screen** — the reference's `WM_INITMENUPOPUP` fires on every popup, so `NppMenuPopupController _buildLevel` now invokes the delegate explicitly before building each level (the owner-drawn popups are the app's only menu surface; tests must call it too).
2. **QA instance hygiene:** a stale/foreign instance rendered an old menu and produced a phantom "double separator" — pixel forensics on the capture, not the model, was the culprit. Always identify instances (`ps` listing) before trusting or killing a QA process; the user's own reference `notepad++.exe` and their own port instances must never be disturbed.
3. **Suite determinism with a non-empty live history:** the p21 suite snapshots the startup history via new dispatcher seams (`recentFilePathAt:`/`addRecentFilePath:` — UTF-8-lossless path round-trip), clears, runs, and restores it verbatim — a self-test must never erase the user's real history.

**Verification:**
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView 406 ✅` (29 new Phase-21 checks in three groups: model — empty/`_userMax` pickup, newest-to-front, id base + add-order ids, bump-to-front id reuse, eviction id inheritance, `setUserMaxNbLRF` trim, clear, lock; config — `<History>` + `<File>` write order, LF EOL (Tier-3), settings round trip, file-list round trip against a temp user dir with the real dir restored; integration — doOpen-remove/doClose-add hooks, flat + submenu region layouts, row truncation, the three commands, verbatim history restore + re-lock). Baseline 377→406, zero warnings.
- Live QA (macOS app): seeded `config.xml` (2 files) → File menu opens with the restored rows and exactly one separator between "Empty Recent Files List" and "Exit" (the reference capture's double line is state pollution in that long-lived CrossOver session — the code trace and its earlier capture agree with ours); graceful quit rewrites `~/Library/Application Support/Notepad++/config.xml` with the History round-trip (slim re-serialization of loaded sections). Screenshots `qa/phase21-recent/` (2).
- Host repo `git status --porcelain` clean.

**Known gaps (by design):** config.xml sections other than `<History>` — `<GUIConfigs>` docking/toolbar/status geometry (43), `<FindHistory>` (25), `<session>`/snapshot (24), `shortcuts.xml` (45), `langs.model.xml` (35); `nbMaxFile`/`inSubMenu`/`customLength` are edited by hand until the Preferences dialog (43/52 — `toggleRecentFileSubMenuMode` seam exists); the "Recent Files" submenu header comes from localization at 58 (built-in English today); WindowsDlg "Windows…" dialog deferred (the Window-menu MRU + drop-list are done); `%APPDATA%` relocation/local mode Tier-4.

## Phase 22 — External file-change monitoring ✅ (2026-11-22)

**Goal:** both external-change features of the reference. **(A) File Status Auto-Detection** (`NppGUI._fileAutoDetection`, default `cdEnabled4CurrentFile`): on app activation (WM_ACTIVATEAPP → `NPPM_INTERNAL_CHECKDOCSTATUS`), on buffer activation (:7083-7091) and on Save-As cancel, sweep the buffers (`Buffer::checkFileState` — data model ported already at 8/19) and run the reload flow: the "modified by another program" Reload box (clean/dirty wording), the "Keep non existing file" box, silent reload with `cdAutoUpdate`, caret-to-end with `cdGo2end`. **(B) View ▸ Monitoring (tail -f)** (`IDM_VIEW_MONITORING`, NppCommands.cpp:2913): a watcher per buffer follows external appends — reload + scroll to end — until the file is removed/renamed, monitoring is toggled off, or the buffer is closed.

**Delivered:**
- **`NppFileMonitor.{h,mm}`** (new, `Sources/App/`) — the Tier-3 mechanism replacing `CReadDirectoryChanges` + `CReadFileChanges` + the `monitorFileOnChange` worker thread (NppIO.cpp:66-159): an **FSEventStream** on the parent directory (`kFSEventStreamCreateFlagFileEvents`, latency 0.25 s, exact-path filter = the reference's `wcscmp(fullFileName, fn)`; `realpath` normalization because FSEvents reports canonical paths while the buffer keeps the as-opened `/var/…` form) **plus** a 250 ms serial-queue `dispatch_source` timer running the size+mtime diff against the `nppGetFileAttributesEx` baseline (the `WaitForMultipleObjects(…, 250)` timeout + `CReadFileChanges::DetectChanges()` leg — `FILE_NOTIFY_CHANGE_LAST_WRITE|SIZE`); `ItemRemoved|ItemRenamed` → stop callback (FILE_ACTION_REMOVED/RENAMED_OLD_NAME), the modified leg throttled 250 ms ("Sleep(250) — limit refresh rate"), callbacks `dispatch_async`-posted to the main queue (`::PostMessage`); stream + timer on a private serial queue (the worker thread), `stop()` idempotent, dealloc-safe.
- **Dispatcher file-status flow** (`NppCommandDispatcher`): `checkDocStatus`/`checkModifiedDocument` (NppBigSwitch.cpp:2493 / Notepad_plus.cpp:4800), `handleBufferFileStatus:` = the `notifyBufferChanged` BufferChangeStatus switch (Notepad_plus.cpp:6823-6940) verbatim — DOC_MODIFIED (Reload box through `doReloadOrNot` :2652, MB_DEFBUTTON2 "No" default when dirty via key-equivalent swap; NO → dirty+unsync; YES/`cdAutoUpdate` → `doReload` + `performPostReload:`), DOC_NEEDRELOAD (`doReload` + `SCI_DOCUMENTEND` on both views — the tail-follow path), DOC_DELETED (`doCloseOrNot` :2672 keep box, NO → `doClose` in both views — no save prompt, the reference `doClose` has none), `prepareBufferChangedDialog` (:6789 — deminiaturize + switch to the changed file; the WM_LBUTTONDOWN/UP + SCI_SETSEL anti-flicker dance Tier-4, AppKit keeps the responder across modal panels); `monitoringStartOrStopAndUpdateUI` (:9225 — start/stop + user read-only + refresh via the post-command notification instead of `checkMenuItem`/`_toolBar.setCheck`); the `IDM_VIEW_MONITORING` handler with both refuse boxes verbatim ("The document is dirty. Please save the modification before monitoring it." / "The file should exist to be monitored.", title "Monitoring problem"); `createMonitoringForBuffer:` (one watcher per buffer, `std::unordered_map` — ARC retains the ObjC values, proven live); the doClose watcher-stop through the new `willCloseBufferHook` (NppIO.cpp:910-916); the `_fileAutoDetection` pause around the Save-As panel (NppIO.cpp:2033-2044); the activation check in `NppViewManager.notifyBufferActivated` (gated `cdEnabled4CurrentFile`, `getNeedReload` guard — :7083-7091).
- **AppDelegate wiring:** the status switch runs **before** the active-view guard (the reference's "Only event that applies to non-active Buffers" — `prepareBufferChangedDialog` activates the changed file itself); `NSApplicationDidBecomeActiveNotification` observer → `checkDocStatus` (the WM_ACTIVATEAPP port), registered after the startup self-tests; the suites pin `_fileAutoDetection = cdDisabled` for the whole test block (a real user gets the box; the suite drives the sweep explicitly) and restore it after.
- **Test seams:** `fileStatusConfirmHandler` block property (covers all four modal boxes — Reload, Keep, both Monitoring-problem), `monitoringWatchCount` diagnostic; QA env hooks `NPP_QA_AUTODETECT=<mask>` and `NPP_QA_MONITOR=<path>`.

**Three lessons this phase (documented deltas):**
1. **Reference status semantics:** only `saveBuffer` sets `DOC_REGULAR` again — after a reload the flag stays `DOC_MODIFIED`, and `checkFileState` reports "status always 'changes', even if from modified to modified" (a fresh timestamp mismatch re-fires `BufferChangeStatus` every sweep). First-draft assertions expecting `DOC_REGULAR` post-reload were wrong; the suite now asserts the reference behavior.
2. **`CFRunLoopRunInMode` returns as soon as it has handled one source** — an iteration-count spin (80 × 0.05 s) can quit after ~0.2 s, and the async monitor→main-queue handoff raced it. Async waits need a real clock budget (`CFAbsoluteTime` deadline), not iteration counts.
3. **`doOpen` does not activate an already-loaded buffer** (the reference `loadBufferIntoView` `addBuffer` branch, :4923) — the caller activates via `switchToFile` (fileOpen's tail, NppIO.cpp:2409). Suites and QA hooks must mirror that tail; only the single-clean-untitled replace branch activates inside `loadBufferIntoView`.

**Verification:**
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView 426 ✅` (20 new Phase-22 checks in two groups: auto-detect — silent `cdAutoUpdate` reload, Reload box YES/NO paths incl. verbatim texts + "Reload" title, dirty lose-changes wording, `cdDisabled` gate, current-file vs all-files sweep, `cdGo2end` caret at end; monitoring — start (flag + user-RO + menu check + one watcher), external append followed to end, second append, toggle-off, dirty refuse box, missing-file refuse box, delete auto-stops the watcher, doClose stops the watcher; plus the suite restore check — pref/watchers/user history). Baseline 406→426, zero warnings.
- Live QA (macOS app, 4 shots `qa/phase22-monitoring/`): ① external modify + re-activation → verbatim "Reload" box, Yes default (clean variant); ② `NPP_QA_AUTODETECT=6` → silent reload, tab stays clean; ③ tail-follow — 35 external appends followed, view + caret at document end (Ln 56 / Pos 2,356), eye icon on the tab; ④ delete + re-activation → verbatim "Keep non existing file" box; "No" closes to "new 1" without a save prompt (reference `doClose` has none). App activation must actually cycle (verify frontmost = Finder before the external write) — a no-op activate fires no notification, hence no sweep, exactly like Windows.
- Host repo `git status --porcelain` clean; user `config.xml` restored from backup after QA.

## Phase 23 — Batched file operations: Save All / Close All family / Rename / Move to Recycle Bin ✅ (2026-11-22)

**Goal:** the File menu's batched/named-document commands — the complete rc set of 9: `IDM_FILE_SAVEALL` (Sa&ve All), `IDM_FILE_RENAME` (&Rename…), `IDM_FILE_CLOSEALL` (Clos&e All), the Close Multiple Documents submenu (`CLOSEALL_BUT_CURRENT`/`BUT_PINNED`/`TOLEFT`/`TORIGHT`/`UNCHANGED`) and `IDM_FILE_DELETE` (Move to Recycle Bin). Save As/Save a Copy were pulled forward to Phase 20; the plan's "new-from-template" has **no `IDM_` command in the reference** (dropped); move-to/clone-to-other-view live in the View menu (ported 10/14).

**Delivered:**
- **FileOps category on `NppCommandDispatcher`** (NppIO.cpp:1204-1767/1907-2000/2097/2346 + Notepad_plus.cpp:2587-2700): `fileCloseAllDeletingBackup:` (per-view close loops + buffer dedup set, NppIO.cpp:1213) and `fileCloseAllGiven:` (the `BufferViewInfo` batch the variants funnel through), `fileCloseAllToLeft/ToRight/ButCurrent/ButPinned/Unchanged` (NppCommands.cpp:409-438 — BUT PINNED / UNCHANGED answer **No** internally: no save prompts, verbatim); `fileSaveAll` (NppIO.cpp:1958 — dirty count 0 → false, exactly-1-and-current → direct `fileSave`, else `fileSaveAllConfirm`), `fileSaveAllConfirm` (:1907 — `_saveAllConfirm` gate; "Always yes" = IDRETRY → pref off + confirm, the Prefs checkbox itself is Phase 43), `doSaveAll` (Notepad_plus.cpp:2633 — DoSaveAllBox "Are you sure you want to save all modified documents?…", Yes/Always yes/No, title "Save"); `doSaveOrNot:isMulti:` (the multi branch = the five-button DoSaveOrNotBox IDD_DOSAVEORNOTBOX — Yes/No/Cancel/"Yes to all"/"No to all", IDRETRY/IDIGNORE only enabled when multi); `fileRename:` (NppIO.cpp:2097 — **on-disk branch**: `fileSaveAs` pipeline with the scripted rename panel, `FileManager::moveFile`, re-point + reload all views showing the buffer; **tab branch** for untitled buffers: verbatim — no `normalizeTabName`, `oldFileNamePath == tabNewName` check before trim, trim, duplicate check via `findBufferByName` over both views' tabs, `setFileName` + `setUntitledTabRenamedStatus(true)`); `fileDelete:` + `doDeleteOrNot` (Notepad_plus.cpp:2683 — verbatim OK/Cancel box, "Recycle Bin" wording kept; failure → "Delete File failed" MB_OK; `doClose` in both views — the recent-list add happens in doClose's hook, NppIO.cpp:946-954, *not* in fileDelete).
- **`NppFileOps.mm`** (new, `NppCore/src/`) — `nppTrashFile` (declared in `NppFileStatus.h`): `-[NSFileManager trashItemAtURL:resultingItemURL:error:]` = Tier-2 mapping of `SHFileOperation FO_DELETE | FOF_ALLOWUNDO | FOF_NOCONFIRMATION` (Buffer.cpp:1191): Finder Trash keeps the per-volume "Put Back" metadata a manual `~/.Trash` move would lose; never prompts (Notepad++ shows its own `doDeleteOrNot` box first). `FileManager::moveFile` (Buffer.cpp:1218 — `MoveFileExW MOVEFILE_REPLACE_EXISTING|COPY_ALLOWED|WRITE_THROUGH` → `rename(2)`, `EXDEV` → copy + `unlink` = COPY_ALLOWED) and `deleteFile` implemented in `Buffer.cpp` (the reload/deferred helpers moved ahead of them).
- **`NppStringInputPanel.{h,mm}`** (new) — StringDlg port (UserDefineDialog.h:394 + .cpp:1620, template IDD_STRING_DLG 150×60 DLU): static label above a full-width edit, OK (DEFPUSHBUTTON/⏎) / Cancel (Esc), WS_SYSMENU close box = IDCANCEL (`windowShouldClose:` → stopModal Cancel), goToCenter over the app window, initial text preselected; the `CustomEditProc` restricted-character filter (`filenameReservedChars = <>:"/\|?*` + tab, NppIO.cpp:64) + `EM_SETLIMITTEXT` (`langNameLenMax−1`) live in `controlTextDidChange:` — offending characters never enter the field, same rule for pastes.
- **Enablement** (`validateMenuItem:`, = `checkDocState`): Save All = `isSeveralDirty` (Notepad_plus.cpp:2755-2772 — current dirty or any other dirty buffer, i.e. dirty count ≥ 1); Move to Recycle Bin = `isFileExisting` (:2790); Save As + Rename = `!curBuf->isInaccessible()` (:2815-2816 — placeholder documents are factory-off until Phase 24, so effectively always enabled — Rename's tab branch is exactly what makes untitled buffers renamable); the Close All family has **no enablement anywhere in the reference** → no `validateMenuItem:` cases (default YES), verified by source audit.
- **Test seams + QA hooks:** `fileOpsConfirmHandler` (text, title) → button return (covers every batched box incl. the MB_OK infos via `fileOpsConfirmBox:title:`), `fileOpsInputAnswer` (Rename Current Tab field text), `fileOpsRenameAnswer` (Rename save-panel path, nil = Cancel); the pre-existing single-file `doSaveOrNot:` now consults the same handler. QA env: `NPP_QA_PHASE23=<mode;paths>` visual modes (saveall/closemulti/delete/tabrename — deterministic state + the modal, instance killed during capture so nothing is saved or trashed), `NPP_QA_PHASE23_TRASH=1` opts the suite into the real Finder-Trash round trip.
- **Button-return convention** (new code + seam): NSAlert constants — First = Yes/OK, Second = No / "Always yes", Third = Cancel, Fourth = "Yes to all" (IDRETRY), Fifth = "No to all" (IDIGNORE); local `NSAlertFourthButtonReturn`/`NSAlertFifthButtonReturn` (AppKit names only 1000-1002). `fileRename`/`fileSaveAll` post the `NppCommandDidDispatchNotification` repaint pulse (the reference repaints via menu-close focus + `WM_SIZE`).

**Four lessons this phase:**
1. **MB_OK info boxes must route through the seam too** — the two "Rename failed" + "Delete File failed" boxes initially used raw `messageBoxOk` and stalled the suite behind a real modal. A stuck suite = a modal: enumerate the instance's windows by `unix id` through System Events and read the alert text (this is how the block was diagnosed). All batched boxes now go through `fileOpsConfirmBox:title:`.
2. **UTF-32 `wchar_t` → `NSString` truncation, again**: `stringWithCharacters:(const unichar *)wcharPtr` silently truncates ASCII paths (the wchar_t NUL bytes end the string) — found in the single-file `doSaveOrNot:` message and `NppStringInputPanel.nsFromW:`; both now use the `NppNSStringFromW` UTF-8 hop. `grep stringWithCharacters Sources/App` is clean by policy.
3. **NSAlert width tracks the message text** — the first StringDlg draft (NSAlert + accessory field) clipped the field under the short "New name" label; the panel is laid out directly (NSPanel, fixed width like the Win32 dialog).
4. **The scripted input panel records a box before the result box** (duplicate/empty tab-rename tests expect 2 boxes), and the visual hook must wait for the ~2 s suites before firing — capture script v2 polls the suite log, then the modal window, then captures the union of the instance's windows.

**Verification:**
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView 454 ✅` (28 new Phase-23 checks: Save All — DoSaveAll box + all-dirty save, no box once `_saveAllConfirm` off, single-dirty direct save, enablement both states; Close All family — save-dirty-and-leave-one, Cancel aborts with all tabs open, silent close when nothing dirty, BUT THIS/LEFT (incl. first-tab no-op)/RIGHT/UNCHANGED/BUT PINNED ranges, mid-batch Cancel keeps the already-answered closes; Rename — on-disk move + buffer re-point, panel Cancel keeps the file, tab rename of an untitled buffer, duplicate + empty tab names refused with the verbatim "Rename failed" boxes, no-change = silent no-op; Delete — Cancel keeps file + buffer with the verbatim box, vanished file → verbatim "Delete File failed", real Trash round trip (opt-in: file in Trash, buffer closed, history keeps the path), suite-restore check — pref/history/demo document). Baseline 426→454, zero warnings.
- Live QA (macOS app, 4 shots `qa/phase23-fileops/`): ① DoSaveAll box over two dirty documents (verbatim text, Yes/Always yes/No); ② Close All five-button DoSaveOrNotBox ("Yes to all"/"No to all" enabled); ③ DoDeleteOrNot box with the full path + "Recycle Bin" wording; ④ Rename Current Tab panel (title + "New name" label verbatim from NppIO.cpp:2139-2142, preselected "new 1", close box = Cancel) over the restored demo document.
- Host repo `git status --porcelain` clean; user `config.xml` byte-identical to the pre-phase backup (QA instances are SIGKILLed while their modal is up — nothing saved, no config write); user's CrossOver `notepad++.exe` untouched throughout.

**Decisions locked:** `fileCloseAllDeletingBackup:`'s parameter is the gui backup-delete flag (factory-off; the snapshot-mode `NoBackupDoSaveFile` branches stay dormant until Phase 24); fileDelete does **not** touch the recent list — doClose's hook adds the closed path (NppIO.cpp:946-954); fileRename's tab branch is 1:1 verbatim (no name normalization).

**Known gaps (by design):** snapshot-mode + periodic-backup branches in `fileCloseAll*` (24); `NPPN_FILEBEFORE*`/`FILERENAME*`/`FILEDELETE*` plugin notifications (59); monitoring re-arm on clone/move-to-other-view (24+); `<GUIConfig name="ConfirmSaveAll">` persistence (43); the panel/box strings stay English until localization (58); the Prefs ▸ MISC "save all confirm" checkbox (43).

**Known gaps (by design):** incremental-find re-init inside the status switch (25); `NPPN_FILEDELETED`/`NPPN_FILECLOSED` plugin notifications (59+); snapshot-mode backup delete inside `doClose` (24); monitoring re-arm on `moveToOtherView`/clone (23); the auto-detection Preferences UI + `<GUIConfig autoDetect>` persistence (43); tray-icon restore branches Tier-4.

## Phase 24 — Sessions: session.xml round trip, snapshot backups, the quit tail ✅ (2026-11-22)

**Goal:** the session engine — `session.xml` (the reference's exact format) written and parsed with full fidelity, the startup restore, the corruption fallback, snapshot-mode backup files + the periodic backup task, the Load/Save Session commands, and the complete quit sequence (the `WM_CLOSE` tail).

**Delivered:**
- **`NppParameters` session chapter** (Parameters.cpp:1590-1885/4832-5015): the `sessionFileInfo`/`FileBrowserRootsInfo`/`Session` structs verbatim (FILETIME pair as `NppFileTime`, `Position`/`MapPosition` reuse); `loadSessionXml()` hooked into `load()` (the `_rememberLastSession` gate, the `.inCaseOfCorruption.bak` fallback swap — `ReplaceFile` → two `rename(2)` calls, Tier-2), `getSessionFromXmlTree` (attribute-for-column map + `<Mark>`/`<Fold>` child nodes; `backupFilePath` re-confined under `<userPath>/backup/<basename>` — the reference's `PathFindFileName` re-join, Tier-2), `loadSession(Session&, path, bSuppressErrorMsg)` (`An error occurred while Loading Session!` + `Could not Load Session` boxes), `writeSession` (attribute order verbatim incl. `userReadOnly = _isUserReadOnly && !_isMonitoring`, the `untitleTabRenamed` only-when-set rule, `map*` set, the pre-overwrite `.inCaseOfCorruption.bak` copy + the post-write double-check + the `.fail2Load` restore tail); config feeds for `RememberLastSession`/`KeepSessionAbsentFileEntries`/`Backup` (`isSnapshotMode`/`snapshotBackupTiming`); port seam `resetSession()` (suite re-runs — the reference fills `_session` once per process).
- **Snapshot engine** (`Buffer.cpp:1293-1470` port): `FileManager::backupCurrentBuffer` (`backup_mutex`, dirty ∧ modified gate, `<userPath>/backup/<name>@<strftime %Y-%m-%d_%H%M%S>`, `uniUTF8_NoBOM`→`uni8Bit` verbatim, `.tmp`+rename for untitled, `setModifiedStatus(false)` after the write, session-save tail when the backup path is new), `deleteBufferBackup`, `Buffer::newPlaceholderDocument` (both verbatim "File inaccessible" boxes, the one-shot `theWarningHasBeenGiven` + `isPlaceHolderEnabled` pair, headless host = IDNO), `bufferBookmarkLines`/`addBookmarkLines` (the scratch-view doc-pointer walk = the reference's `_invisibleEditView` parking). `MARK_BOOKMARK`/`MARK_HIDELINES*`/`NB_FOLDER_STATE` moved into `NppScintillaEditView.h` (core needs them).
- **Snapshot timer:** `Notepad_plus::backupDocument` (Notepad_plus.cpp:8982) worker thread → a GCD `dispatch_source` timer on a private queue hopping to main (Tier-2), interval `max(1000, _snapshotBackupTiming)`, stopped by `_isTerminating` (the `g_bNppExitFlag` counterpart) + re-armed on a cancelled quit.
- **`doOpen` 6-parameter port** (NppIO.cpp:213): the snapshot load branch (backup file as the content source + `setLoadedDirty`), `isFileSession` → `fileLoadSession` branch, `isReadOnly` (session `userReadOnly` entries), LRFL remove; `loadSession` (NppIO.cpp:2494) verbatim — absent-entry drop vs placeholder, lang via the new `nppLangMenuTitles` table (the session `lang` attribute = the Language-menu display name, e.g. `lang="None (Normal Text)"` — `getLangFromMenu`/`getLangFromMenuName` mirror `_buildLanguageMenu`'s 95 strings), fold states, `setPosition`/`setMapPosition`, bookmark injection through the scratch view, tab activation + `switchEditViewTo`; `getCurrentOpenedFiles` (capture: active indices, per-tab marks/fold states, monitoring → `userReadOnly="no"` on disk); `fileLoadSession` (in-place load; the multi-instance re-exec branch Tier-4), `fileSaveSessionPanel` (`NSSavePanel` + the "Save Folder as Workspace" accessory, `UTType` filter when `_definedSessionExt` is set — `allowedFileTypes` is deprecated on the 15.0 target), `fileSaveSessionToPath:includeFileBrowser:`, `saveSession`/`saveCurrentSession`.
- **Quit tail** (`quitSessionTail`, NppBigSwitch.cpp:2936-3060): backup → capture → LRFL lock → `fileCloseAll(NO, isSnapshotMode)` (the `NoBackupDoSaveFile` 3-button box wired into the `fileOpsConfirmHandler` seam) → `saveLRFL` + `saveConfig_xml` → guarded `saveSession` → `loadedSessionFilePath` write-back. `applicationShouldTerminate:` runs it synchronously; Cancel → `NSTerminateCancel` + timer re-arm; `applicationWillTerminate` keeps a guarded fallback save (`nppSessionSavedAtExit` = the reference's `_isNppSessionSavedAtExit`).
- **Close/delete-backup wiring:** `doClose` gained `doDeleteBackup:` (the reference's `doClose(id, whichOne, doDeleteBackup)`), the close-family dispatcher call sites pass `isSnapshotMode()`, `fileClose` keeps the `isSnapshotMode && !isCloned` exception; `Buffer::setModifiedStatus(true)` now rides the SCN_MODIFIED insert/delete branch (NppNotification.cpp:73 "for the backup system" — the notification bridge gained the `modType` field), cleared by `saveBuffer`'s backup tail (Buffer.cpp:1589).
- **Startup order:** suites → `loadLastSession` (when `_rememberLastSession`) → snapshot timer → activation observer → QA hooks; the demo document survives only when the loaded session opens zero files (the loadBufferIntoView single-clean-untitled replace branch otherwise).

**Three lessons this phase:**
1. **`writeSession` writes `backupFilePath` verbatim** — the path confinement is the READ side (`getSessionFromXmlTree` re-joins the basename under `<userPath>/backup/`). A first-draft assertion expecting the write side to sanitize was wrong; the suite now asserts both directions separately.
2. **`setText` does not cross the Scintilla save point** — programmatic whole-text replacement via `SCI_SETTEXT` leaves the undo/save-point state untouched, so `isDirty`/`isModified` never flip. Snapshot tests must edit through the real editor path (`appendText` → SCN_MODIFIED → the save point + `_isModified`), which is also what a user does. The same lesson applies to `_isModified`: nothing in the port set it until the SCN_MODIFIED → `setModifiedStatus(true)` wiring landed; without it `backupCurrentBuffer` silently returns false.
3. **`loadSession` clears `theWarningHasBeenGiven` at entry** (NppIO.cpp:2499) — a suite that pre-answers the one-shot placeholder box must re-answer it per load: the host `messageBoxYesNo` gained the `hostYesNoHandler` seam (null in normal use), and the suite asserts the verbatim box fired exactly once per load.

**Verification:**
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView 512 ✅` (58 new Phase-24 checks in ten groups: factory flags + the `isSnapshotMode()` gate; `isFileSession` (dot added, case-insensitive); `writeSession`→`loadSession` round trip (attribute fidelity incl. the timestamp low/high pair, `tabColourId`, `map*`, `<Mark>`/`<Fold>`, the read-side backup confinement, the corrupt-file silent parse); `loadSessionXml` + the `.inCaseOfCorruption.bak` fallback swap + the pre-overwrite `.bak`; snapshot backup lifecycle (naming, content, `_isModified` clear, `saveCurrentSession` gate, `fileSave` deletes the backup); close-in-snapshot-mode deletes the backup; `loadSession` apply/drop/placeholder (verbatim box once, `DOC_INACCESSIBLE` placeholder, lang/pinned/bookmarks/active tab); `getCurrentOpenedFiles` capture (Language-menu display name, marks, active index); `fileSaveSessionToPath`; `quitSessionTail` end-to-end against temp dirs (save-on-quit, session written with the pre-close capture, one new document left, redirected config.xml) + the suite-restore check (prefs, real session, history, demo document). Baseline 454→512, zero warnings.
- Live QA (macOS app, 4 shots `qa/phase24-session/`, `NPP_QA_PHASE24=<mode>` hook — seeds `/tmp/npp_qa_p24` with a session written through the port's own `writeSession`, redirects `_userPath`, the real App Support directory is never touched): ① `load` — startup restore: alpha.txt + pinned beta.txt tabs, beta active (`activeIndex="1"`), session content intact; ② `placeholder` — the verbatim "File inaccessible" box over the loaded tabs (alpha shows its restored bookmark on line 2); ③ `savesession` — the Save Session panel with the "Save Folder as Workspace" accessory (the reference's checkbox, NppIO.cpp:2984); ④ `nobackup` — snapshot-mode quit with a dangling `backupFilePath` → the verbatim `NoBackupDoSaveFile` box ("Your backup file cannot be found (deleted from outside)…", Yes/No/Cancel). QA instances are SIGKILLed during capture.
- Host repo `git status --porcelain` clean; user `config.xml` byte-identical to the pre-phase backup; user `session.xml` byte-identical; no `backup/` directory and no new `session-*.xml` files in the user's App Support tree (the suite + QA run entirely in temp trees); the user's CrossOver `notepad++.exe` untouched throughout.

**Decisions locked:** snapshot mode is factory-ON in the reference (`_isSnapshotMode = true`, Parameters.h:871) and `isSnapshotMode()` = `_isSnapshotMode && _rememberLastSession && !_isCmdlineNosessionActivated` — the user's live config (`isSnapshotMode="yes"`, timing 3000) therefore runs with the timer live; the earlier "factory-off" notes in the Phase-20/23 gap lists were corrected. `quitSessionTail` saves the session BEFORE the close prompts complete (the reference's order: capture → lock → close → save); Cancel → `NSTerminateCancel` + re-arm. `fileLoadSession` always loads in place (the reference's "another instance is running" re-exec branch is Tier-4 — no multi-instance launcher yet). The session `lang` attribute is the Language-menu display name (the port's `nppLangMenuTitles` table mirrors `_buildLanguageMenu`); old `session-<pid>.xml` files with `lang="normal"` in the user's Library are pre-format port test artifacts, not reference format.

**Known gaps (by design):** the FileBrowser roots section (`<FileBrowser>` write/read + the Save-Session checkbox state) — Phase 47; workspace-file sessions (`isFileWorkspace`) — Phase 47; `NPPN_SESSIONSTARTED`/`SESSIONENDED`/`SNAPSHOTDIRTYFILELOADED` plugin notifications — Phase 59; individual tab colours on load (`setIndividualTabColour`) — Phase 38; the hidden-language (`_excludedLangList`) fallback in `loadSession` — Phase 43; the `-nosession` command-line flag — Tier-4 (no command line yet, the flag stays false); session-load recursion guards for embedded session files stay verbatim (recursive sessions are skipped by the reference itself).

## Phase 25 — Finder engine + Find dialog ✅ (2026-11-23)

**Goal:** the search core and the Find tab — `FindReplaceDlg`'s dialog-free engine (`Searching` + `processFindNext`) ported into `NppCore`, the Find dialog 1:1 from the rc template, the `config.xml` FindHistory/FindWindowPosition chapters, and the Search-menu commands (`Find`, Find Next/Previous, Select-and-Find, Volatile Find).

**Delivered:**
- **`NppFinder.h/.cpp` (new NppCore module)** — the dialog-free finder: `FindOption`/`SearchType`/`FindStatus`/`FindNextType`/`MatchPosition`/`DIALOG_TYPE` verbatim (FindReplaceDlg.h:36-160), `DIR_DOWN/DIR_UP`, `NotIncremental`; `Searching::convertExtendedToString` (:132 — `\n \r \t \0 \\ \x \u \d \o \b` + the digit-count table, unknown escapes literal), `readBase` (:225), `buildSearchFlags` (FindReplaceDlg.h:141 — WHOLEWORD/MATCHCASE + the vestigial upper SCFIND_REGEXP_* bits, ignored by Scintilla 5.6.9 exactly as on Windows), `displaySectionCentered` (:290 — POSITIONBEFORE/AFTER EOL snap, GOTOPOS+SETANCHOR, CHOOSECARETX); `processFindNext` (:3028) — the search-zone walk (selection → target → document ends), wrap-around with `FSEndReached`/`FSTopReached`, zero-length-match calltip (SCI_CALLTIPSHOW), extended-mode expansion, the macro STOPRECORD tail; message builders ported verbatim: `nppBuildNotFoundMessage` (`&`→`&&` escape, 32-char truncate, scope suffix), `nppGetScopeInfoForStatusBar` (selection > wrap > backward > forward), `nppBuildNotFoundReason` (the pebkac hint suppressed in the most-lax mode); combo-history vector ops (`nppAddText2History`/`nppUpdateComboHistory`/`nppSaveComboHistory`/`nppFillComboHistory` — index 0 = top, the empty-first-entry = saveEmpty marker).
- **Editor seam** (`NppScintillaEditView.h`): `getSelection()` (Sci_CharacterRangeFull, the reference's crange) + `searchInTarget(wchar_t*, len, from, to)` — SETTARGETRANGE + SEARCHINTARGET with the UTF-8 conversion (Tier-2: docs are always SC_CP_UTF8, so `WcharMbcsConvertor::wchar2char` reduces to the UTF-8 hop); the host's `max(lenOfText2Find, strlen)` quirk kept.
- **`FindHistory` + `NppGUI` slice** (Parameters.h/.cpp): the struct verbatim (4 combo lists, 4 max-counts 30/30/30/20, the option flags incl. `searchMode`/`transparency`/`transparencyMode`/`isSearch2ButtonsMode`/`regexBackward4PowerUser`/`findDlgHighlightMatches`/incremental settings); `feedFindHistoryParameters` + `writeFindHistory` verbatim (host attribute names, `getRangeDefaultAttribute` — new helper: out-of-range → default, distinct from the existing clamp helper); the `FindWindowPosition` GUIConfig feed (the nested-attr gate: an incomplete node reverts to the previous rect) + `writeFindWindowPosition` (targeted node update/append — the host rebuilds the whole GUIConfig family in `writeGUIParams`, Phase 43); `_findWindowPos` as `NppDockRect` (Win32 top-left convention) + `_findWindowLessMode` + `_fillFindFieldWithSelected/_SelectCaret/_Threshold`; port seam `resetFindHistory()` (suite re-runs).
- **`NppFindDialog.h/.mm`** — the Find tab: titled+closable fixed-size NSWindow (rc 411×197 DLU ×1.5 = 617×296 + 18px bottom strip; the host's WS_THICKFRAME free-resize is Tier-2 — not ported); NSSegmentedControl 5-tab strip with only Find enabled (Replace/FiF/FiP/Mark greyed with Phase-26/27/28 tooltips); rc template flattened (Tier-2: Win32 group boxes are sibling frames, AppKit NSBox hosts its content — boxes decorative, controls at exact rc dialog coordinates; the Transparency checkbox keeps the host's border-breaking opaque patch); MessageBeep/FlashWindowEx → NSBeep + requestUserAttention (Tier-2); transparency checkbox+slider → `NSWindow.alphaValue` = value/255 (always / onLosingFocus modes, range 20–200); less mode hides wholeword/case/Search-Mode/dotNL/transparency, height 56×1.5+18, toggle ˄/˅ at 168↔40 DLU; highlight-all = visible-lines window scan (`SCI_GETFIRSTVISIBLELINE`+2×`SCI_LINESONSCREEN`) with `FINDDLG_HIGHLIGHT_INDIC` (30, styled in Phase 7) + 250 ms debounce + 100000-iteration guard; combo history = the core vector model; `win32PositionRect`/`capturePosition` convert the Cocoa frame → Win32 RECT via the primary-screen height.
- **Dispatcher wiring** (`_findDialog` = `_findReplaceDlg`): `IDM_SEARCH_FIND` (doDialog + setSearchTextWithSettings), `IDM_SEARCH_FINDNEXT/FINDPREV` (dialog options + last text, the `isCreated()` no-op guard, wrap messages to the dialog strip), `IDM_SEARCH_SETANDFINDNEXT/PREV` (first-time create hidden, selection → field, FindNormal forced), `IDM_SEARCH_VOLATILE_FINDNEXT/PREV` (fresh lax FindOption — case/word off, wrap, normal; the dialog stays hidden); Find Next/Previous menu enablement (Notepad_plus.cpp:704-705 disabled at startup, `doDialog` :5085-5086 enables); the quit tail gained `saveFindHistory` + `writeFindWindowPosition` + `writeFindHistory` before `saveRecentFilesOnQuit` (the reference's saveGUIParams→saveFindHistory→saveLRFL→saveConfig_xml order). Buffer activation re-runs `updateMatchHighlighting` (the NPPN_BUFFERACTIVATED tail).
- **Suite + QA hooks:** `_runPhase25SelfTests:` (74 checks) + `NPP_QA_PHASE25=<find|notfound|wrap|less>`; seams `findNextClicked:`/`findPrevClicked:`/`resizeToggleClicked:`/`setHighlightMatchesChecked:`/`reloadHistoryFromParameters`.

**Three lessons this phase:**
1. **`kill -TERM` does not run the AppKit quit tail** — the first config-chapter check diffed after a TERM quit and saw nothing; the tail only runs through the real quit path (`⌘Q`/menu/AppleScript quit → `applicationShouldTerminate:` → `quitSessionTail`). QA instances SIGKILL/SIGTERM-die without writing config — which is exactly why QA stays side-effect-free; the real-quit verification must use `osascript … to quit`.
2. **The ObjC `-execute:` bridge posts the frontend notifications; the raw C++ `execute()` seam does not** — a dialog find selects the match correctly but the main status bar's CUR_POS keeps its pre-find value until the next user-driven editor update. Windows routes everything through one `ScintillaEditView::SendMessages`, so SCN_UPDATEUI always fires. Accepted as a seam limitation (documented; revisit when the notification bridge moves under the C++ seam).
3. **Scintilla's backward search is half-open**: `FindText(min>max)` scans `[max, min)` — an occurrence ending exactly at the search start is not found backward (the first "foo" at 0 is skipped when searching up from 3). The wrap-around tests must account for it; the engine code itself is verbatim and matches the host.

**Verification:**
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView 586 ✅` (74 new Phase-25 checks in eight groups: the `convertExtendedToString` table (incl. `\0`, `\x41`, `\u00e9`, `\d065`, `\o101`, `\b01000001`, literal fallbacks); `readBase`; `buildSearchFlags`; the live engine (forward/backward/case/whole-word/wrap both directions/no-wrap not-found/extended `\n` across the EOL/empty-text no-op/selection placement); the combo-history model (dedup-to-top, empty ignored, saveEmpty marker, fill order); the message builders (wrap scope, `&&` escape, 28-char+`…` truncate, scope precedence, most-lax no-reason); the config.xml chapters through a redirected temp tree (attribute fidelity, round trip, the incomplete-FindWindowPosition revert, the out-of-range `searchMode` fallback); the dialog integration (menu gate, create-once, button find, the F3/F3+Shift⇧-style dispatcher paths, SETAND, VOLATILE, saveFindHistory snapshot, dismiss); + the suite-restore check. Baseline 512→586, zero warnings.
- Live QA (macOS app, 4 shots `qa/phase25-find/`, `NPP_QA_PHASE25=<mode>` hook, instances SIGKILLed): ① `find` — dialog over the corpus, "foo" searched, first match selected, highlight-all boxing every occurrence (incl. FOO case-off + foo-bar); ② `notfound` — the dialog strip reads the verbatim `Find: Can't find the text "zebra-never-here" in entire file` (no pebkac reason in the most-lax mode); ③ `wrap` — find from the document end → `Find: Reached document end, first occurrence from the top found.` with the first match selected; ④ `less` — reduced mode: combo + Find Next + ˅ toggle only.
- Real-quit config check: graceful quit writes exactly two new chapters — `<GUIConfig name="FindWindowPosition" …isLessModeOn="no" />` + `<FindHistory …/>` (host attribute names, factory defaults, no `<Find>` children with an empty history) — and nothing else; re-baselined to `/tmp/p25_config_baseline.xml`. (The SIGTERM-quit observation above: no chapters — documents lesson 1.)
- Host repo `git status --porcelain` clean; the user's CrossOver `notepad++.exe` untouched throughout.

**Decisions locked:** the find messages go only to the dialog's own bottom strip when visible (never the main status bar — the host's `setStatusbarMessage` targets the dialog); wrap notifications are set by the caller after the engine returns FSEndReached/FSTopReached; the host's Search-menu items are always enabled — the handlers guard on `isCreated()` (the port mirrors this with the commandState gate matching Notepad_plus.cpp:704's startup disable); VOLATILE find uses a fresh factory `FindOption` (case/word OFF), not the dialog's; `isSearchUnicodeCharOnAnsi` → always false (Tier-4, UTF-8-only documents); the macro STARTRECORD resume branch is deferred with the macro recorder (Phase 35), STOPRECORD kept verbatim.

**Known gaps (by design):** the Replace/Mark/Find-in-Files/Find-in-Projects tabs — Phases 26–28 (the tab strip + the disabled siblings are live); the regex branch (radios present, `BoostRegexSearch` engine) — Phase 26; `Count`/Find-All/`In selection` search zone — Phase 27 (the search-zone code is already in the engine, the Mark-tab controls gate it); incremental search bar — Phase 27; the `regexBackward4PowerUser` message box — Phase 26 (the no-action guard is live); the free-resize host window (WS_THICKFRAME) + min-size drag metrics — Tier-2 fixed size; the dialog's owner-drawn dark/light parity follows the system appearance (the editor chrome's fixed light palette is the known theming gap, Phase 43+).

## Phase 26 — Boost.Regex engine + Replace logic ✅ (2026-11-23)

**Goal:** the second half of `FindReplaceDlg` — make regular-expression search actually work by giving Scintilla the same regex provider Windows uses (Boost.Regex through `SCI_OWNREGEX`), and port the Replace tab: single-step Replace, Replace All, Replace All in All Opened Documents, the swap button, the In-selection scope and the `config.xml` replaces list.

**Delivered:**
- **Boost.Regex vendored + wired (the phase's keystone).** `boostregex/` copied verbatim to `Vendor/boostregex` (1.8 MB: `BoostRegExSearch.cxx`, the ANSI/UTF-8 document iterators and the bundled `boost/` regex headers; the `*.mak` files excluded) and built as a new `BoostRegexLib` static target; `-DSCI_OWNREGEX -DBOOST_REGEX_STANDALONE` added to `ScintillaLib` (the default regex factory at `Document.cxx:3650` is guarded by it, while the call site :2362 is not, so the provider resolves from `BoostRegexLib` when the app links it after Scintilla) **and** to `NppCore` (the `g_exceptionMessage` extern is inside the same `#ifdef`). The four vendored targets (Scintilla, BoostRegex, Lexilla, Uchardet) now set `GCC_WARN_INHIBIT_ALL_WARNINGS`: vendored code is never edited, the port's own targets stay zero-warning.
- **`nppGetBoostRegexErrMsg()`** (`NppFinder`) — the host's `SCI_GETBOOSTREGEXERRMSG` hop (`ScintillaWin.cxx:2264` copies the engine's global) needs no message on macOS: the port reads `g_exceptionMessage` (`BoostRegExSearch.cxx:274/284/348`) directly, so `setStatusbarMessageWithRegExprErr` and the regex-error strip keep the reference's behaviour verbatim.
- **Engine additions** (`NppFinder.h/.cpp`): `ProcessOperation` + `FindReplaceInfo` verbatim; `nppProcessRange` (:3523 — the search loop with `SCFIND_REGEXP_EMPTYMATCH_NOTAFTERMATCH` so zero-length matches are counted, the `FIND_INVALID_REGULAR_EXPRESSION` (-2) marker, the `_startRange`/`_endRange` advance with `replaceDelta`, per-op branches); `nppProcessAll` (:3397 — the read-only gate + its message, the scope ladder (direction → CountAll-in-selection → wrap/entire → in-selection override), `SCI_SETMODEVENTMASK` off/on, `Buffer::setModifiedStatus(true)` tail, the in-selection re-select + `SCI_SCROLLRANGE` + empty-zone uncheck/disable); `FIND_STATUS_REPLACE_END`/`FIND_STATUS_TOP_REACHED_TEXT`; the replace count/scope message builders. ProcessFindAll/ProcessMarkAll land in 27–28 — until then they take the engine's default branch (the reference's unhandled-op path).
- **Seams**: `replaceTarget`/`replaceTargetRegExMode` (`SCI_REPLACETARGET`/`SCI_REPLACETARGETRE` with the UTF-8 hop — `$n`/`\n` substitution happens inside `BoostRegexSearch::SubstituteByPosition` with `boost::format_all`, same as Windows); `getCurrentBuffer`/`setCurrentBuffer` on the `ScintillaEditView` seam (+ `NppEditorViewEngine` overrides); `FileManager::getScratchView()` (the reference's `_invisibleEditView` merged into the FileManager scratch view).
- **`NppGUI` slice**: `_confirmReplaceInAllOpenDocs` (factory true), `_replaceStopsWithoutFindingNext`, `_inSelectionAutocheckThreshold` (factory 1024 = `FINDREPLACE_INSELECTION_THRESHOLD_DEFAULT`), `_findDlgAlwaysVisible`.
- **Replace tab** (`NppFindDialog`): the rc Replace controls at their exact DLU coordinates (`IDREPLACEWITH`, the split-button swap, `IDREPLACE` + `IDC_REPLACEANDSTOP`, `IDREPLACEALL`, `IDC_REPLACE_OPENEDFILES` + `IDC_CONFIRMREPLACEOPENDOCS`, the *untitled* `IDC_REPLACEINSELECTION` group + `IDC_IN_SELECTION_CHECK`); `enableReplaceFunc` both branches (the Find/Replace visibility matrix + `_currentStatus`), `doDialog`/tab-strip switching with the caption; `hideOrShowCtrl4reduceOrNormalMode` with the per-tab `_reduce2hide_*` lists; `fillFindHistory`/`saveFindHistory`/`reloadReplaceItems` for the replaces list (saveEmpty=true — an empty replacement is a real history entry); `processReplace:replace:` (select-or-replace single step, the replace→find chain, replace-and-stop, the wrap/"replace from top" strips, the read-only refusal, the pebkac tooltip, the `_statusbarTooltipMsg` keep-an-error-already-on-the-strip rule); `replaceAllClicked:` (undo-grouped `nppProcessAll`, count+scope strip, the invalid-regex strip, the empty-zone uncheck tail); `replaceAllInOpenedDocsClicked:` with the "Are you sure?" gate (`MB_OKCANCEL|MB_DEFBUTTON2|MB_TASKMODAL` → NSAlert with Cancel as the key-equivalent default); the swap button (`BS_SPLITBUTTON` → NSButton + attached 3-item menu: ⇅ swap / ⤵ find→replace / ⤴ replace→find, `_swapButtonStatus`); `updateInSelectionOnActivate` (the `WM_ACTIVATE` logic → `windowDidBecomeKey`: empty/multi/rectangle selection disables the box, the threshold auto-checks it); `regexBackwardMsgBox` (OK opens + focuses the Find tab) wired into the dispatcher's F3-backward and the dialog's Find Previous; the regex radio side effects in `searchModeChanged:` (whole-word disabled, Find Prev gated, ". matches newline" enabled).
- **Dispatcher**: `IDM_SEARCH_REPLACE` (doDialog REPLACE_DLG + `setSearchTextWithSettings`); `IDM_SEARCH_FINDPREV` regex branch now raises the notice; `replaceInOpenedFiles` (`Notepad_plus.cpp:1321`, the `WM_REPLACEALL_INOPENEDDOC` hop) — both document tabs, cloned buffers skipped via `getIndexByBuffer`, read-only buffers skipped, each buffer's document parked on the scratch view (`SCI_SETDOCPOINTER` + `setCurrentBuffer`), a per-buffer undo group around `nppProcessAll(ProcessReplaceAll, isEntireDoc)`, invalid-regex break → the regex-error strip, the "Replace in Opened Files: N occurrence(s) was/were replaced." strip, the scratch document/buffer restored. Dirty dots: the reference reaches `setDirty` through the invisible view's `SCN_SAVEPOINTLEFT` branch (`NppNotification.cpp:110-116`), which the port's scratch-view filter deliberately does not mirror — so changed buffers are `setDirty(true)`d directly (Tier-2 equivalent, documented at the call site).
- **Tier-2 rendering**: `NppMultilineButtonCell` for the `BS_MULTILINE` buttons (macOS 26's push-button cell lays out exactly one line and ignores `titleRectForBounds:` — the cell keeps AppKit's bezel and draws the wrapped two-line title itself); the untitled `GROUPBOX` → `NSBox` with no title (AppKit's default "Title" string is suppressed); `BS_SPLITBUTTON` → NSButton + attached menu; the QA hook pins Aqua (dark mode is Phase 55, the QA corpus is light).
- **Suite + QA**: `_runPhase26SelfTests:` (49 checks) + `NPP_QA_PHASE26=<replace|regex|inselection|opendocs|confirmdlg>` (temp config tree + a "user-placed" dialog position through the reference's own `_findWindowPos` restore path); seams `replaceClicked:`/`replaceAllClicked:`/`replaceAllInOpenedDocsClicked:`/`swapClicked:`/`applySwapModeAtIndex:`/`setSearchMode:`/`updateInSelectionOnActivate`/`findFieldText`/`replaceFieldText`/`inSelectionChecked`/`inSelectionEnabled`/`openedDocsReplaceRunner`/`openDocsConfirmHandler`/`regexBackwardAlertHandler`.

**Three lessons this phase:**
1. **`SCI_OWNREGEX` is a build-wide contract, not a per-target flag.** With the flag only on Scintilla the provider linked and regex search worked, but `NppCore` could not see the `g_exceptionMessage` extern (it sits inside the same `#ifdef`), so the "invalid regular expression" strip would silently stay empty. Any target that reads the engine's regex state needs the flag too.
2. **`-1` and `-2` mean different things and the error text is perishable.** `SCI_SEARCHINTARGET` returns the provider's status: `-1` = no match, `-2` = `FIND_INVALID_REGULAR_EXPRESSION`. The check must run before the "not found" branch, and `g_exceptionMessage` is cleared on *every* compile attempt — so the message has to be read immediately after the failing call (the dialog's `processFindNext` wrapper does it there, which is what keeps the "not found" message from overwriting the regex error).
3. **A seam must stand in for the modal, not for the handler.** `regexBackwardMsgBox` first returned the canned answer straight away, skipping the reference's IDOK tail (`doDialog(FIND_DLG)` + focus the regex radio); the suite's `currentStatus == FIND_DLG` check caught it. Same rule as the Phase-23 file-ops seams: fake the button press, keep the behaviour.

**Verification:**
- Build: **zero warnings** (port targets), `BoostRegexLib` added to the app link line after `ScintillaLib`; the four vendored targets build with warnings inhibited and no source edits.
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView 635 ✅` (49 new Phase-26 checks in five groups: **the Boost engine proof** — char-class match, `\b` boundaries, capture groups, `$1` and `\1` substitution, invalid regex → non-empty error text, a later valid compile clears it; **`nppProcessAll`** — case-off Replace All (6 + exact text), one undo restores the document (the BEGIN/ENDUNDOACTION group), regex Replace All with `$1`, extended Replace All expanding `\n` (and replacing `FOO` case-off), CountAll, zero-length `^` counted + the empty-match flag, invalid regex → `-2`, in-selection scope + the re-select-length-delta tail (a length-changing replacement is required to prove it), read-only buffer no-op; **the Replace tab** — `doDialog`/tab switching both ways, the select-or-replace single step + the replace→find chain, replace-and-stop, the Replace All button, the replaces list in history, swap / copy find→replace / copy replace→find, the in-selection activation matrix (empty selection disables, ≥ threshold auto-checks), dialog in-selection scoping, the empty replaced zone unchecks + disables, regex F3-backward raises the notice and OK opens the Find tab, read-only refuses Replace and Replace All; **Replace All in All Opened Documents** — two extra tabs seeded, every tab replaced, every buffer dirty (the tab dots), the scratch buffer restored, the confirm-cancel aborts, the tabs closed again; **config.xml** — the `<Replace>` entries incl. the empty saveEmpty marker, round trip with `_nbMaxFindHistoryReplace`). Baseline 586→635, zero warnings.
- Live QA (macOS app, 5 shots `qa/phase26-replace/`, `NPP_QA_PHASE26=<mode>` hook, instances SIGKILLed against a temp config tree): ① `replace` — the Replace tab 1:1 (Find what / Replace with / swap ⇅ / Replace + replace-and-stop / Replace All / the two-line "Replace All in All Opened Documents" + its confirm checkbox / Close, the untitled In-selection group, empty strip); ② `regex` — `(\d{4})-(\d{2})-(\d{2})` → `$3/$2/$1` flips all three dates, strip `Replace All: 3 occurrences were replaced in entire file`; ③ `inselection` — threshold auto-check, only line 2 becomes `bravo QUUX charlie`, strip `…in selected text`, the re-selected zone visible; ④ `opendocs` — three tabs all red/modified, strip `Replace in Opened Files: 6 occurrences were replaced.`; ⑤ `confirmdlg` — the "Are you sure?" gate with Cancel as the default.
- Housekeeping: host repo `git status --porcelain` clean; the user's CrossOver reference untouched throughout; the port's live `session.xml`/`backup/` were cleared of the untitled placeholders the self-test launches had written (3 entries + 2 snapshot backups), so the next launch starts as a fresh untitled document.

**Decisions locked:** `Ctrl+H` stays unbound (⌘H is macOS Hide — documented in the accelerator table; Replace is reachable from the Search menu); `NPPM_INTERNAL_DOCMODIFIEDBYREPLACEALL` is not ported (its two consumers — tab hotspots and `NPPN_GLOBALMODIFIED` plugins — are unported; the current-document path drives the dirty state through the normal save-point notification and the scratch loop calls `setDirty` directly); `setCodePageForInvisibleView` is a Tier-4 no-op (documents are always `SC_CP_UTF8`); the `nppParamInst._isFindReplacing` guard and `saveInMacro` arrive with the macro recorder (Phase 35); the Count/Find-All/Mark buttons stay disabled with their Phase-27/28 tooltips.

**Known gaps (by design):** `Count`, `Find All in Current Document`, `Find All in All Opened Documents` (Search Result panel) and the Mark tab + incremental search bar — Phases 27–28 (the engine branches already exist); `BS_MULTILINE` parity for the Find-tab-side siblings lands with those buttons; the free-resize dialog (`WS_THICKFRAME`) and `NppDarkMode` styling of the dialog chrome — Tier-2 / Phase 55; `_regexEmptyStringFound` is produced by the engine but only consumed by the Count/Mark tooltips (Phase 27).

## Phase 27 — Mark tab + Count + incremental search bar ✅ (2026-11-23)

**Goal:** the Mark half of `FindReplaceDlg` — Mark All with the mark indicators, Bookmark line, Purge, Clear all marks, Copy Marked Text — plus the Find tab's Count button and the `FindIncrementDlg` incremental search (F3-family, "1/6" nth-status, red not-found field) as a native shell band row.

**Delivered:**
- **Engine** (`NppFinder.h/.cpp`): the `ProcessMarkAll` branch (indicator `SCE_UNIVERSAL_FOUND_STYLE` fill + `STYLE_NPPSEARCHTARGET` on the current hit, the Bookmark-line path adding `MARK_BOOKMARK` per line, the zero-length guard — `SCI_INDICATORFILLRANGE` with length 0 is undefined, the reference skips it too); `ProcessMarkAll_IncSearch` (the incremental variant on `SCE_UNIVERSAL_FOUND_STYLE_INC`); `nppClearMarks` (the purge-all-marks hop — indicators reset + bookmarks removed + the in-selection re-clean); the `_doPurge` pre-pass (`ProcessMarkAll` with purge clears first, :433); the `FIND_STATUS` messages for the Mark/Count strips ("Mark: N matches in …", "Count: N matches in …", scope ladder shared with Phase 26).
- **`MatchPosition` fixed to the reference verbatim** (`FindReplaceDlg.h:113-117`): `intptr_t start = -1; end = -1;` — the port's earlier `size_t = 0` silently broke every `match.start > -1` nth-guard (the incremental bar showed "0/6").
- **Mark tab** (`NppFindDialog`): the rc Mark controls at their DLU coordinates (Mark what / Mark All / Unmark All / the Mark feature group: Bookmark line, Purge, Copy Marked Text, Mark action: Find Next/Prev, Bookmarks group: Next/Prev/Purge/Delete/…); `enableMarkFunc` + `enableMarkAllControls` implement the tab control matrix (the Mark trio is hidden on the Find/Replace tabs regardless of less-mode — `_reduce2hide_find` does NOT carry it, FindReplaceDlg.h:523/:4306; the borderless In-selection group stays shown on all three tabs in normal mode); the per-tab default button (`setKeyEquivalent`: Find→Find Next, Replace→none, Mark→Mark All); `markAllClicked:` (undo-grouped, the regex-error tooltip on invalid regex, backward rules), the Bookmark/Purge/Clear/Copy handlers (`markedToClipRunner` → the dispatcher's `IDM_SEARCH_MARKEDTOCLIP` path — marked text to the clipboard through the real command); the Count button on the Find tab (`countClicked:` — read-only CountAll, "Count: N matches in …" strip).
- **Incremental search bar** (`NppIncrementalSearchBar.h/.mm` — the `FindIncrementDlg` port, :6571+): a child view of `NppShellContentView` (the reference's child-dialog-in-parent-window pattern — the shell gained a band slot `setIncrementalSearchBar:` + `relayoutBars`, bottom row above the status bar / top row below the toolbar per `incrementalSearchAtTop`); Find field + prev/next + Match case / Highlight all / Count checkboxes + the nth-status label, all at the rc's 880-DLU coordinates; the EN_CHANGE search (`FirstIncremental` semantics — re-search from the selection, wrap, the "1/6" nth/total via the `MatchPosition` list), Return/Shift+Return/↑/↓ key routing, the selection-seeded open (main-window accelerator seeds the field from a non-empty selection then shows — `NppCommands.cpp:1589-1604`; the bar-side accelerator repeats the search when the field has focus, focuses-only otherwise, :6700-6710); ⌥⌘I (`IDM_SEARCH_FINDINCREMENT` → `incrementalSearchToggle` block installed by AppDelegate); persistence of the three checkboxes + top/bottom through `config.xml` (`incrementalSearch` attributes).
- **Dispatcher**: `IDM_SEARCH_MARK` (doDialog MARK_DLG + `setSearchTextWithSettings`), `IDM_SEARCH_FINDINCREMENT`, `markedToClipRunner`.
- **QA-surfaced fixes (real bugs, fixed here):** ① the `MatchPosition` sentinel above; ② `SCI_INDICATOREND` is not a "mark present" probe (it returns the end of the run *including zero-runs* → docend, not 0) — presence checks use `SCI_INDICATORVALUEAT != 0`; ③ **`NppFileMonitor::_postToMain` use-after-free** — the GCD hop captured the buffer pointer; a close/toggle racing an in-flight block left `monitoringStartOrStopAndUpdateUI:` dereferencing a dead `Buffer` (crash report 14:01, `EXC_BAD_INSTRUCTION` in `FileManager::beNotifiedOfBufferChange`) — the block now re-checks the (weak) monitor at execution time, the macOS stand-in for the Windows queue draining before the watcher thread exits; ④ the band background must be drawn (`drawRect:` filling `windowBackgroundColor`) not a layer `CGColor` — a layer color resolves once at init and keeps the wrong appearance; ⑤ the red not-found field colors the **window's shared field editor** (`fieldEditor:forObject:`) — while the field is first responder the editor paints over the cell's background — re-applied on `controlTextDidBeginEditing:` (the `WM_CTLCOLOREDIT` always-re-queried semantics); ⑥ the field keeps no target/action (Enter routes solely through `control:textView:doCommandBySelector:` — the action double-advanced).

**Three lessons this phase:**
1. **Signedness is semantics.** The reference's `intptr_t start = -1` sentinel is load-bearing: widened to `size_t` the code still compiled, still "worked", and silently disabled every "has a match?" branch. Port sentinel types verbatim, don't normalize them.
2. **A result value is not a presence flag.** `SCI_INDICATOREND` answers "where does the current indicator's run end" — for a zero-length run that's the start, and after a fill-all it can be docend; tests that ask "is anything marked?" must sample `INDICATORVALUEAT`. Same class as Phase 26's "-1 vs -2".
3. **GCD hops inherit no Win32 lifetime.** `PostMessage` to a live window always finds the window; `dispatch_async` finds whatever is left. Anything posted from a watcher must re-validate its subject at execution time — the buffer can die between posting and running (doClose stops monitoring, then frees). Bonus lesson: an `@interface` category *declares*, it does not *create* — `fieldEditorForView:` was an unrecognized-selector exception that AppKit swallowed into the run loop, killing `didFinishLaunching` mid-suite with a half-built UI and no console trace.

**Verification:**
- Build: **zero warnings** (port targets).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView 684 ✅` (49 new Phase-27 checks: engine mark/purge/clear/in-selection/zero-length/invalid-regex; the Mark tab matrix (trio hidden on Find/Replace, group visible on all tabs) + Mark All/Bookmark/Purge/Clear/Copy + the regex-error tooltip + backward rules; Count messages; incremental First/Next/Prev + nth/total + match-case + not-found + highlight-all + top/bottom geometry + close + the selection-seeded re-open; `config.xml` marks/incremental attributes round trip). Baseline 635→684.
- Live QA (5 shots `qa/phase27-mark/`, `NPP_QA_PHASE27=<mark|bookmark|count|incsearch|incnotfound>` hook on a temp config tree, Aqua-pinned, instances SIGKILLed): ① `mark` — Mark tab with 6 indicators, strip "Mark: 6 matches in entire file"; ② `bookmark` — Bookmark line → bookmark margin icons on every match line; ③ `count` — Find tab (no Mark trio) + "Count: 6 matches in entire file"; ④ `incsearch` — band at the bottom, "1/6", Highlight all + Count checked, all hits highlighted; ⑤ `incnotfound` — the red `BCKGRD_COLOR` field with white text + "Phrase not found".
- Housekeeping: host repo `git status --porcelain` clean; the user's CrossOver reference untouched throughout; no port instance left running.

**Decisions locked:** the incremental band is a shell band row (not a floating panel) — the reference is a borderless child dialog painted with the parent's background, pinned to the parent's bottom edge; the "no reflow" width behavior is kept (the rc is 880 DLU ≈ 1320 pt; at narrower windows the status label clips, exactly like the reference which has no `WM_SIZE` handler); ⌥⌘I is the Incremental Search accelerator (the reference's F3-family entries keep their function-key forms); `displaySectionCentered` centers with the caret at `posEnd` for both directions.

**Known gaps (by design):** the 256-colour mark picker (`ColourPicker`) — Phase 34; the Search Result panel behind "Find All in …" — Phase 28; `NPPN_GLOBALMODIFIED` plugin notifications — plugin phase; `NppDarkMode` dialog styling — Phase 55 (the QA corpus pins Aqua).

## Phase 28 — Find in Files + Search results panel ✅ (2026-11-24)

**Goal:** the Find in Files half of `FindReplaceDlg` — the FiF tab (filters/directory/recursion/hidden options), the file-system walker with mask + directory-exclusion semantics, the `ProcessFindAll` engine branch reporting through the `Finder` "Search results" window, `Replace in Files`, the Progress window with Cancel, and the F4/F7 result navigation — 1:1 with `Notepad_plus.cpp:1902-2570` + `FindReplaceDlg.cpp:3909/5920-6372` (the `Finder` class lives in that file too).

**Delivered:**
- **Path matchers** (`NppCommon.cpp` — the `shlwapi!PathMatchSpecW` replacement): `nppPathMatchSpec` (linear `*`-backtracking matcher, case-folded through `towlower` — the Windows `PathMatchSpecW` semantics), `matchInList` (the filters list with `!` inversion), `matchInExcludeDirList` (`!folder` excludes the current level only, `!+\folder` every level — the `level++`-at-walker-entry arithmetic of `getMatchedFileNames` ported verbatim), `allPatternsAreExclusion` (a filters list of nothing but exclusions ⇒ implicit `*.*`), plus `cutString` and `nbDigitsFromNbLines` (the line-number margin width).
- **Walker** (`NppFinder.cpp` `nppGetMatchedFileNames`, `Notepad_plus.cpp:1946-1998` verbatim control flow, Tier-3 mapping): `FindFirstFile`/`FindNextFile` → `opendir`/`readdir`; directory = `stat` `S_ISDIR` (follows symlinks, like Windows resolving reparse points); `FILE_ATTRIBUTE_HIDDEN` → the dot-prefixed-name convention (dirs only — hidden *files* are never skipped, exactly like the reference); trailing separator is `L'/'` (the reference appends `L'\\'` — Tier-3); the `NppMatchedFileNameProgress` callback fires per entry and drives the Progress window + Cancel (a `false` return aborts the walk — `findInFiles` then reports nothing).
- **Engine sink seam** (`NppFinder.h/.cpp`): `FoundInfo` (buffer/view + line + text + column, the fields the panel needs) + `NppFinderSink` (`addFileNameTitle`/`foundLine`/`addFileHitCount`/`addText`, `std::string` UTF-8 across the seam) threaded as trailing params of `nppProcessAll`/`nppProcessRange` — `NppCore` never sees AppKit; `ProcessFindAll` gained the sink branch (per-hit `foundLine`, flush + `addFileHitCount` at each file tail, the one-entry-per-line merge, the `inSelection` clip). FileManager grew `createSearchDocument`/`releaseSearchDocument`/`loadFileContentForSearch` (on-disk files load into the scratch view for the engine — always `SC_CP_UTF8`, the reference's `setCodePageForInvisibleView` hop is a Tier-4 no-op).
- **Search results window** (`NppSearchResultWindow.h/.mm` — the `Finder` port): a Phase-17 dockable panel ("Search results", `registerDockablePanel:` through the AppDelegate `finderCreator` seam) hosting a bare Scintilla view with the vendored Lexilla `searchResult` lexer (`CreateLexer("searchResult")`, the markings-struct address passed as the lexer property — the reference's only channel, `:4013-4016`); the grammar is verbatim — `beginNewFilesSearch` (`:6265`, `SCI_SETSEL(0,0)` ⇒ **newest search prepends**) + `addSearchLine` (`Search "…"` line) + `addFoundLine` (`Line N: text`) + the file-header lines with hit counts; searches **accumulate** unless `FinderConfig purgeBeforeEverySearch="yes"`; F4/⇧F4-style click-to-open (`createSearchDocument` + activate + select the hit through the dispatcher), context menu (copy/clear/wrap/purge/one-entry-per-line toggles writing the FinderConfig flags), fold markers follow `folderStyle` (`:6371-6372`), `NppFinderSinkShim` bridges the C++ sink to the panel.
- **Progress window** (`NppProgressPanel.h/.mm` — the `Progress` port, `FindReplaceDlg.cpp:7020-7175`): titled window (the `WS_POPUP|WS_CAPTION` dialog — caption = `Searching "…"` header), path row (`SS_PATHELLIPSIS` → `NSLineBreakByTruncatingMiddle`), right-aligned `Hits: N`, determinate bar, centered Cancel (⎋); the search stays **synchronous on the UI thread** (exactly like the reference) with a `NSModalSession` pumped per file (`runModalSession:` — the `IsDialogMessage` pump counterpart), a `_pumping` re-entry guard (the Cancel action runs inside a pump) and `isCancelled` mirroring the reference's `_hwnd == NULL → false` (an unopened panel never cancels — which is also what keeps the suite/QA runs, where the panel is suppressed, from aborting).
- **FiF tab** (`NppFindDialog`): the rc FiF controls at DLU coordinates (Filters + `(?)` tip, Directory + `...` browse + `<<` set-from-current-doc, In all sub-folders / In hidden folders, Find All / Replace in Files / Close); `enableFindInFilesFunc` (`:5621`, the `enableFindInFilesControls(true, ·)` matrix flattened) + the hide/show matrices + the tab strip (FiF = index 2; Find in Projects stays disabled with the Phase-29 tooltip); `findAllIn:` (`:3909` — the scope switch: current document / all opened / file system → the dispatcher runners) + the Find tab's Find-All pair (`IDC_FINDALL_INCURRENT`/`IDC_FINDALL_INOPENED`); Replace in Files behind the `MB_YESNO|MB_DEFBUTTON2` confirm (NO keeps the dialog), on-disk rewrite through the scratch view with the changed-only write + the `Replaced N occurrences`/summary strip (the dialog strip is written only while the dialog is visible — the reference's `setStatusbarMessage` targets the active view); the two new combos join the history fill/save order; less-mode fix: `hideOrShowCtrl4reduceOrNormalMode` now touches only the *current tab's* `_reduce2hide_*` list (the FiF list does not carry Backward/Wrap/In-selection — the blanket hide had leaked them onto the FiF tab).
- **Dispatcher** (`Notepad_plus.cpp:1902-2570` flows): `IDM_SEARCH_FINDINFILES` (open the dialog on the FiF tab); `findAllInRunner` op switch → `findInFiles` (walker + `createFilelistForFiles` with the 50 ms-throttled cancel callback + per-file engine loop + `(N hits in M files of K searched) [mode]` summary), `findInFilelist` (Finder context-menu "search in these files"), `findInOpenedFiles` (unique buffers across *both* views — a sub-view buffer absent from the main tab counts, so the summary can say "of N+1 searched"; the scratch view is skipped), `findInCurrentFile:` (the opened-document path); `replaceInFiles`/`replaceInFilelist` (same walk, undo-grouped replace per file, dirty buffers skipped per `fif_ignoreunsavedChangesInOpenedFiles`); `IDM_SEARCH_GOTONEXTFOUND`/`IDM_SEARCH_GOTOPREVFOUND` (F4/⇧F4 — next/prev hit in the panel, open + select) and `IDM_FOCUS_ON_FOUND_RESULTS` (F7 — focus the panel), plus the three Search-menu items ("Search Results Window", "Next/Previous Search Result").
- **Settings:** the `FinderConfig` GUIConfig chapter (`Parameters.cpp:6510-6516/7800-7808` — `wrappedLines`/`purgeBeforeEverySearch`/`showOnlyOneEntryPerFoundLine`/`fif_ignoreunsavedChangesInOpenedFiles`) + `writeFinderConfig()` in the dispatcher quit tail.
- **QA-surfaced fix (real bug, fixed here):** the less-mode blanket hide above (caught by the `fif` QA screenshot — Backward/Wrap/In-selection showed on the FiF tab); the `_qa28` capture harness also proved the window-raise ordering lesson (see below).

**Three lessons this phase:**
1. **Put the seam at the lowest layer that both sides can see.** The reference's `ProcessFindAll` calls `getFinder().addFoundLine(...)` straight through a global; the port's `NppCore` must stay AppKit-free. The sink interface (`NppFinderSink`, plain C++, `std::string` at the boundary) lives in `NppCore` and the panel implements it through a shim — the engine keeps the reference's call sites, the UI keeps ownership, and the suite can mock the sink without any AppKit.
2. **A pump is a re-entrant door.** The reference searches synchronously and pumps messages for the Progress dialog; the port's `NSModalSession` pump lets the Cancel action run *inside* the search loop — it needs a re-entry guard, and the "window gone means never cancel" rule (`Progress::isCancelled` reading `_hwnd == NULL`) must be ported *first*, or the suite's suppressed-progress runs abort instantly.
3. **Grammar is behavior.** The panel **prepends** each new search (`beginNewFilesSearch` = `SCI_SETSEL(0,0)` + add), *accumulates* searches unless purged, counts opened docs as *unique buffers across both views*, and the summary reads `(N hits in M files of K searched) [Normal]` with no "Mode:" prefix — tests written against a guessed "append + clear + Mode: …" grammar would have shipped four wrong behaviors that the reference UI shows at a glance.

**Verification:**
- Build: **zero warnings** (port targets).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView 758 ✅` (74 new Phase-28 checks: matchers/`cutString`/`nbDigits`; walker recursion, hidden dirs, `!+\`/`!\` exclusions, `*.*` + exclusion-only lists, file sizes, cancel-aborts-walk; the mock-`NppFinderSink` contract (title/hit/count/flush order, one-entry-per-line merge); Finder grammar through a standalone panel; F4 open+select through the dispatcher on a temp file; dialog flows — current doc 6 hits, in-selection 4, opened docs 6×tabs, FiF 9 hits/7 files/8 searched, non-recursive 6, bad-dir abort, Replace-in-Files confirm NO/YES + on-disk rewrite + strip + no scratch-buffer leak; FinderConfig chapter + inheritance). Baseline 684→758.
- Live QA (5 shots `qa/phase28-fif/`, `NPP_QA_PHASE28=<fif|results|nofind|findall|progress>` hook on a temp config tree + corpus, Aqua-pinned, instances SIGKILLed): ① `fif` — the FiF tab with filters/directory/recursion set, Find in Projects disabled; ② `results` — the docked Search results panel: `Search "TODO" (4 hits in 3 files of 3 searched) [Normal]`, file headers + `Line N:` hits; ③ `nofind` — the zero-hit summary with the dialog staying open (the reference's no-hit focus rule); ④ `findall` — Find-tab Find All in Current Document → `new 1 (3 hits)` + match highlighting; ⑤ `progress` — the Progress window (header/path/`Hits: 137`/bar/Cancel) over the main window. Capture-harness lesson: AppKit raises reorder the AX window list — windows are raised by *name*, biggest first, so the smaller dialog/Progress windows land on top of the main window in the shots.
- Housekeeping: host repo `git status --porcelain` clean; the user's CrossOver reference untouched throughout; no port instance left running.

**Decisions locked:** the search stays synchronous on the UI thread with the per-file `NSModalSession` pump (the reference has no search worker thread — only message pumping); the walker contract is "a directory argument ends with the separator" and the port appends `L'/'` (Tier-3); the panel owns the engine sink via `finderCreator` (the suite/QA override it to own standalone unregistered panels); F7/F4/⇧F4 keep their function-key forms (⌘-chord conversions are reserved for letter keys); `FindInFinderDlg` (volatile Finders, `createFinder`) is deferred to Phase 29 (✅ landed there); the Find-in-Projects tab is **not** part of that unit — it gates on the Project Panel and moves to **Phase 48** (segment 3 stays disabled; tooltip + code comments corrected in 29).

**Known gaps (by design):** `FindInFinderDlg` + volatile Finders — landed in Phase 29 ✅; the Find-in-Projects tab — Phase 48; the project-panel docking (`ProjectParser`/`FunctionList` siblings) — Phases 40-41; plugin notifications around FiF — plugin phase; `NppDarkMode` styling of the panel/dialog — Phase 55 (the QA corpus pins Aqua); the "Search Results Window" title strings localize with the localization phase.

## Phase 29 — Find Characters in Range + style-based copy/cut actions ✅ (2026-11-24)

**Goal:** finish the Search menu — the Find Characters in Range dialog (`FindCharsInRangeDlg`, a raw byte scan over the document), "Style All Occurrences of Token Using Nth Style" (`IDM_SEARCH_MARKALLEXT1-5`), the binary clipboard trio (Copy/Cut/Paste in Raw), and "Find in search results" (`FindInFinderDlg` + volatile Finder panels + the "Search only in found lines" gate) — 1:1 with `NppCommands.cpp:555-705/1726-1751/1913` + `Notepad_plus.cpp:2183-2266` + `NppBigSwitch.cpp:510-518` + `FindReplaceDlg.cpp:1097-1240/3377-3388/3474-3479/3707-3759/3808-3818/4065-4160/6409-6537` + `WinControls/FindCharsInRange/FindCharsInRange.cpp`.

**Delivered:**
- **Find Characters in Range** (`NppFindCharsInRangeDialog.h/.mm` — the `FindCharsInRangeDlg` port): the rc at DLU coordinates (three range radios Non-ASCII 128–255 / ASCII 0–127 / Custom + the `ES_NUMBER` 3-digit range edits + the `–` static, Direction group, Wrap around, Find/Close); the `WM_INITDIALOG` state verbatim (:43-52 — Non-ASCII + Down checked, edits disabled with 0/255, `goToCenter`); the `WM_COMMAND` enable matrix (:108-125 → `rangeRadioChanged:`/`updateRangeEnabledState` — Custom enables both edits; the `–` static is re-tinted, not disabled, per :70-78); `getRangeFromUI` (:228-263) — custom-input validation (parse, ≤255, start ≤ end) raises the reference's **"Range Value problem"** alert; Escape == IDCANCEL (:127). Engine: `nppFindCharInRange` (`FindCharsInRange.cpp:166-224` verbatim — raw byte scan 0–255, no encoding assumption: `startPos -1 → down ? 0 : totalSize-1`, up-without-wrap starts at `totalSize-2`, wrap continues from the other end); the hit is selected `(found, found+1)` down / `(found+1, found)` up (`SETSEL` :216) — the reversed anchor is the reference's rule for the up direction. Focus parity: `WM_INITDIALOG` returns TRUE (:55) → Windows focuses the first template control, so `showDialog` sets `makeFirstResponder:` to the Non-ASCII radio (AppKit's auto initial-responder otherwise lands on the Direction radio). `dirUp = true`/`dirDown = false` (`NppConstants.h:24-25`) → the dialog passes `directionDown = !dirUpChecked`.
- **Style All Occurrences** (`IDM_SEARCH_MARKALLEXT1-5`, `NppCommands.cpp:1726-1751`): the selection's word (word-expanded at the caret — `getSelectedTextToNSString:YES`, the `getSelectedTextToWChar(true)` twin; empty ⇒ nothing marked, :1745 guard), options from the new GUIConfig **MarkAll** chapter (`Parameters.cpp` load/write — `_markAllCaseSensitive` (default `no`) / `_markAllWordOnly` (default `yes`) — exactly what `FindReplaceDlg::markAll` reads at :3377-3388), whole-document scan through `nppProcessAll(..., ProcessMarkAllExt, ...)` — the engine branch is `FindReplaceDlg.cpp:3808-3818` (the EXT indicator, zero-length guarded like MarkAll) + the :3474-3479 scope override (the MarkAll family always scans the whole document, selection start forced to 0).
- **EXT-indicator arithmetic fix (pre-existing Phase-22 bug, caught by this phase's suite):** `SCE_UNIVERSAL_FOUND_STYLE_EXT1..5` **descend** (25,24,23,22,21 — SciLexer.h:2385-2389) and the `IDM_SEARCH_MARKALLEXTn`/`UNMARKALLEXTn` ids **step by 2** (menuCmdID.h:221-231 — the MarkAll/UnmarkAll families alternate), but the port computed `EXT1 + (cmdID - first)` at six sites (Mark All, Mark One, Clear, Jump Next/Prev, Copy Styled to Clipboard) — items 2-5 mapped to wrong/invalid indicators; the reference spells the mapping out per id. Now `EXT1 - ((cmdID - first) / 2)` (step-2 families) / `EXT1 - (cmdID - first)` (contiguous families) with comments citing both headers; the p22 suite verified only EXT1, which is why it hid.
- **Binary clipboard trio** (`NppCommands.cpp:555-705`): `IDM_EDIT_COPY_BINARY`/`CUT_BINARY` put the selection's RAW bytes (`SCI_GETSELTEXT`'s return — the vendored core reports the exact byte count without the NUL, Editor.cxx:6446) as `@"public.data"` (== `CF_TEXT` — bytes, no encoding assumed) + the `unsigned long` length in the custom pasteboard type `NppBinaryLengthPasteboardType = @"Notepad++ Binary Length"` (`clipboardFormats.h:23` `CF_NPPTEXTLEN` verbatim name); CUT → `SCI_REPLACESEL ""` (:632). `IDM_EDIT_PASTE_BINARY` (:665-705): with the stored length the paste is byte-exact (`REPLACESEL ""` + `addBytes:` at `safeLen = min(stored, actual)`); without it (foreign source) the whole string is `REPLACESEL`'d (:697). `NppEditorView` grew `selectedBytes`/`documentBytes`/`addBytes:length:`.
- **Find in search results** (`NppFindInFinderDialog.h/.mm` — the `FindInFinderDlg` port, `FindReplaceDlg.cpp:1097-1240`): the rc at DLU coordinates (Find what combo, "Search only in found lines" + Match whole word + Match case, Search Mode radios + dot-matches-newline, Find All/Close); ctor defaults (:265-268 — match-case/whole-word **off**, overriding the `FindOption` struct defaults, line filter **on**, options persist across opens); IDOK = `writeOptions` → close → `WM_FINDALL_INCURRENTFINDER` (→ `performFindAll` — the seam hands `(sourcePanel, options)` to the dispatcher).
- **Volatile Finder panels** (`NppSearchResultWindow` + `NppFindDialog` + AppDelegate): `canBeVolatiled` panels (the reference's `_can_be_volatiled`) — the context menu grows **"Find in these search results..."** (→ `findInFinderFromPanel:`, `NppBigSwitch.cpp:510-518`) + **"Close these search results"** (`removeFinderPanel:` — DMMHIDE + `setClosed(true)` :6409-6416 → `removeDockablePanel:` removes the tab; the object lives on in `AppDelegate.volatileFinders`, the `_findersOfFinder` twin), Clear All/Purge disabled on volatile panels (:6513/:6537 guards); `createVolatileFinder` runs through the `volatileFinderCreator` seam and ends with the reference's `pFinder->display()` + `grabFocus()` (:4159-4160) — the new tab shows the moment it is created; volatile panels never persist wrap/purge (:6409-6412 rule).
- **Line-filter gate** (`NppFinderGate` in `NppCore/include/NppFinder.h` — the `Finder::canFind(fileName, lineNumber, indexToStartFrom)` hop, FindReplaceDlg.cpp:787/3707-3759): plain C++ so `NppCore` stays AppKit-free; the source panel answers `canFindPath:lineNumber:indexToStartFrom:` from its result lines; `nppProcessAll`/`nppProcessRange` gained trailing `int colourStyleID = -1, const NppFinderGate * pSourceGate = nullptr` — `ProcessFindInFinder` consults the gate per hit (the `indexBuffer` cursor kept) and skips unfiltered lines; `finishFilesSearch` appends the **" – Line Filter Mode: only display the filtered results"** suffix (:6035) when the filter ran. Dispatcher `findInFinderFilesFrom:options:` (`Notepad_plus.cpp:2183-2266` verbatim): the source's result files → scratch view → gated scan → the new volatile panel (so the summary reads "of M searched" with M = files that had hits, not the original walk count).
- **QA-surfaced fixes (real bugs, fixed here):** ① the EXT-indicator arithmetic above (suite-caught); ② the `createVolatileFinder` display/focus tail (the reference shows the new Finder from `createFinder`; the port registered it but left it hidden — caught while staging the `volatile` QA shot); ③ Find-in-Projects tooltip/comments re-annotated to Phase 48 (see corrections below).

**Three lessons this phase:**
1. **Never do arithmetic on enum constants that aren't documented as ordered.** `SCE_UNIVERSAL_FOUND_STYLE_EXTn` descends while `IDM_*` ids ascend (and step by 2 between alternating families) — `EXT1 + (id - first)` looks right, passes for item 1 and silently misroutes items 2-5. The reference's explicit per-id mapping is not boilerplate, it *is* the logic. (The p29 suite now asserts all five indicator ids.)
2. **A gate is a seam, not a query.** The reference's `ProcessFindInFinder` calls back into the *source Finder* per hit; the port's `NppFinderGate` keeps that callback shape (engine asks, panel answers) instead of precomputing a line-set in the dispatcher — the per-hit cursor semantics survive and `NppCore` stays UI-free.
3. **Volatile ≠ one flag.** The reference's `_can_be_volatiled` changes persistence (wrap/purge), the context menu, Clear-all eligibility and the creation-time focus. The port carries the same flag on the panel and gates each behavior where the reference gates it.

**Phase-28 doc corrections (applied here):** the p28 notes deferred `FindInFinderDlg` + the Find-in-Projects tab "as a unit" to Phase 29 — FindInFinderDlg indeed landed in 29, but the FiP tab gates on the Project Panel: it moves to **Phase 48** (segment-row/p28 section/`PORTING_MAP` rows + the tab tooltip and code comments corrected).

**Verification:**
- Build: **zero warnings** (port targets).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView 827 ✅` (69 new Phase-29 checks: byte scan ×10 (down/up/wrap/custom/no-match/startPos edges); dialog defaults + the Custom enable matrix + the `(f,f+1)`/`(f+1,f)` selections + wrap; MARKALLEXT1-5 — all five indicator ids, whole-word default, case-insensitive default, the `_markAllCaseSensitive`/`_markAllWordOnly` overrides, whole-doc scope from a trailing selection, the empty-word guard; the MarkAll chapter config round trip; binary Copy/Cut/Paste on `"aébc"` (5-byte doc — byte-exact `[1,5)` copy → `[3,5)` cut → replace-on-paste + the foreign-text fallback); `NppFinderGate` + `ProcessFindInFinder` (2-of-4 hits kept, filter-off writes all 4, the filtered panel carries only the source lines); the FindInFinder dialog (ctor defaults, options persistence, IDOK hand-over + close); the dispatcher flow — real source panel (3 hits/2 files) → volatile destination through the captured creator, ctx-menu items present, Clear/Purge disabled on volatile, the wrap-persistence rule, `removeFinderPanel:` tab removal). Baseline 758→827.
- Live QA (6 shots `qa/phase29-findchars-range/`, `NPP_QA_PHASE29=<charinrange|custom|found|marks|finder|volatile>` hook on a temp config tree + "needle" corpus, Aqua-pinned, instances SIGKILLed): ① `charinrange` — the dialog with the reference defaults (Non-ASCII + Down checked, edits disabled 0–255) over a non-ASCII document; ② `custom` — Custom radio + enabled 65–90 edits; ③ `found` — the `0xC3` of "Café" selected after Find (status bar `Sel: 0 | 1` — the char count snapped outside the char is identical on Windows: same vendored `CountCharacters`); ④ `marks` — five EXT styles over five tokens (all ten hits round-boxed; indicator *colors* are the documented Phase-36 `setSpecialIndicator` item); ⑤ `finder` — the Find in search results dialog over the live source panel (`4 hits in 2 files of 3 searched`); ⑥ `volatile` — after IDOK the dialog closes and the volatile panel shows `of 2 searched` + the Line Filter Mode suffix, its dock tab active (unselected tabs carry the icon only — the reference's owner-draw rule, Docking.cpp:1036-1050).
- Housekeeping: host repo `git status --porcelain` clean; the user's CrossOver reference untouched throughout; no port instance left running.

**Decisions locked:** the binary pasteboard pair is `public.data` + `NppBinaryLengthPasteboardType` (no `NSPasteboardType` constant exists for raw bytes — the literal UTI string is the type; the length payload keeps the Windows `unsigned long` layout); volatile panels are app-owned (`AppDelegate.volatileFinders` — closing hides + detabs but keeps the object for the session, like `_findersOfFinder`); the Find-in-Projects tab + the `projectPanels` FiF checkboxes move to **Phase 48**; Paste HTML/RTF (`IDM_EDIT_PASTE_AS_HTML`/`_RTF`) stays a stub — re-annotated to Phase 31 (the stale "Phase 23" note predates the phase split); the up-direction selection `(found+1, found)` is kept reversed (the reference's anchor rule, not a bug).

**Known gaps (by design):** the five EXT indicator *colors* (the `setSpecialIndicator` defaults of `defineDocType` :1762+ — Phase 36; marks currently render in the default indicator color) + the `ColourPicker`-based mark-color editing — Phase 34; the Find-in-Projects tab + `projectPanels` — Phase 48; Paste HTML/RTF — Phase 31; `NppDarkMode` styling of the two new dialogs — Phase 55 (the QA corpus pins Aqua); the dialog captions localize with the localization phase.

## Phase 30 — EOL/case/blank operations, tab↔space, Column mode + Column Editor ✅ (2026-11-24)

**Goal:** the Edit-menu whitespace family — the trim operations (`doTrim`), EOL→space (`eol2ws`), remove-empty-lines (`removeEmptyLine`), TAB↔Space (`wsTabConvert`) — plus the full column-mode engine (`getColumnModeSelectInfo`/`columnReplace`/`setMultiSelections` + the number-format helpers) and the **Column / Multi-Selection Editor** dialog (`ColumnEditorDlg`) with its `ColumnEditorParam` persistence — 1:1 with `Notepad_plus.cpp:1428-1560/1713-1830` + `NppCommands.cpp:2162-2287/1939-1946` + `ScintillaEditView.cpp:331/3627/3916-4070` + `ScintillaComponent/columnEditor.cpp` (full file) + `Parameters.cpp:3855-3920/5556-5646`.

**Already real when the phase started:** the EOL conversion trio (Windows/Mac/Unix), the case conversions (UPPER/LOWER/INVERT), the blank-line inserts and `IDM_EDIT_COLUMNMODETIP` were ported in Phase 12 (the Edit-menu batch); `IDM_EDIT_EOL2WS` dispatched a placeholder — rewired to the real `eol2ws`. The stubs replaced here: `doTrim` (4 commands), `removeEmptyLine` (2), `wsTabConvert` (3), the Column Editor dialog and the `ColumnEditorParam` chapter.

**Delivered:**
- **Trim family** (`doTrim:` — `Notepad_plus.cpp:1713` verbatim, driving `IDM_EDIT_TRIMTRAILING/TRIMLINEHEAD/TRIM_BOTH` + `TRIMALL` via `NppCommands.cpp:2226-2267`): the `^[\t ]+` / `[\t ]]+$` / alternation regexes through `FindOption` + `nppProcessAll(ProcessReplaceAll)` (the Phase-28 seam); the block-selection bail (`SC_SEL_RECTANGLE`/`THIN` :1737-1740); the partial-selection auto-expand to whole lines (:1743-1758, `_isInSelection` scope); the `firstVisibleLine` save/restore (:1764 — replacing in a selection scrolls to it); the no-op selection restore when the length is unchanged (:1766-1770). The read-only guard + **"Replace All: Cannot replace text. The current document is read only."** status message (`FindReplaceDlg.cpp:3401-3407`) lives on the dispatcher side (the port's `nppProcessAll` returns 0 silently — the `NppFindDialog` precedent), and the reference's tail still runs after the bail. `TRIMALL` = `doTrim(lineBoth)` + `eol2ws` (:2262-2267).
- **`eol2ws`** (`:1771` verbatim, `IDM_EDIT_EOL2WS`): block bail, `TARGETWHOLEDOCUMENT`/`TARGETFROMSELECTION` by empty-caret, `SCI_LINESJOIN`.
- **Remove empty lines** (`removeEmptyLine:` — `:1783` verbatim, `IDM_EDIT_REMOVEEMPTYLINES`/`...WITHBLANK`): `^[\r\n]+` / `^(?>[\t ]*[\r\n]+)+` (the atomic-group blank variant) replace-all + the POSIX last-line pass (`[[:space:]]+$` search from the doc end — the empty-last-line removal); the same rect bail/auto-expand/restore tail.
- **TAB↔Space** (`wsTabConvert:` — `:1428` verbatim, `IDM_EDIT_TAB2SW`/`SW2TAB_LEADING`/`SW2TAB_ALL`): the `tabWidth`/`tabStop` scan (`tabStop = tabWidth - 1`, counting from zero :1452), the per-line rewrite with `newCurrentPos` caret tracking, the `nonSpaceFound` gate for the Leading variant, the rect bail + auto-expand, the no-op selection restore. Quirks kept verbatim: the inner branches compare `i <= currentPosInLine` while the loop tail runs `i <` (the caret-tracking asymmetry); the byte/character column mix on multi-byte lines rides on the same Scintilla column model as Windows.
- **Column-mode engine** (`NppEditorView.h/.mm`): `NppColumnModeInfo` (+ the `NppSortInSelectOrder`/`NppSortInPositionOrder` comparators) and `NppColumnModeInfos` (`ScintillaEditView.h` `ColumnModeInfos` — the L2R/R2L direction normalization + the virtual-space counts); `nppGetNbDigits` (`:331`); `nppVariedFormatNumber2String` template (`ScintillaEditView.h` — the digit loop + the leading-fill zone; **`noneLeading` pads the unused zone on the right** — `"5  "` — the reference's quirk, kept); `getColumnModeSelectInfo` (`:3916` — one block per column-mode line, the zero-width rect handled by the `SCI_SELECTIONISRECTANGLE` empty-position branch); `setMultiSelections` (`:3627` — restores anchor/caret + virtual spaces per selection); `columnReplace:text:` (`:3944` — the `totalDiff` walk) and `columnReplace:initial:incr:repeat:format:lead:` (`:3989` — the `numbers` vector, `kib = max(nbDigits(initial), nbDigits(last))`, the per-block format fill).
- **Column / Multi-Selection Editor** (`NppColumnEditorDialog.h/.mm` — the full `ColumnEditorDlg` port): the rc at DLU coordinates (220×214 — Text/Number radios + the text edit + the OK/Cancel pair + the Number group: Format Dec/Hex/Oct/Bin + the Hex-Case dropdown + Initial/Increase/Repeat edits + the Leading dropdown); `initDialogState` = `WM_INITDIALOG` (:61-113 — factory params, the `-1`-means-empty numeric fields via `setNumericFields`, the None/Zeros/Spaces combo mapping, the format radio + Hex-Case restore, `switchTo(_mainChoice)`, center); `doDialog` = `display(true)` (:48-55 — the `SetFocus(ID_GOLINE_EDIT)` line targets a control the template does not contain (a `columnEditor.cpp` copy-paste artifact — `GetDlgItem` → NULL, documented Tier-4 drop) so the field under the radio gets the focus); `switchTo:` (:589 — the full enable matrix); `mainRadioChanged:`/`formatRadioChanged:`/`hexCaseChanged:`/`leadingChanged:` (:290-317/:524-556 — the format change re-formats the fields, the Hex-Case combo enables only for Hex); `controlTextDidChange:` = `EN_CHANGE` (:452-531 — text: OK gated on non-empty; numeric: empty → param `-1`, valid → persist, invalid → `setNumericFields` revert + the validation error); `okClicked:` = IDOK (:199-417 — the three-field validation with `getNumericFieldValueFromText`, the `repeat == 0 → 1` coercion (:304), the rect/multi-selection branches (`getColumnModeSelectInfo` → position-sorted `columnReplace` → select-order `setMultiSelections`) and the caret-column line loop (text: pad-to-column + insert; number: the `numbers`/`kib` series — the insert at the **byte-derived** offset into the wchar line (:407) kept verbatim); `cancelClicked:` = IDCANCEL (:185-197 — a visible balloon tip is hidden **first**, the dialog only on the next Cancel); `sendValidationErrorMessage` (:560-587 — the per-radix notes ("Hex numbers use 0-9, A-F!" etc.) + the 250 ms red flash + the 3500 ms balloon; `getNumericFieldValueFromText` (:740-760 — empty → 0 kept)).
- **Persistence** (`Parameters`): the `ColumnEditorParam` struct (`Parameters.h:1206-1219` verbatim — `activeNumeric` default, `-1` numeric fields, `noneLeading`) + `feedColumnEditorParameters` (`Parameters.cpp:3855`, the load hook after `feedFindHistoryParameters`) + `writeColumnEditorSettings` (`:5556`) — the `<ColumnEditor>` chapter (`choice="text|number"`, `text` node, `initial/increase/repeat/formatChoice/leadingChoice` attrs); the quit tail calls `writeColumnEditorSettings()` **before** the "cancelled by user" bail, matching `NppBigSwitch.cpp:2982`.
- **Tier-4 drops (documented):** the `command_mutex` (the reference guards the dialog against re-entrant command dispatch — the port dispatches commands on the single UI thread); the first-time `changeDlgLang("ColumnEditor")` localization hook (lands with the localization phase); `EM_SHOWBALLOONTIP` → a borderless `NSPanel` bubble (same 3500 ms lifetime, same timer ids in comments); `WM_CTLCOLOREDIT` red brush + `whichFlashRed` → the field's `textColor` swap for the 250 ms flash; `WM_CTLCOLORSTATIC` enable-tint → `textColor` (the reference disables the labels via color, not `EnableWindow` — kept).

**Three lessons this phase:**
1. **Rectangular selections in tests must be built the way Scintilla's mouse path builds them.** `SCI_SETSELECTIONMODE` after `SCI_SETSEL` only converts the *main* range — the per-line block ranges appear when the rectangular caret/anchor messages (`SCI_SETRECTANGULARSELECTIONCARET`/`ANCHOR`) drive `SetRectangularRange()`. Every column-mode test (and the QA `series` shot) now uses that pair; `SCI_CHANGESELECTIONMODE` is the keyboard-alt path but inherits the same main-range-only conversion for a fresh stream selection.
2. **The reference's dialog is stateful, and its `okClicked` never persists the numeric fields — only `EN_CHANGE` does.** The suite initially assumed OK writes the params; the real split (validation reads the *fields*, persistence rides the *notifications*) surfaced in the format-reformatting round-trip (`setNumericFields` after a radio change re-formats `-1` fields to empty). Asserting the two channels separately is what made the enable matrix, the revert-on-invalid and the `255 → ff → FF → 377 → 11111111 → 255` walk all fall out.
3. **Faithful quirks beat "fixed" behavior.** `noneLeading` right-pads (`"5  "`), `getNumericFieldValueFromText("")` returns 0, Cancel hides the balloon before the dialog, and the numeric insert uses the byte offset — each "bug" is a passing assertion now, and each is cited to its line. The QA shots even reproduce the reference's dialog-statefulness (the field values survive across opens).

**Verification:**
- Build: **zero warnings** (port targets).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView 886 ✅` (59 new Phase-30 checks: trim trailing/head/both whole-doc + the partial-selection auto-expand + the no-op restore + the rect bail + the read-only refusal; `eol2ws` + `TRIMALL`; remove-empty (incl. the empty-last-line tail) + the WITHBLANK atomic group + the `_isInSelection` path; TAB2SW expansion + caret tracking, SW2TAB ALL/Leading + the `nonSpaceFound` skip + the no-op restore + the rect bail; `nppGetNbDigits` (3/1/2) + `nppVariedFormatNumber2String` (zeros/spaces/none-right-pad/binary/upper-hex); the rect machinery — 3 blocks, `columnReplace(text)` `totalDiff` walk, `setMultiSelections` count; the dialog — open + factory Number mode, the caret-column numeric series, the rect numeric series + selection restore, the Text-mode enable matrix + OK gating + the caret-column text insert, the valid-EN_CHANGE persist + the hex revert + the OK-path refuse (ENDUNDO, dialog stays open) + the two-step Cancel, the Dec→Hex→(UC)→Oct→Bin→Dec reformat round trip (255/ff/FF/377/11111111/255) + the Leading persist + `getNumericFieldValueFromText` (5/−1/255/0); the `<ColumnEditor>` chapter round trip through a temp config tree). Baseline 827→886.
- Live QA (5 shots `qa/phase30-column-editor-and-blank-ops/`, `NPP_QA_PHASE30=<blank|trim|coledit|coleditnum|series>` on a temp config tree, Aqua-pinned, instances SIGKILLed): ① `blank` — the whitespace-laden document with `VIEWWS` (tab arrows + trailing dot runs, length 51); ② `trim` — after Trim Trailing + TAB→Space (trailing runs gone, tabs → space runs, length 50 — tab width 4 pinned in the shot, the reference factory GUI default); ③ `coledit` — the dialog in Text mode (`*` typed, OK enabled, the Number section disabled); ④ `coleditnum` — Number mode (Dec, 8/1/1, Leading Zeros, the Text section disabled); ⑤ `series` — after OK on the zero-width column selection: `08apple  1.20 / 09banana 2.40 / 10cherry 3.60` with the three caret blocks still selected (`Sel: 3x0 = 0`).
- Housekeeping: host repo `git status --porcelain` clean; the user's CrossOver reference untouched throughout; no port instance left running.

**Decisions locked:** the trim/remove read-only guard + status message live on the dispatcher side (the `nppProcessAll` seam stays silent — the `NppFindDialog` precedent); `NppParameters::getColumnEditParam()` exposes the private `_columnEditParam` (the port's accessor idiom vs the reference's public member); the balloon tip is a borderless `NSPanel` with the reference's 3500 ms lifetime and the red flash is a `textColor` swap (no `WM_CTLCOLOR` machinery); the Column Editor's `display()` focus quirk (`SetFocus(ID_GOLINE_EDIT)` on a control the template lacks) is a documented Tier-4 drop — the field under the active radio gets the focus; the new-document **tab width stays Scintilla's 8** until the Preferences phases (51-54) port `NppGUI::_tabSize` → `setLangStyle` (`ScintillaEditView.cpp:4444-4451`) — `wsTabConvert` reads `SCI_GETTABWIDTH` exactly like the reference (`Notepad_plus.cpp:1434`), so the behavior is width-faithful the moment the preference lands (the QA shot pins 4 to show the factory default).

**Known gaps (by design):** the preferences-driven document tab size — Phases 51-54 (see above); the `ColumnEditor` dialog strings + the `"ColumnEditor"` localization component — the localization phase; `NppDarkMode` styling of the dialog — Phase 55 (the QA corpus pins Aqua); the dark-mode balloon/flash colors ride the dynamic system colors until then.

## Phase 31 — Full `NppCommands` batch: shell actions, open-at-caret, locale sort, stream uncomment, redact, paste-as-HTML/RTF, internet search, change-history nav, read-only attribute, custom date/time, Windows document dialog, hash dialogs, info dialogs ✅ (2026-11-25)

**Goal:** the remaining orphaned `NppCommands.cpp` stubs — File shell actions (:228-323), open-selected-file/folder at the caret (:761-843 + `NppBigSwitch.cpp:1150-1220` `GETFILENAMEATCURSOR`), locale sort (:1069-1082 + `SortLocale.cpp`), stream uncomment (:2222 + `Notepad_plus.cpp:9014-9223`), Paste as HTML/RTF (:895-923), Redact Selection (:711-759), Search on Internet (:845-886), change-history navigation (:1986-1993 + `Notepad_plus.cpp:9355-9460`), toggle system read-only (:2306-2331 + `Common.cpp:1710`) and custom Insert Date/Time (:205-220 + `Common.cpp:1574-1675` `escapeTimeFormat`/`getDateTimeStrFrom`) — plus the three dialog families that complete the menus: the **Windows document dialog** (full `WinControls/WindowsDlg`), the **MD5/SHA digest dialogs** (full `MISC/md5/md5Dlgs.cpp` — the eight Tools-menu items) and the **Debug Info + Command Line Arguments** dialogs (`AboutDlg.cpp:655-773`). (The duplicate-line/remove-duplicate family from the original Phase-31 plan label was already real since the Phase-12 Edit batch.)

**Delivered:**
- **Shell actions** (`NppCommandDispatcher (ShellActions)` category — `NppCommands.cpp:228-323` verbatim): `IDM_FILE_OPEN_FOLDER` (⌘-Explorer → `NSWorkspace openURL:` on the document dir), `IDM_FILE_OPEN_CMD` (cmd here → Terminal.app opened at the document dir — Tier-3 console-host mapping), `IDM_FILE_OPEN_POWERSHELL` (ps here → the same Terminal.app path through a one-shot `.command` script that execs `pwsh` — `NppFindPwsh` probes `/usr/local/bin`, `/opt/homebrew/bin` and `$PATH` with the `@""` miss sentinel, a silent no-op when pwsh is absent exactly like the reference's empty `psPath`; `NppPwshLaunchScriptContent` mirrors the `ps -noexit -command "cd '…'"` spelling), `IDM_FILE_OPEN_DEFAULT_VIEWER` (`NSWorkspace openURL:` — the OS default app, Tier-2), `IDM_EDIT_EXPLORE_AND_OPEN_CONTAINING_FOLDER` (`openInExplorerAndSelect` `Common.cpp:2525` → `activateFileViewerSelectingURLs:`); `IDM_FILE_CONTAININGFOLDERASWORKSPACE` stays the FaW stub. `ExpandEnvironmentStringsW(%VAR%)` → a `~`/`$VAR`/`${VAR}` expander (Tier-3); the `ERROR_FILE_NOT_FOUND` probe + timeout-threaded `doesPathExist` → `nppDoesPathExist` (thread Tier-4-dropped).
- **Open-at-caret** (`IDM_EDIT_OPENSELECTEDFILETOEDIT`/`IDM_EDIT_OPENSELECTEDFILEFOLDERINEXPLORER` + `filenameAtCursor` — `NppBigSwitch.cpp:1150-1220` + `Notepad_plus.cpp` `getCurrentFileName` verbatim): the reference's asymmetric delimiter sets (start `" \t[(\"<>"`, end `" \t:()[]<>\"\r\n"`), the backward loop testing `strLine[start]` before stepping, the `expandWordSelection` caret landing — a caret whose expanded word ends on a delimiter scans to an **empty** token (quirk kept; `c:\dir\f.txt` walking past `:`/`\` to the spaces proves the sets); the file opens in this instance through `doOpen` + `switchToFile:` (the `fileOpen` tail `NppIO.cpp:2410-2413` — single-instance by design, the reference's second-instance `ShellExecute` is Tier-4), folders get the Finder reveal.
- **Locale sort** (`IDM_EDIT_SORTLINES_LOCALE_ASCENDING/DESCENDING` — `:1069-1082` + `SortLocale.cpp`): `SortLinesLocale` — per-line `CFStringCompareWithOptionsAndLocale` (`kCFCompareLocalized|kCFCompareCaseInsensitive|kCFCompareNumeric`) precomputed into sort keys + the same `stable_sort` (Tier-3 for `LCMapStringEx(LCMAP_SORTKEY|LINGUISTIC_IGNORECASE|SORT_DIGITSASNUMBERS|NORM_LINGUISTIC_CASING)` — the same user-locale linguistic, numeric-aware, case-insensitive order); the `command_mutex` Tier-4-dropped (main-queue serialization — the Phase-22 decision).
- **Stream uncomment** (`IDM_EDIT_STREAM_UNCOMMENT` → `undoStreamComment:` — `Notepad_plus.cpp:9014-9223` verbatim): the language symbol triple through `getCurrentLang()`, the innermost-pair scan around the caret, the adjacent-whitespace peel, the nested do/while unwrap pair-by-pair, `_strnicmp` → `strncasecmp`; gated on the Phase-35 language table — `nppGetLangFromIndex`/`nppGetLangFromID` are nullptr stubs until it lands, so every `getComment*` is null and the reference's no-symbols no-op is what runs (pinned in the suite).
- **Redact Selection** (`IDM_EDIT_REDACT_SELECTION` — `:711-759` verbatim): the block/multi-selection guard, the per-line `#` fill loop, the selection/caret restore.
- **Paste as HTML/RTF** (`IDM_EDIT_PASTE_AS_HTML`/`_RTF` — `:895-923`): `public.html`/`public.rtf` pasteboard types (Tier-3 for `RegisterClipboardFormat("HTML Format"/"Rich Text Format")`), the raw payload `SCI_REPLACESEL`ed verbatim — the reference has no CF_HTML fragment extraction either.
- **Search on Internet** (`IDM_EDIT_SEARCHONINTERNET` + `searchEngineUrlForWord` — `:845-886`): the `searchEngine` GUIConfig chapter (`<GUIConfig name="searchEngine" id name url>` — feed + writer), the word substitution into the URL, the `se_bing` id → DuckDuckGo URL fallback kept verbatim (a reference default-table bug); `IDM_EDIT_CHANGESEARCHENGINE` (the picker dialog) stays a stub — Phase 51.
- **Change-history navigation** (`IDM_SEARCH_CHANGED_PREV`/`NEXT` + `IDM_SEARCH_CLEAR_CHANGE_HISTORY` — `changedHistoryGoTo`/`clearChangesHistory` `Notepad_plus.cpp:9355-9460` verbatim): the `SCI_GETCHANGEHISTORY` gate + the `SC_CHANGE_HISTORY_MARKERS` document option, the `SC_MARKNUM_HISTORY_ADDED/MODIFIED/DELETED` line scan (`SCI_MARKERGET`/`SCI_MARKERNEXT`), the wrap-around, the EMPTYUNDOBUFFER→DISABLED→flags clear dance (`CellBuffer::ChangeHistorySet` creates the history only while the undo buffer is empty — `CellBuffer.cxx:1345-1352`); the vendored Scintilla's `EditModel::GetMark` passes `includeChangeHistory` when the option has Markers (verified in `Document.cxx:429`).
- **System read-only toggle** (`IDM_EDIT_TOGGLESYSTEMREADONLY` — `:2306-2331` + `Common.cpp:1710` `toggleReadOnlyFlagFromFileAttributes`): the `stat`/`chmod` write-bit flip (Tier-2 for `GetFileAttributes`/`SetFileAttributes` `FILE_ATTRIBUTE_READONLY`), the failure path keeps the reference's non-admin advice box (the UAC elevated-retry `invokeNppUacOp` is Tier-4 — "administrator" reads as the super-user); the `docReadOnly` sync + status-bar refresh.
- **Custom Insert Date/Time** (`IDM_EDIT_INSERT_DATETIME_CUSTOMIZED` + `NppGetDateTimeStrFrom`/`nppEscapeTimeFormat`/`nppWindowsTimeFmtToIcu` — `NppCommands.cpp:205-220` + `Common.cpp:1574-1675`): the Windows token table (`yyyy/yy/yyyyy`, `MMMM/MMM/MM/M`, `dddd/ddddd/dddd/dd/d`, `EEEE/EEE/E`, `HH/hh/H/h`, `mm`, `ss`, `tt/t`, `ZZZ/ZZ/ZZZZ/Z`, `z`) mapped to ICU tokens, the `middayFormat` AM/PM dance, the `insertDateTime` GUIConfig chapter (`<GUIConfig name="insertDateTime" value>`); the `escapeTimeFormat` quirk kept — **every `t` is rewritten, quoted literals included** (`'at'` → "a" + the midday head character, `Common.cpp:1595-1604`).
- **Windows document dialog** (`NppWindowsDialog.h/.mm` — the full `WinControls/WindowsDlg` port, `IDM_WINDOW_WINDOWS`): the 450×300 DLU rc → `NSWindow` + `NSTableView` (Name/Path/Type/Size/Modified time, the "⇵ " header prefix, the ▽/△ sort glyphs with the `_lastSort` asc/desc alternation), `refreshMap`/`doColumnSort`/`numstrcmp` shared with the Phase-13 data half through `NppWindowsSorters.h`; the bottom row Activate/Save/Close/Sort tabs/OK (`activateCurrent` IDOK gated on exactly one selection, `doSave` WDT_SAVE, `doClose` WDT_CLOSE, `sortTabsClicked` WDT_SORT, `cancelClicked` IDCANCEL); `headerClicked:` = LVN_COLUMNCLICK (`:520`), `typeAheadCharacter:` = the WM_CHAR message-hook replacement (`:296-314/:577` — first match → next match → no-match restores the previous selection, `_muteSounds` → no beep); `selectAllRows`/`copySelectedPaths` = LVN_KEYDOWN (`:553-572` — `putItemsToClipboard:` `:1304` + `buf2Clipboard` `Common.cpp:1063` verbatim: untitled rows join with their default name, trailing CRLF kept); `doSortToTabs` (`:1270`) — tabs reordered to the list order, the current index kept, the WDT_SORT stale-map quirk kept (never sets `processed` — the trailing `doColumnSort` self-corrects the map to identity); the title "Windows - Total documents:  N" (the reference's double space), the static `_lastKnownLocation` position memory across instances (`:275/:815` — process memory, not config, like the reference).
- **Hash dialogs** (`NppHashDialogs.h/.mm` — the full `MISC/md5/md5Dlgs.cpp` port): `NppHashHex` (CommonCrypto `CC_MD5`/`CC_SHA1`/`CC_SHA256`/`CC_SHA512`, `%02x` per byte `:188-189/409-410`); `NppHashFromTextDialog` (the four "Generate … digest" Tools items — one member dialog per type, the title set once at create, live rehash on every keystroke, the "Treat each line as a separate string" per-line mode (`getline` rows, `\r\n` joins), Copy to Clipboard); `NppHashFromFilesDialog` (the four "…from files" items — `hashFiles:`: the MD5 variant enumerates the chosen directory's files and **skips** unreadable ones (`digestFile` NULL), the SHA variants **abort** the round on an unreadable file, the "digest  name" result rows + the path rows, "Choose files to generate …" → `NSOpenPanel` (Tier-3 for the Win32 browser), the SHA-512-from-files title bug kept verbatim).
- **Info dialogs** (`NppAboutInfoDialogs.h/.mm` — `AboutDlg.cpp:655-773`): `NppDebugInfoDialog` (the build dump built once on first open + the live command-line refresh on every open `:689-703` — version, build time, compiler, Scintilla/Lexilla/Boost/pugixml versions, path, Admin/Local Conf/Cloud Config lines; the documented Tier-4 lines: plugins → Phase 47, no updater, macOS always UTF-8) + `NppCmdLineArgsDialog` (the `COMMAND_ARG_HELP` text verbatim); the copy-to-clipboard buttons on both.
- **Config:** the `searchEngine` + `insertDateTime` GUIConfig chapters (`writeSearchEngineConfig`/`writeInsertDateTimeConfig` mirroring the `writeFinderConfig` slice of `writeGUIParams`, `Parameters.cpp:6966-6975/7022-7031` read sides) + the writes in the quit tail.
- **Tier-4 drops (documented):** the second-instance `ShellExecute` (single-instance design), the UAC elevated-retry `invokeNppUacOp`, the `CMD`/`powershell` console hosts themselves (Terminal.app counterparts), the locale-sort `command_mutex`, the `doesPathExist` timeout thread, the `changeDlgLang` localization hooks ("Window" + the digest-dialog captions).

**Three lessons this phase:**
1. **The vendored Scintilla attaches the change history only to documents with an empty undo buffer.** `CellBuffer::ChangeHistorySet` creates the `ChangeHistory` only when `!uh->CanUndo()` (`CellBuffer.cxx:1345-1352`) — enabling markers on a document with undo traffic silently does nothing, and `EditModel::GetMark` never sees `includeChangeHistory`. The reference hides this because `clearChangesHistory` always runs `SCI_EMPTYUNDOBUFFER` first (`Notepad_plus.cpp:6075-6077`); the suite now replays that exact dance and both history-marker checks pass.
2. **The reference's delimiter/escape quirks are load-bearing behavior.** `filenameAtCursor`'s backward loop tests `strLine[start]` (not `start-1`), so a caret whose expanded word ends on a delimiter scans to an empty token; `escapeTimeFormat` rewrites every `t`, including inside `'...'` quoted literals, so `'at'` emits "a" + the AM/PM head character. Pinning both as assertions (not "fixing" them) is what keeps caret-word open and custom date formats byte-identical to Windows.
3. **A one-shot crypto call must hash the content, not an intermediate digest.** The MD5-from-files path hashed the raw digest bytes again (`NppHashHex(MD5, digest)` — double-hashing); an independent `md5 -q` vector caught it, and the reference's `digestFile` streams the file bytes through the same implementation the text path hashes. The suite's own vectors need independent verification too — the shipped "def" MD5 assertion carried a wrong digest and `md5 -q` proved the port right.

**Verification:**
- Build: **zero warnings** (port targets).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView 979 ✅` (93 new Phase-31 checks in 16 sections: `NppHashHex` known-answer vectors (MD5/SHA-1/SHA-256/SHA-512 — "", "abc", "def"; NIST + `md5 -q`/`shasum` cross-checked); HashFromText dispatch + live rehash + per-line mode (empty row → empty line); HashFromFiles (MD5 skips unreadable, SHA aborts, the SHA-512 title bug); `filenameAtCursor` (the `c:\dir\f.txt` delimiter walk, the `:`-ended token, the empty-caret-expanded quirk); `searchEngineUrlForWord` (the `se_bing` fallback + substitution); the `searchEngine`+`insertDateTime` chapter round trip; `NppGetDateTimeStrFrom` (yyyy/MMMM/DD/HH/mm/ss/tt tokens, the `'Day' DD 'of' HH` literals, the `'at'` quirk pin); locale sort (case-insensitive + numeric-aware + stable order); `undoStreamComment` (the Phase-35 table gate — the no-symbols no-op pinned); Redact (the per-line `#` fill + caret restore); Paste as HTML/RTF (`public.html`/`public.rtf` round trip); `changedHistoryGoTo`/`clearChangesHistory` (the added+modified markers, prev/next wrap, clear); the read-only attribute toggle (the `chmod` round trip + `docReadOnly` sync); the pwsh launch-script content + the `NppFindPwsh` probe sentinel; WindowsDlg — rows/title count, the header asc/desc flip + glyphs, Path/Type/Size cells (the Type cell empty until Phase 35), type-ahead first→next→restore, Ctrl+A/Ctrl+C clipboard (`new 1\r\n…` — the `buf2Clipboard` shape), Sort tabs reorder + the identity resort + the current row kept, Activate, position memory; the Debug Info + CmdLine Args dialogs (visible, the Tier-4 documented lines, the copy buttons)). Baseline 886→979.
- Live QA (6 shots `qa/phase31-dialogs/`, `NPP_QA_PHASE31=<windowsdlg|sorted|sorttabs|hash|hashfiles|debuginfo>` on a temp config tree, Aqua-pinned, instances SIGKILLed): ① `windowsdlg` — the 3-row list with the dirty `new 1*` (the demo is dirtied first so the first `doOpen` does not replace the untitled tab) + the five column buttons; ② `sorted` — ascending Name sort (`alpha.txt`/`bravo.txt`/`new 1*`, the ▽ glyph, Size 6/44/18); ③ `sorttabs` — the main window after Sort tabs: the tab strip reordered to `alpha.txt, bravo.txt, new 1`; ④ `hash` — MD5 from text: live digest `45749c381d3da8a7f5210474b60516b0` = `md5 -q` of "Notepad++ on macOS"; ⑤ `hashfiles` — SHA-256 from files: `b6a98d9c…` = `shasum -a 256` of alpha.txt, the "digest  name" + path rows, the "Choose files…" button; ⑥ `debuginfo` — the full build dump (Clang 21, Scintilla 5.6.9/Lexilla 5.5.5, Boost 1_92, pugixml 1.16, Admin/Local Conf/Cloud OFF).
- Housekeeping: host repo `git status --porcelain` clean; the user's CrossOver reference untouched throughout; no port instance left running.

**Decisions locked:** `IDM_EDIT_OPENSELECTEDFILETOEDIT` opens in this instance through `doOpen` + `switchToFile:` (single-instance by design — Tier-3); `NppFindPwsh`'s miss sentinel is `@""` and a pwsh-missing launch is a silent no-op (the reference's empty `psPath`); the `undoStreamComment` algorithm checks are gated on `nppGetLangFromIndex(0)` — the language table is the Phase-35 deliverable, the no-op is pinned meanwhile; the WindowsDlg `WDT_SORT` stale-map quirk kept (the trailing `doColumnSort` restores the identity); the Type column + the stream-comment path stay empty until `nppGetLangFromID` (Phase 35); `IDM_EDIT_CHANGESEARCHENGINE` (the picker dialog) → Phase 51, the `se_bing`→DuckDuckGo fallback rules meanwhile; the SHA-512-from-files title bug + the quoted-`'at'` t-escape kept verbatim; the untitled buffer joins `buf2Clipboard` with its default name (the reference's `Buffer::setFileName` seeds `_fullPathName` in the ctor); `Buffer::getCurrentLang` nullptr (the Phase-35 stub) is the single root of the Type-column and stream-comment gaps.

**Known gaps (by design):** the `IDM_EDIT_CHANGESEARCHENGINE` dialog — Phase 51; the WindowsDlg Type column + the `undoStreamComment` algorithm path — Phase 35 (`langs.model.xml` table); `IDM_FILE_CONTAININGFOLDERASWORKSPACE`'s workspace switch — Phase 47 (FaW); the `NppDebugInfoDialog` plugin-list line — Phase 47; `NppDarkMode` styling of the three dialog families — Phase 55 (the QA corpus pins Aqua); the dialog strings + the "Window"/digest localization components — the localization phase.

## Phase 32 — Go-to-line: the "Go To..." dialog ✅ (2026-11-25)

**Goal:** the last orphaned dialog of the Search menu — the port of **`GoToLineDlg`** (full `ScintillaComponent/GoToLineDlg.{h,cpp}` + `IDD_GOLINE` 258×75 rc template, `NppCommands.cpp:1904-1910`): Search > Go To (⌘G) and the status-bar Ln/Col double-click (`NppNotification.cpp:993-1001`) open the modeless "Go To..." dialog; the caret jumps to a 1-based line or a byte offset through the Line/Offset radios. (The rest of the Phase-32 plan label — whole-line copy/cut without selection (`SCI_COPYALLOWLINE`, `svp._lineCopyCutWithoutSelection`) and Go to Matching Brace/Select Matching Brace — had been real since the Phase-12/13 command batches; verified, not re-ported.)

**Delivered:**
- **`NppGoToLineDialog`** (`Sources/App/NppGoToLineDialog.{h,mm}`): the rc at DLU×1.5 (Line/Offset radios 8/98,5, "You are here:" + the ES_NUMBER|ES_READONLY field, "You want to go to:" + the ES_NUMBER field, "You can't go further than:" + `ID_LASTLINE`, "Go" default + "I'm going nowhere"); `WM_INITDIALOG` = Line checked + centered; `doDialog` = `display(true)` — `updateLinesNumbers` + `SetFocus(ID_GOLINE_EDIT)` + `DM_REPOSITION` (re-center on every show); `display(false)` hides **and** clears the go field (the reference's "clean Line Edit" tail — on Go and Cancel alike); `windowShouldClose` = the same (StaticDialog close box).
- **IDOK** (`GoToLineDlg.cpp:89-127` verbatim): `SCI_SETMODEVENTMASK(OFF)` → `getLine()` (`std::wcstoll` base 10, empty → −1) → hide-then-jump — line mode `ENSUREVISIBLE(line-1)` + `GOTOLINE(line-1)` (over-long numbers clamp via Scintilla, no dialog-side clamp; `line 0` → `GOTOLINE(-1)` → first line, both quirks kept); offset mode runs the reference's multibyte/CR-LF guard — `POSITIONBEFORE(line)` + `POSITIONAFTER(…)` (both `MovePositionOutsideChar(…, true)`) — so an offset inside `é` lands after it and one inside `\r\n` lands past the pair; the mask is restored from `nppScintillaModEventMask()` **even for the −1 no-op** (empty field → dialog stays open, caret unmoved, focus still grabbed — the `:96` `display(false)` sits inside the `line != -1` branch); `grabFocus` tail.
- **IDCANCEL**: hide (+ clear). **Radio switch**: `_mode` + `updateLinesNumbers` (`:131-145`) — NSButton radio-group exclusivity mirrors the Win32 pair.
- **`updateLinesNumbers`** (`:163-183`): line mode `getCurrentLineNumber()+1` / `SCI_GETLINECOUNT`; offset mode `SCI_GETCURRENTPOS` / `docLen > 0 ? docLen-1 : 0` — and the **live seam**: `AppDelegate updateStatusBar` (the port's `updateStatusBars`) calls it while the dialog is visible (`Notepad_plus.cpp:4698-4701`), so "You are here" tracks every caret move.
- **Wiring**: the `IDM_SEARCH_GOTOLINE` case creates the member on first use (the reference's `_goToLineDlg`, `Notepad_plus.cpp:808` init) + `goToLineDialog` accessor; the status-bar Ln/Col double-click (wired inert since Phase 16) now opens it; ES_NUMBER → the `NppFindCharsInRangeDialog` digit-`NSFormatter` precedent (no length cap — the rc has no `EM_LIMITTEXT`).
- **Tier-4 drops (documented):** the IDOK-tail `SCN_PAINTED`/`LINKTRIGGERED` parent `SendMessage` (the plugin repaint hook — Phase 59+, no consumer yet), the isFirstTime `changeDlgLang("GoToLine")` + `isRTL` create flags (localization), `NppDarkMode` (system appearance); the rc FONT 8 maps to 11pt labels/buttons (`NppFindDialog` convention) — two captions (the long static + "I'm going nowhere") widen a few DLU to stay readable, right edges and margins kept.

**Three lessons this phase:**
1. **The reference's guards live in Scintilla, not the dialog.** `SCI_POSITIONBEFORE/AFTER` are `MovePositionOutsideChar(pos±1, ±1, true)` — the UTF-8 trail-byte walk and the `IsCrLf` pair check happen inside the document (`Document.cxx:833-861`), so the port gets the multibyte/CR-LF protection for free *only because the document code page is always `SC_CP_UTF8`*; a port that skipped the always-UTF-8 rule would silently land mid-character. The suite pins both guards (`é` offset 1 → 2, `\r\n` offset 2 → 3).
2. **`display(false)` inside the success branch is observable.** Go with an empty field does *not* hide the dialog (the mask still toggles and focus still moves to the editor) — a Win32 user-visible quirk that falls straight out of the `if (line != -1)` shape; pinning it as an assertion keeps the port honest about *when* the window closes.
3. **Programmatic action calls are not clicks.** `performClick:` (not calling the target method) is what flips an `NSButton` radio's state + exclusivity like a real WM_COMMAND arrival — the QA `offset` shot initially showed offset *numbers* under an unselected Offset radio, which the suite's `isOffsetMode`-only assertion could not see; the screenshot caught it, and the suite now asserts the button states too.

**Verification:**
- Build: **zero warnings** (port targets).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView 1007 ✅` (28 new Phase-32 checks: lazy member + dispatch + visible + title/captions; initial Line mode + empty field; the live `updateStatusBar` seam (line + offset numbers); `3` → `GOTOLINE(2)` at column 0 + hide + field cleared; `999` → last-line clamp; `0` → `GOTOLINE(-1)` first line; the empty-field open-dialog/no-jump quirk + Cancel; Offset mode via `performClick:` (exclusivity states + current/limit); plain offset as-is; the `é` and `\r\n` guards; offset 0; mod-event-mask restored after every Go; `getLine` wcstoll (`42abc` → 42, empty → −1); the ES_NUMBER filter (digits pass, letters refused, no cap); the status-bar Ln/Col double-click seam). Baseline 979→1007.
- Live QA (3 shots `qa/phase32-gotoline/`, `NPP_QA_PHASE32=<gotoline|offset|jumped>` on a temp config tree, Aqua-pinned, instances SIGKILLed): ① `gotoline` — Line mode, "You are here: 1", "You want to go to: 4" (focused, per the reference's `SetFocus`), limit 8, Go default-blue; ② `offset` — Offset selected (via `performClick:`), here = caret pos 0, limit 117 = docLen−1, the full "I'm going nowhere" caption; ③ `jumped` — after Go: line-4 highlight band + status bar `Ln: 4  Col: 1  Pos: 66`, dialog closed.
- Housekeeping: host repo `git status --porcelain` clean; the user's CrossOver reference untouched throughout; no port instance left running.

**Decisions locked:** the dialog member is lazy (the reference's member exists from startup but its window only on first `doDialog` — same observable lifetime, the Phase-31 digest-dialog precedent); the "You are here" refresh rides the `updateStatusBar` tail (same call site as the reference's `updateStatusBars`); the empty-field-keeps-dialog-open, `GOTOLINE(-1)`-clamps and no-dialog-side-limit quirks kept verbatim; `getLine` stays `std::wcstoll` base 10 (digits-only behind the filter anyway); the offset-mode guard is left to Scintilla (`POSITIONBEFORE`/`AFTER`) rather than re-implemented; the two button widths + label width widen a few DLU for the 11pt SF mapping (documented, right edges/margins kept).

**Known gaps (by design):** the `SCN_PAINTED`/`LINKTRIGGERED` plugin notification — Phase 59+; the "GoToLine" localization component — the localization phase; `NppDarkMode` styling of the dialog — Phase 55 (the QA corpus pins Aqua); the dialog's RTL layout flag — the localization phase.

## Phase 33 — Bookmark interactions: margin clicks + the Bookmark popup ✅ (2026-11-25)

**Goal:** the interactive half of bookmarks — the **`SCN_MARGINCLICK`/`SCN_MARGINRIGHTCLICK` dispatch** (`NppNotification.cpp:150-203`): a symbol-margin click toggles the line's bookmark (unless it lands on a hide-lines marker), a folder-margin click runs Notepad++'s own fold handler (`marginClick`/`expand`, `ScintillaEditView.cpp:3086/3125` — the fold-click seam deferred from Phase 7), and a symbol-margin right-click tracks the Bookmark popup (`rc:731-740`) at the pointer. (The plan label's "bookmark panel" does not exist in the reference — there is no bookmark window anywhere in `PowerEditor/src`; the bookmark *commands* — toggle/next/prev/clear/bookmarked-line ops — and the Mark-tab "Bookmark line" flow have been real since the Phase-13/27 batches, and the symbol margin itself since Phase 7. Verified by audit, plan line corrected above.)

**Delivered:**
- **`marginClick:modifiers:`** (`ScintillaEditView.cpp:3086-3124` verbatim): gated on the clicked line's `SC_FOLDLEVELHEADERFLAG`; **Shift** → `SETFOLDEXPANDED 1` + `expand(line, true, force, 100, levelClick)` ("ensure all children visible" — every child header unfolds too); **Ctrl** → `isFolded` (the reference's inverted-name helper: returns `GETFOLDEXPANDED != 0`, kept verbatim) decides contract-all (`SETFOLDEXPANDED 0` + `expand(…, false, true, 0, …)`) vs expand-all; **plain** → `fold(line, !mode)` and on *expand* `hideMarkedLines(line, true)` (the `!mode == fold_expand` guard).
- **`expand:doExpand:force:visLevels:level:`** (:3125-3165 verbatim): `GETLASTCHILD(line, level & SC_FOLDLEVELNUMBERMASK)` walk, `SHOWLINES`/`HIDELINES` by `visLevels`, recursive header handling, the reference passing the *parent* level as `levelLine` so the recursion's `-1` default never re-reads — kept as-is.
- **`hidelineMarkerClicked:`** (:4221-4258): click on a hide-BEGIN/END marker toggles the section through the Phase-30 `Buffer::setHideLineChanged` mechanism (begin click = show+delete markers, end click likewise; the reference's quirk of removing an END-only marker with no BEGIN kept); returns false otherwise so the bookmark toggle proceeds.
- **`AppDelegate editorScintillaNotification:`** — the two new branches (NppNotification.cpp:150-203): active-view switch (`switchEditViewTo:` :155-158/:183-186), `SCI_LINEFROMPOSITION` (:160), folder margin → `marginClick:` (:163; the `_pDocMap->fold` :164-166 seam 🔜 Phase 50, the `_smartHighlighter.highlightView` :168-170 seam commented — SmartHighlighter is not ported), symbol margin → no-modifier click → `hidelineMarkerClicked:` ?: bookmark toggle (:172-175); right-click → symbol margin + no modifiers → `bookmarkPopup` tracked at the pointer (`GetCursorPos`+`TrackPopupMenu` :190-199 — Tier-3 `NppMenuPopupController trackContextMenu:` reads `[NSEvent mouseLocation]`, no `NSApp.currentEvent` gate since `GetCursorPos` always succeeds).
- **`bookmarkPopup` + `_populateBookmarkItems:`** (`NppCommandDispatcher`): rc:731-740's 10 `Bookmark MENUITEM`s (Toggle ⌘F2 / Next F2 / Previous ⇧F2 / Clear All / Cut / Copy / Paste to (Replace) / Remove / Remove Non-Bookmarked / Inverse), same `nppInvoke:` target-tag routing as the Search menu; the Search-menu Bookmark submenu now shares the builder. The bookmark inline family (`bookmarkPresent:/Add:/Delete:/Toggle:/Next:`) moved to the public header block (public in the reference, `Notepad_plus.h:559-592`).
- **Bridge**: the `kNppEditorNotificationName` userInfo gained `margin` (the `SCNotification.margin` field — the dispatch's `notification->margin`).

**Three lessons this phase:**
1. **The reference never lets Scintilla fold on click.** `SCI_SETAUTOMATICFOLD` is set to SHOW|CHANGE only (`Notepad_plus.cpp:442`) — no CLICK bit — so the core always sends `SCN_MARGINCLICK` and `marginClick()` *is* the fold handler. (The vendored Cocoa frontend's own `margin == 2` auto-toggle in `ScintillaView.mm` also never fires for NPP: the folder margin is 3 and the delegate is set.) Porting the bit verbatim is what keeps Ctrl/Shift/plain semantics alive.
2. **The lexer owns the fold levels — on Windows too.** Debugging the fold tests uncovered Scintilla 5.6's *packed* fold level: `LexAccessor::FoldLevelForCurrentNext` stores `current | next << 16` (hence a raw `SCI_GETFOLDLEVEL` of `0x4000400` = BASE|BASE), and every re-styling overwrites manual levels — `GetLastChild` → `EnsureStyledTo` → `LexerCPP::Fold` runs inside fold ops themselves. The demo buffer is L_CPP (Phase 3), so the suite's manual `SETFOLDLEVEL` values were legitimately being re-folded away; the reference behaves identically (a C++ buffer's levels are the lexer's). Fix: fold-level tests detach the lexer (`SCI_SETILEXER 0` — the Normal-text equivalent) and re-install with `defineDocTypePartial:`; no vendor change (the vendored `PerLine.cxx`/`LexCPP.cxx` are byte-identical to the reference, diff-verified).
3. **`IsSubordinate` is strict.** Children must carry a *strictly greater* level number than the header (`Editor.cxx` `IsSubordinate` uses `>`); children at the same BASE as the header make `SCI_TOGGLEFOLD`/`GetLastChild` silently no-op — the original test's fold "failures" were test-fixture errors, not port bugs.

**Verification:**
- Build: **zero warnings** (port targets).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView 1044 ✅` (37 new Phase-33 checks: symbol-margin state + `showMargin`; bookmark add/toggle/next-wrap/clear through the dispatcher; symbol-margin click toggles the line's bookmark + a modified click is ignored (`!notification->modifiers`); a folder-margin click never touches bookmarks; hide-marker click semantics (begin/end toggle the section, END-only removal quirk, no-marker line returns false); manual fold levels survive without a lexer + `GetLastChild` spans 1..3; plain click toggles one header (+sibling stays visible) and re-expands; Ctrl+click contracts the header *and* the child header; Shift+click forces all children visible; the popup's 10 items + tags + target routing; restore pins). Baseline 1007→1044.
- Live QA (6 shots `qa/phase33-bookmarks/`, `NPP_QA_PHASE33=<bookmarks|marginclick|popup|hidehidden|hidereshow|foldclick>` on a temp config tree, Aqua-pinned, instances SIGKILLed): ① `bookmarks` — three blue circles in the symbol margin; ② `marginclick` — the line-4 bookmark arrived through the synthetic `SCN_MARGINCLICK` path; ③ `popup` — the 10-item Bookmark popup tracked at the pointer (region capture — the menu is its own layer-101 window); ④ `hidehidden` — green hide-begin/end triangles, middle section collapsed; ⑤ `hidereshow` — the BEGIN-marker click re-showed everything; ⑥ `foldclick` — the fold margin shows "+", children hidden.
- Housekeeping: host repo `git status --porcelain` clean; the user's CrossOver reference untouched throughout; no port instance left running.

**Decisions locked:** the plan label's "bookmark panel" wording corrected to the actual scope (no such window exists in the reference); the Preferences "Display bookmark" checkbox (`IDC_CHECK_BOOKMARKMARGE` → the `NPPM_INTERNAL_SYMBOLMARGIN` toggle handler, `NppBigSwitch.cpp:4175`) lands with the Preferences dialogs (Phases 51-54 — `_bookMarkMarginShow` default true is already ported); the bookmark popup is a fresh `NSMenu` per track (the reference re-uses the live submenu, but `validateMenuItem:` runs per `update` — identical enablement/checks, the Phase-18 owner-drawn renderer is the Tier-3 equivalent); the right-click branch has no bookmark-presence gate (the reference tracks the menu unconditionally — verified `NppNotification.cpp:188`).

**Known gaps (by design):** the `_pDocMap->fold(lineClick, …)` fold-sync — Phase 50 (Document Map); the `_smartHighlighter.highlightView` refresh — the SmartHighlighter port (its `PORTING_MAP` "2" is the module-list tier column, no phase assigned yet); the Preferences bookmark-margin toggle — Phases 51-54.

## Phase 34 — Text direction + colour picker ✅ (2026-11-25)

**Goal:** the remainder of the plan's "Mark & style editing, text direction, 256-color dialog" line. The audit found the Mark family (Mark All / Mark All in Bookmarked / Copy Marked) already real since Phases 27/29 and **no 256-color dialog anywhere in the reference** — the `ColourPicker` module is the swatch control + the 48-swatch `ColourPopup` grid (the `NB_MAX = 256` in `WordStyleDlg.cpp` is a text-buffer size, and the Style Configurator itself stays in Phases 37-38). What this phase delivers: the **text-direction tail** (`NppCommands.cpp:4096-4123` + `ScintillaEditView.cpp:4536-4601`) and the **colour-picker controls** (`WinControls/ColourPicker/ColourPicker.{h,cpp}` + `ColourPopup.{h,cpp,rc}`), plus the two config.xml chapters they read (`MISC muteSounds`, `ColorPickerCustomColors`). Plan line corrected above.

**Delivered:**
- **`NppGUI._muteSounds`** (`Parameters.h:796`) fed by the `MISC` GUIConfig chapter's `muteSounds` attribute (reference read `Parameters.cpp:7030`; the write side joins the Preferences checkbox — the chapter survives `saveConfig_xml` untouched); the RTL/LTR "already-in-direction" `MessageBeep(MB_OK)` is now gated on it (`NppCommands.cpp:4105-4106` verbatim, `NSBeep` Tier-3).
- **Per-buffer direction tail** (`ScintillaEditView.cpp:4599-4600`): `changeTextDirection:` ends with `getCurrentBuffer()->setRTL(isRTL)` (null-guarded for the FileManager scratch view — documented adaptation), closing the loop with the `activateBuffer:` tail's re-apply (:2408-2409, ported earlier) and the session `<File RTL="yes">` attribute (read `Parameters.cpp:1211` / write `:1375` + the dispatcher's save/load wiring — round-trips with a Windows session).
- **`NppColourPicker`** (`Sources/App/NppColourPicker.{h,mm}` — Tier-3 `NSView` for the 25×25 Button subclass): fill + border (`WM_ERASEBKGND drawBackground`), the disabled `HS_FDIAGONAL` hatch with the white-strikeout-on-dark rule (`drawForeground`, `ColourPicker.cpp:76-97` — the `R+G+B < 200` test verbatim), `mouseDown` opens the popup anchored at the client (left+2, bottom) point (`ColourPicker.cpp:129-137`), right-click toggles the enabled state (`WM_RBUTTONDOWN` :149-161), `WM_PICKUP_COLOR` becomes the pick block with the `!= clr` notify gate (:177), default red (`ColourPicker.h:46`), `grayOutForWindowDisable` carries the `WM_ENABLE(FALSE)` gray-out (:194-202) for the Preferences dialogs; the `CPN_COLOURPICKED` parent hop becomes the `onColourChanged` block.
- **`NppColourPopup`** (`Sources/App/NppColourPopup.{h,mm}` — Tier-3 borderless key panel for `IDD_COLOUR_POPUP` 132×113 DLU @ ×1.5): the **48-entry `colorItems` table diff-verified byte-identical** to `ColourPopup.cpp:39-50` (including the reference's duplicated `RGB(64,0,64)` pair at indices 36/37 — kept); the 8×6 owner-drawn grid ports `WM_MEASUREITEM`/`WM_DRAWITEM` verbatim (swatch inset −3 + 1px black frame, `ODA_SELECT` BTNSHADOW up-left/across-top + BTN_HIGHLIGHT down-right/across-bottom, COLOR_3DFACE frame when unselected); mouse-down pick == `LBN_SELCHANGE` (fires on mouse-down in the Win32 listbox); resignKey == `WA_INACTIVE` destroy (:263-271); "More Colors..." (`DEFPUSHBUTTON`) closes the popup first then opens the Tier-3 `NSColorPanel` (the ChooseColorW file-dialog precedent) seeded via `CC_RGBINIT`, delivering on panel close only when changed (the Cancel path sends nothing, :222-246).
- **`NppGUI._colorPickerCustomColors`** (`Parameters.h:724-731`, the 16 ChooseColor custom slots, issue #4782): the `<GUIConfig name="ColorPickerCustomColors" color0..15>` chapter read verbatim (`:6054-6063` — per-slot default = current value, so partial chapters keep untouched slots) + the targeted `writeColorPickerCustomColors` writer (`:8276-8288`); the Windows "Define Custom Colour" mutator UI has no NSColorPanel counterpart (documented Tier-4 delta) but the chapter round-trips with a Windows install's config.xml.

**Three lessons this phase:**
1. **The plan's "256-color dialog" is a phantom.** The only 256 in the module is `WordStyleDlg::updateExtension`'s `wchar_t ext[NB_MAX]` buffer; the colour popup's grid is 48 entries and the full-colour side is the Win32 `ChooseColorW` common dialog. Correcting the label (Phase-33 precedent) kept the phase scoped to what the reference actually ships.
2. **`releasedWhenClosed` is a landmine for ARC-created `NSWindow`s.** The suite's scratch window crashed ~1 s after the suite with `objc_release` inside an Apple-Event pool drain (zombie log: `-[NSWindow release]` on a freed instance): `alloc/init` (+1) + ARC's scope release + `close` (the default `releasedWhenClosed` YES releases again) = double-free. Fix: `releasedWhenClosed = NO` on every programmatic window that gets `close`d — the crash surfaced a full second after the offending code, so the zombie tool was the fast path.
3. **The RTL apply lives in `activateBuffer`, not `bufferUpdated`.** `ScintillaEditView.cpp:2408` is inside `activateBuffer` (starts :2346); `bufferUpdated` starts at :2456. The first test draft called `bufferUpdated:mask:0` and correctly failed — the port's re-apply was already in the right method.

**Verification:**
- Build: **zero warnings** (port targets).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView 1070 ✅` (26 new Phase-34 checks: LTR start + RTL/LTR switch + buffer-flag + wrap-state-unchanged + already-in-direction inert; `activateBuffer` re-apply both directions; the 48-entry table endpoints + the 36/37 duplicate pair; swatch defaults; popup open → pick → notify → destroy, unchanged-colour pick silent, More Colors panel seeded + Cancel-silent; `MISC muteSounds` + `ColorPickerCustomColors` read/write/round-trip + MISC survival through `saveConfig_xml`; session `RTL` attribute round trip; restore pins). Baseline 1044→1070.
- Live QA (5 shots `qa/phase34-colourpicker/`, `NPP_QA_PHASE34=<swatch|popup|picked|more>` + `NPP_QA_MENU=3`, temp config tree `/tmp/npp_qa_p34`, Aqua-pinned, instances SIGKILLed): ① `swatch` — the three swatches: default red, dark-blue disabled with the white "/" hatch, green; ② `popup` — the 48-swatch grid + "More Colors..." default button open under the red swatch; ③ `picked` — the red swatch now `RGB(128,0,0)` after the synthetic grid pick, popup gone (log: `picked index 2 -> colour 000080, popup gone`); ④ `more` — the `NSColorPanel` seeded red; ⑤ `view-menu-rtl` — the View menu's "Text Direction RTL ⌘⌥R / LTR ⌘⌥L" pair (in-window menu bar, layer-101 popup window).
- Housekeeping: host repo `git status --porcelain` clean; the user's CrossOver reference untouched throughout (System Events initially matched the CrossOver process — targeted by `unix id` afterwards, and nothing was ever sent to the CrossOver one); no port instance left running.

**Decisions locked:** the plan label corrected to "Text direction + colour picker" (no 256-color dialog exists; `WordStyleDlg` stays in 37-38); ChooseColorW → `NSColorPanel` (the file-dialog precedent, Tier-3) with the custom-colour slots persisted-but-unmutated documented as a Tier-4 delta; the colour controls land now (suite-driven) because the first reference consumers — the Preferences dark-mode pickers and the UDL editor — are Phases 39/51-54; the `_pDocMap->changeTextDirection` branch of the RTL command stays a Phase-50 seam.

**Known gaps (by design):** the visual pixel mirror (`WS_EX_LAYOUTRTL`) — no Cocoa-frontend equivalent, documented delta; the DirectWrite-incompatibility guard — Windows-only branch; the `ColorPickerCustomColors` mutator UI — Tier-4 (no NSColorPanel equivalent); the `MISC` chapter's write side + the muteSounds checkbox — Preferences phases (51-54); the RTL locale defaults (`_isRTL`/`_isEditZoneRTL` from the UI language) — Phase 58; the `WM_ENABLE` gray-out consumer — Preferences dialogs; the Style Configurator (`WordStyleDlg`) — Phases 37-38.

## Phase 35 — Language-definition table: `langs.model.xml` / `langs.xml` parsing ✅ (2026-11-25)

**Goal:** the language-definition system. The audit found the plan's `LanguageDefinition` class **does not exist in 8.991** (the second phantom after Phase-34's "256-color dialog") — the language table lives entirely in `NppParameters`: the `load()` chapter (`Parameters.cpp:1427-1493`), the table feed `feedKeyWordsParameters` (:5986), keyword extraction `getLangKeywordsFromXmlTree` (:2157), the model-merge pair `updateFromModelXml` (:2196) + `updateLangXml` (:2333), and the lookups `getLangFromExt` (:4459), `getLangIDFromStr` (:5767), `getKwClassFromName` (:675). The implementation therefore landed in the port's `NppParameters` — no new module.

**Delivered:**
- **`langs.model.xml` shipped verbatim** (584 703 B, 96 `<Language>` entries) as a bundle resource (`project.yml` `buildPhase: resources`); the reference's "next to the exe" model location becomes the bundle `resourcePath` through a new `NppAppDefaults::_nppPath` seam (Tier-2 — Windows = exe folder, macOS = bundle Resources), set at boot before `load()`. The user file is `~/Library/Application Support/Notepad++/langs.xml` — byte-compatible with a Windows install.
- **`loadLangsXml()`** — the chapter verbatim: missing file → `copyModelFile` bootstrap (`CopyFile(…,FALSE)` → `NSFileManager copyItemAtPath:` Tier-3); zero-length/parse failure → the `"Load langs.xml failed!\rDo you want to recover your langs.xml?"` **Configurator** Yes/No box (IDYES → recover by copy) and the follow-up `"Load langs.xml failed!"` OK box; `feedKeyWordsParameters` builds the `_langList[LangType]` table (name → `getLangIDFromStr` built-in table, ext list, comment symbols, `tabSettings` via `Lang::setTabInfo`, `<Keywords>` → `getKwClassFromName` → `LANG_INDEX_*` → `setWordList`); `load()` calls it BEFORE config.xml (reference order). PORT SEAM: the chapter opens with `resetLangList()` + frees the previous `_pXmlDoc._doc` (the reference runs `load()` once per process; the suite re-runs it against redirected dirs — same pattern as `loadSessionXml`'s `_session` reset).
- **Model merge — `updateFromModelXml` + `updateLangXml`**: the `modelDate`/`modelFileLastModifiedDate` gate (equal/older user version → stamp + save, no merge; newer model → merge), ext merge (user-first, `isInList`-deduped, appended), keyword word-merge (missing words appended, list re-sorted), missing `<Keywords>` elements and whole model-only `<Language>`s cloned into the user tree, then save. The styles half of `updateFromModelXml` (per-style `<Style>` merge) is a documented **Phase-37 stub** — `stylers.model.xml` is that phase's material.
- **Lookups + constants**: `getLangIDFromStr`, `getLangFromExt` (reverse scan — later `<Language>` wins shared exts, case-insensitive via the verbatim `isInList` (`Common.cpp:326`)), `getLangExtFromName`/`getLangExtFromLangType`, `getLangFromIndex`/`getLangFromID` (nullptr end-marker), `getKwClassFromName`; `LangIdxStyle`/`NB_LANG`/`NB_MAX_EXTERNAL_LANG` in `NppConstants.h`; `nppFileTimeToYMD` (`localtime_r` Tier-3) feeds the model-file date comparison.
- **The `NppAppDefaults` seams went live**: `nppLangFromExt`/`nppGetLangFromIndex`/`nppGetLangFromID` now resolve through `NppParameters` (they were factory stubs); the LexerStyler trio (`nppGetNbLexerStylers`/`nppGetLexerStylerUserExt`/`nppGetLexerStylerName`) stays an empty seam until Phase 37; the external-lexer table stays 0 (the `plugins/externallexers` loader is plugin-system territory); `nppUserDefinedLangNameFromExt` stays nullptr (UDL = Phase 39).
- **Consumers activated with no further wiring** (they were already coded against the seams): `Buffer::getCurrentLang` + the comment-symbol accessors (`Buffer.h:338-355`), the Window dialog's Type column + `ExtSorter`/`LangSorter`, `getHtmlXmlEncoding`, `determineLanguageFromExtName` on file open, and the **real-algorithm `undoStreamComment` branch** (the p31 suite's no-symbols no-op case flipped to the block-comment un-comment path).
- **Suite seams**: `hostOkHandler` (records+swallows the MB_OK box, same pattern as `hostYesNoHandler`); `resetLangList()` public.

**Four lessons this phase:**
1. **`LanguageDefinition` is a phantom.** Grep-proven: no such class in 8.991. Correcting the plan label to the `NppParameters` chapter kept the phase in the right module (Phase-33/34 precedent).
2. **pugixml fails 0-byte files.** `load_file` on an empty file returns `status_no_document_element` — so the reference's "zero-length file" recovery prompt *is* the ordinary load-failure path, identical on both platforms; the NO answer then falls through to the second `"Load langs.xml failed!"` OK box (the suite pins `boxes.count == 2` for that branch).
3. **Accumulator resets are mandatory for re-runnable chapters.** The debug run showed `nbLang = 100` — the table had been *appended* three times (suite re-runs) and hit the `NB_LANG` cap. The reference's once-per-process `load()` hides this; every port chapter the suite re-runs needs its own reset (now `resetLangList()` at the top of `loadLangsXml`, mirroring `loadSessionXml`).
4. **Don't assume boot state mid-suite.** At p35 time the current buffer is the suite-restored *untitled* doc (`L_TEXT`), not the boot C++ demo — the `getCurrentLang` checks drive `setLangType` explicitly and restore, instead of assuming the boot language.

**Verification:**
- Build: **zero warnings** (port targets; `xcodegen generate` re-run for the new resource).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 1118 ✅` (**43 new Phase-35 checks**, baseline 1075→1118: boot table ≥90 + index bounds + XML order; `getLangIDFromStr` cpp/normal/python/unknown; `getLangFromExt` cpp/h/py/CPP/txt/unknown; cpp entry name+`//`+`/* */`; python `#` + `tabSettings 132` (0x80|4); `getLangFromID(L_TEXT)`→normal; `getWordList` cpp `instre1` carries `operator`, normal empty; `getLangExtFromName`/`FromLangType`; `Buffer::getCurrentLang` + comment accessors + restore; temp-tree bootstrap (copy + feed + `modelFileLastModifiedDate` stamp + silent), 0-byte + YES recovers, 0-byte + NO prompt+OK-box+empty, malformed → OK box, older-user merge (`modelDate` 20261004→20261005, ext `txt`→`txt ini`, keywords `aaa bbb`+`ccc` sorted, `type1` + python `<Language>` cloned, silent), second run no re-merge, equal-version gate stamp-only; real-file reload restore).
- End-to-end: first real launch bootstrapped `~/Library/Application Support/Notepad++/langs.xml` — 96 entries, `modelDate="20261005"`, `modelFileLastModifiedDate="20261125"` (today's stamp on the first merge pass) — exactly the Windows first-run contract; the p31 Window-dialog Type cell now reads `normal` for the `.txt` buffer (was the empty stub); screenshot: `new 1 - Notepad++` renders the C++ demo with the status bar `C++ source file` resolved from the table.
- Housekeeping: host repo `git status --porcelain` clean; user `session.xml` clean 1-entry; port instance quit after verification.

**Decisions locked:** implementation in `NppParameters` (no `LanguageDefinition` module exists); model template = bundle resource via `_nppPath` (Tier-2); `loadLangsXml()` exposed publicly as a seam (same rationale as `loadSessionXml`); the merge's styles branch, the LexerStyler trio and `saveLangsXml` — Phase 37; external-lexer table — plugins phase; UDL name seam — Phase 39.

**Known gaps (by design):** `<Style>` merging + `stylers.model.xml` — Phase 37–38; `plugins/externallexers` scanning + `NB_MAX_EXTERNAL_LANG` consumers — plugins phase; `userDefine.lang.xml` + "Define your language…" — Phase 39; the Language-menu "Change Language…" ext→language user mapping dialog — Phase 36 audit; `NppDarkMode` irrelevant here (headless table).

## Interlude (post-Phase-34): ✅ "27 × new 1 tabs" — suite-buffer hygiene fix (2026-11-25)

**Reported by the user:** the macOS app restored 27 identical `new 1` tabs and ⌘N kept
creating more `new 1`s instead of incrementing (`new 2`, `new 3`, … like the Windows
reference).

**Root cause (not a porting gap):** `FileManager::nextUntitledNewNumber` is ported
verbatim and self-tested (Buffer.cpp:1835 reference) — the numbering math was fine. The
startup self-test suites share the app's real FileManager: several phases create real
buffers and *move the boot documents between the two views* (p23 "move to other view"
parks the demo doc in the sub view; p24 session load replaces / kills the sub view's boot
doc; the p24 placeholder test's `missing.txt` buffer gets renamed to `new 1` via the
reference's missing-file + dirty-content path when the later suites write the demo text
into it). The leftovers then reached the user twice: (a) live numbering — dozens of
visible untitled `new 1` buffers pin `nextUntitledNewNumber` to 1; (b) persistence — the
quit-time `getCurrentOpenedFiles` capture (untitled+empty entries skipped,
Notepad_plus.cpp:6590) wrote them into the user's `session.xml`, so every later boot
restored 27 `new 1` tabs (also why the demo document came back in the *sub* view as
Normal Text with a red dirty icon, and the main view showed a lang-0 lookalike).

**Fix (port-only suite hygiene in `_runEditorSelfTests`, AppDelegate.mm):** snapshot the
buffer set *and both tab models* before the suites; after the last suite, ① close every
buffer not in the snapshot, ② restore each view's boot tab model — re-add live boot docs
(`loadBufferIntoView dontClose:YES`), swap a fresh untitled doc into any tab whose buffer
the suites killed (the reference's replace-branch dance, Notepad_plus.cpp:4988-4993), and
evict foreign tabs with the last-tab guard bypassed (the guard at :4974 protects the
*user's* last clean tab, not suite state — mark dirty, `removeBufferFromView` never
prompts), ③ re-arm `SCI_EMPTYUNDOBUFFER`+`SCI_SETSAVEPOINT` so the demo doc starts clean
(the blue tab icon; the suites' demo-text restore re-armed the save point on whichever
buffer was current then, not the demo doc). Runs before `loadLastSession`, so a real
restored session is never touched.

**Gotchas hit:** BufferID is the `Buffer*` itself (`getBufferByID` is an identity cast) —
boot ids can legitimately die mid-suite, so every restore step checks them against the
live buffer list first (the first draft crashed `construct_at` on a dangling id); the
`alive()` snapshot goes stale *inside* the restore (fresh docs created after it) — the
invariant checks recompute the live list.

**Verification:** zero-warning build; `NppCore 73 ✅ · NppBuffer 159 ✅ · NppEditorView
1073 ✅` (3 new hygiene gates: main view == boot doc(s); sub view holds one clean empty
untitled doc; main view shows the startup demo text. Baseline 1070→1073). Fresh boot →
single clean `new 1` demo tab (C++ highlighted); ⌘N×2 → `new 1 · new 2 · new 3`, all
clean icons; ⌘Q → `session.xml` = 1 entry (`lang="C++" filename="new 1"
backupFilePath=""`) — the reference's own capture rules. Orphaned `backup/new 1@…`
snapshot files from the polluted runs (28, all unreferenced) removed; host repo clean;
no port instance left running (a fresh one was started for the user afterwards).

## Interlude (post-Phase-34): ✅ grey toolbar backgrounds — BMP mask-colour fix (2026-11-25)

**Reported:** every toolbar icon in the port sat on a grey square; the Windows reference
draws the same icons flat on the white band. Pixel probe of the live port: the boxes were
exactly RGB(192,192,192) — the classic Win32 toolbar bitmap mask colour.

**Root cause:** `tools/convert_toolbar_icons.py` keyed transparency on *palette index 0*
(misreading `LoadImage LR_LOADTRANSPARENT`), but the classic `icons/standard/toolbar/*.bmp`
carry their background at **palette entry 7 = RGB(192,192,192)** — index 0 is an ordinary
glyph colour (e.g. `newFile.bmp` pal[0] = (49,107,24)). Windows draws those pixels
transparent because the toolbar control's default `TB_SETBITMAPMASKCOLOR` is
RGB(192,192,192) ("By default, this color is RGB(192,192,192)"), a *colour* rule, not an
index rule. The converted PNGs therefore baked the grey background in (and punched holes
into glyphs where index 0 did occur).

**Fix:** the converter now keys on the exact colour RGB(192,192,192) in every bit depth
(4/8/24/32bpp; 32bpp keeps its stored alpha too) and reads the palette at
`14 + biSize` with `biClrUsed` (the old `54 + …` offset assumed BITMAPINFOHEADER).
Regenerated all 252 PNGs; corner-pixel audit shows the transparent backgrounds back
(`std-newFile`/`std-undo`/`std-print` corners alpha 0; `std-copy` corner stays opaque —
its glyph legitimately reaches the corner). Live screenshot: full strip flat, only 7
near-192 pixels left in the band (icon anti-aliasing, not boxes). `reg-*`/`fil-*` ICO
sets were unaffected (PNG-compressed entries carry real alpha); `convert_tab_icons.py`
(ICO) and `convert_dock_icons.py` (24bpp, reference draws it opaque — `LoadImage`
flags 0, DockingCont.cpp:588-590) audited, no change needed.

**Also fixed:** `NppToolbarView.mm` `NppToolbarButtonCell` drawRect — missing braces made
the pressed-state 1px bitmap nudge read `if (self.pressed) org.x += 1; org.y += 1;`, so
every icon drew 1px low at rest; now properly guarded (the views are flipped, so `y += 1`
is the right "down").

**Verified:** zero-warning rebuild; live boot screenshot of the full toolbar strip flat
like Windows; App is unchanged apart from the two drawing fixes above.

## Phase 36 — Lexer application per buffer + auto-detection: the full `defineDocType` port ✅ (2026-11-26)

**Goal:** replace the Phase-3 partial `defineDocType` (global-styles head/tail + one hard-coded cpp demo install) with the reference's full per-document language application: `ScintillaEditView::defineDocType` (`ScintillaEditView.cpp:1753-2191`) + the 13 complex lexer installers (`:974-1505`) + the ~72 header-inline simple installers (`ScintillaEditView.h:758-1105`) + the keyword pipeline (`setLexer`/`makeStyle`/`setKeywords`/`populateSubStyleKeywords`/`concatToBuildKeywordList`), the `setWordChars` pair of `activateBuffer` (`:2378`) and the `setTabSettings(Lang)` tail (`:2180` + `:4440`). Auto-detection itself (`detectLanguageFromTextBeginning`, the `initNew` special names) had landed in earlier phases — this phase made it drive real lexers end-to-end.

**Delivered:**
- **`defineDocType:`** (`NppEditorView.mm`) — verbatim structure: global-styles head (`STYLE_DEFAULT` + `COLORSTYLE_ALL` override + `SCI_STYLECLEARALL` — now `applyGlobalStylesHead`), the 10 `setSpecialIndicator` find/tag defaults + the `FINDDLG_HIGHLIGHT_INDIC` same-colour line (`:1782`), the folder-margin gate (`folderStyle != NONE` → `showMargin:NppMarginFolder shown:isNeededFolderMargin`), the full language switch (cpp family incl. GOLANG's backquoted strings, JS, TCL, ObjC, the hypertext family chained through `setXmlLexer:`, JSON/JSON5, and every simple language with its exact `LIST_*` mask + extra properties: asm/fortran/r/baan/avsn/forth/nncrontab/oscript/rebol/rust word chars, sql backslash, ruby/csound/baan EOLFILLED, errorlist/escseq escape-sequence visibility via `isShownCcUniEol`), the global-styles tail (`applyGlobalStylesTail`), `setTabSettings:` and the per-language indent-guide mode (`isPythonStyleIndentation` → `LOOKFORWARD` else `LOOKBOTH`). Call sites swapped at the reference's positions: `bufferUpdated(BufferChangeLanguage)`, `activateBuffer`, boot.
- **Keyword pipeline verbatim**: `setLexerFromLangID:` (`CreateLexer(_langNameInfoArray[langID]._lexerID)` → `SCI_SETILEXER`), `setLexer:whichList[:baseStyleID:numSubStyles:]`, `setKeywords:`, `concatToBuildKeywordList` (styler keywords + `" "` + the Phase-35 langs-table words), `populateSubStyleKeywords:` (incl. the reference's `& 0xFF` quirk on `SCI_ALLOCATESUBSTYLES`), `makeStyle:` (styler lookup through the new `nppGetLexerStylerByName` seam), the fold properties tails.
- **`NppLexerStylerSeed` (new, `NppCore`; deleted again in Phase 37)** — the `makeStyle` seam's Phase-36 tier: the verbatim `<LexerType name="cpp">` table (28 entries) from `stylers.model.xml`, so the demo keeps every colour while the full `stylers.model.xml` parser lands in Phase 37. All other languages get lexer + keywords but no per-language colours yet (documented gap); `setJsLexer` accordingly runs the reference's retro-compatibility branch (the modern branch needs the `javascript` styler — Phase 37).
- **`setWordChars` trio** (`:1608-1657`) + the `_defaultCharList` capture (`init():510-522`, static `s_defaultCharList`, captured in `configureEditor`); `activateBuffer` now runs it right after `defineDocType`, exactly at `:2378`.
- **`setTabSettings:`** — the `langs.model.xml` `tabSettings` overrides (python `132` → width 4 + spaces) with the `NppGUI` defaults as fallback; the new `NppGUI` fields (`_tabSize/_tabReplacedBySpace/_backspaceUnindent/_backSlashIsEscapeCharacterForSql/_isWordCharDefault/_customWordChars`) landed in `Parameters.h` with the Windows defaults.
- **`setUserLexerName:`** = Phase-39 seam (installs the `user` lexer, the UDL container lookup always fails — the reference's own early-return); the external-lexer default branch = plugins-phase seam (empty table = the reference's fresh-install state); the `isCJK()` code-page block (`:1822-1831`) = documented Tier-4 no-op (macOS has no ANSI code pages, documents are always `SC_CP_UTF8`).

**Four lessons this phase:**
1. **`SCI_SETWORDCHARS` is a raw-byte API.** The stock word-char list returned by `SCI_GETWORDCHARS` includes bytes `0x80-0xFF` (Scintilla's default word class = every non-ASCII byte), so it is **not valid UTF-8**: round-tripping it through `NSString` yields `nil`, and `SCI_SETWORDCHARS` with `lParam == 0` *first resets every class to non-word* (`SetDefaultCharClasses(false)`) — word motion/word-find broke in 8 tests until `restoreDefaultWordChars`/`addCustomWordChars` passed the raw `char*` straight to Scintilla (the reference's own pattern). The p36 suite now pins the 191-byte round trip including the high bytes.
2. **The table's `_lexerID` column is the truth, not the lexer's popular name.** `L_HTML → "hypertext"`, `L_JS_EMBEDDED`/`L_JAVASCRIPT → "cpp"` (Notepad++ lexes JS with the cpp lexer), `L_JSON5 → "json"`, `L_MSSQL → "mssql"`, `L_MAKEFILE → "makefile"` — the suite expectations had to be re-derived from `_langNameInfoArray` + the vendored `LexerModule` names, exactly like the reference resolves them.
3. **Stylers-table entries override the built-in indicator defaults** — `defineDocType` checks `stylers.findByID` first: `stylers.model.xml:2003-2015` carries `Find matches highlight all` (28, `0080FF`) and `Mark Style 4` (22, `8000FF`), which differ from the built-in blue/purple. Windows shows the table colours; the port now pins those two overrides (the other table bg colours equal the built-ins).
4. **A suite that opens files must expect the single-clean-untitled replace branch** (`Notepad_plus.cpp:4935`): the suite's boot doc is clean+untitled, so the first `doOpen` replaced (killed) it and broke the hygiene gate. The p36 file section now adds a pad untitled tab first (normal multi-tab state → replace never fires) and removes it via `removeBufferFromView` after. The `setText`-based styling checks also restore `demoText` at the end (the hygiene block re-arms the save point).

**Verification:**
- Build: **zero warnings** (`xcodegen generate` re-run for `NppLexerStylerSeed.cpp`).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 1158 ✅` (**40 new Phase-36 checks**, baseline 1118→1158: 12 lexer-switch spot checks (cpp/python/xml/hypertext family/cpp-JS/null/user/json/sql/golang-property) + the all-languages loop `L_TEXT..L_EXTERNAL-1` installs a non-null lexer + the L_ASCII styles-only branch; python `def`/`pass` → `SCE_P_WORD` + `foo` → `SCE_P_DEFNAME` via the langs table; cpp `int` → `SCE_C_WORD2` + the seed's green `SCE_C_COMMENT`; the 10 indicator defaults incl. the two stylers overrides; python `tabSettings 132` vs GUI defaults; fold-margin gate hidden-for-`L_TEXT`/shown-for-`L_CPP`; `LOOKFORWARD`/`LOOKBOTH`; BaanC word chars 65 bytes → `setWordChars` restores the 191-byte stock list (high bytes in, `:` gone) + `addCustomWordChars` appends `~`; the five auto-detect chains `<?xml`/`<?php`/ruby-shebang in `.txt` + `makefile`/`CMakeLists.txt` → detected language + real lexer through the open path; `IDM_LANG_PYTHON` → `setLanguage` → `BufferChangeLanguage` → python lexer installed).
- Screenshot: the demo renders identically — keywords now flow from `langs.model.xml` (`int` blue, `printf` purple word2), comments green from the seed, fold margin + fold line intact; the CrossOver original's empty `new 2` tab confirms the same L_TEXT shape (no fold margin, `Normal text file`).
- Housekeeping: host repo `git status --porcelain` clean; user `session.xml` clean 1-entry; port instance quit after verification.

**Decisions locked:** the `makeStyle` styler seam = cpp-only seed until Phase 37 parses `stylers.model.xml` (then the JS modern branch + all per-language colours restore); `setUserLexerName` container = Phase 39; external-lexer default branch = plugins phase; CJK `SCI_SETCODEPAGE` block = Tier-4 no-op (UTF-8 policy); the `NppBigSwitch:2092` `setWordChars` re-apply rides the Preferences phase with its config chapter.

**Known gaps (by design):** per-language colours for every language + the JS modern branch + the `nfo` styler override — Phase 37–38 (`stylers.model.xml`/`stylers.xml` parser); UDL keyword lists/styles — Phase 39; external lexers — plugins phase. The substyle machinery (`populateSubStyleKeywords`) is live and fed from the langs table; the styler-side `keywords=` attributes join with the Phase-37 parser.

## Phase 37 — Styler table: `stylers.model.xml`/`stylers.xml` parsing + theme-independent global styles ✅ (2026-11-26)

**Goal:** replace the Phase-7 factory seed (`nppDefaultGlobalStyles()`) and the Phase-36 cpp-only `NppLexerStylerSeed` bridge with the reference's real stylers chapter: `NppParameters::load()`'s stylers bootstrap (`Parameters.cpp:1520-1563`) + `getUserStylersFromXmlTree` (`:2183`) + `addDefaultStyles` (`:5391`) + `addStyleDefaultColors` (`:5323`) + `feedStylerArray` (`:5278`) + `LexerStylerArray::addLexerStyler` (`:5439`) + `StyleArray::addStyler(styleID, styleNode)` (`:5465`) + the styles half of `updateFromModelXml` (with `updateStylesXml` `:2518`) + `writeStyles` (`:8854`) + `writeStyle2Element` (`:8979`) + the `strVal`/`hexStrVal` (`:640`) / `RGBHEX` (`:702`) helpers — so every language's colours, the JS modern branch, the `nfo` special and the search-result styles come from the parsed user `stylers.xml`, exactly like Windows.

**Delivered:**
- **`stylers.model.xml` shipped verbatim** as a bundle resource (`Resources/`, `project.yml`) — the byte-identical `PowerEditor/src/stylers.model.xml` (93 `LexerType` + 53 `WidgetStyle`, `modelDate=20261117`); `loadStylersXml` copies it to `<userPath>/stylers.xml` on first run (the `CopyFile(..., TRUE)` bootstrap — `bFailIfExists` TRUE is inert in the absent-file branch, Tier-2 stream copy).
- **`loadStylersXml()`** — the `load()` chapter between config.xml and session.xml (the reference's order): model copy, `_themeName` fallback (`:1533-1536`), the document load + the `Load "<path>" failed!`/`Load stylers.xml failed` box via the host seam (NativeLangSpeaker `LoadStylersFailed` + `darkMessageBoxW` fallback collapse to one Tier-3 seam; headless = no box), then `getUserStylersFromXmlTree`. **PORT SEAM:** the chapter clears `_widgetStyleArray`/`_lexerStylerVect` + releases the previous document first (the reference loads once per process; the suite re-runs `load()` against redirected dirs — same rationale as `resetLangList`/`resetLRFileList`).
- **`addDefaultStyles`/`addStyleDefaultColors`** verbatim — the 23 synthesis entries (multi-select ← `Selected text colour`, multi-carets ← `Caret colour`, bookmark/change-history margins ← `Line number margin`, the 4 change-history + 3 find-status + 10 tab colors, EOL `DADADA`, NPC ← `White space symbol`) with the `%.6lX`+`RGBHEX` re-serialization and `addStyler(0, newStyle)` parsing back (a no-op on a full model file, exactly as on Windows).
- **`updateFromModelXml(styles)` filled** — `stylers.model.xml`/`_pXmlUserStylerDoc`/`LexerStyles` switch + `updateStylesXml` (`:2518`) verbatim: the `styleID`-1..256-else-name widget map keys, the Default-Style default colors, `useDefaultColors = !endsWith(userDocPath, "stylers.xml")` (themes only — the user file keeps its colors), the `javascript.js` ← embedded-`javascript` colour-inheritance table (the 22 `do_embedded_to_dot_js_map` rows), and the three clone/merge levels; then `writeStyles` saves.
- **`feedStylerArray`/`addLexerStyler`/`addStyler`** verbatim — the `excluded=` → `_nppGUI._excludedLangList` feed, the `SortLexersInAlphabeticalOrder` sort (the reference's comparator pins `Search result` **last** — the Style Configurator shows it at the bottom), the `L_USER` substyle branch (`styleID >> 16 == L_USER` → `SCE_USER_STYLE_TOTAL_STYLES` cap + the `nppGetUdlStyleName` seam = Phase-39, `""` = the reference's empty `globalMappper().styleNameMapper`), the `hexStrVal`-`-1` → `0xFF…` STYLE_NOT_USED color shape, the `keywordClass` → `getKwClassFromName` slot and the `WordsStyle` text node → `Style::_keywords`.
- **`writeStyles`/`writeStyle2Element`** verbatim — the in-memory → XML sync + save (`%.6lX` of `RGBHEX`, the `HIBYTE(HIWORD())` untouched-color test as `(x>>24)&0xFF`, the `colorStyle`/`fontSize==0→""` quirks, the fontName-only-if-attribute-exists rule); the `_pXmlExternalLexerDoc` pass = plugins-phase seam (no external-lexer docs exist without `plugins/externallexers/*.xml` — the reference's fresh-install state) and `_themeSwitcher.getSavePathFrom` = Phase-38 seam (its factory map is empty → `L""` → in-place save, verbatim behavior).
- **Seams swapped live:** `nppGetNbLexerStylers`/`nppGetLexerStylerUserExt`/`nppGetLexerStylerName`/`nppGetLexerStylerByName` → `NppParameters::getLStylerArray()`; new `nppGlobalStylerArray()` → `getGlobalStylers()` drives the 9 former `nppDefaultGlobalStyles()` call sites (performGlobalStyles, the defineDocType head/tail, EOL/NPC/custom-color, search-result); `NppLexerStylerSeed.{h,cpp}` **deleted** (the parsed table carries the identical values — the p36 pins still pass); `setFinderStyle`/`setSearchResultLexer` (`NppSearchResultWindow.mm`) dropped their hardcoded factory table for the verbatim reference path (caret-line bg from the `searchResult` styler, `setLexer(L_SEARCHRESULT, LIST_NONE)` → `makeStyle`); `setJsLexer` now takes the **modern** branch (`javascript.js` exists in the model) with the retro branch kept verbatim for pre-7.6 user files.
- **`NppLexerStyler`/`NppLexerStylerArray`/`SortLexersInAlphabeticalOrder`** ported verbatim into `NppGlobalStyles.h` (name/desc/ext stay `std::wstring` — `wcscmp` against `_langNameInfoArray._langName`); the style-name constants (`FINDDLG_STAUS*`, `TABBAR_INDIVIDUALCOLOR*`, `g_npcStyleName`) joined `NppConstants.h`; `NppGUI` gained `_themeName` + `_excludedLangList`.

**Four lessons this phase:**
1. **The reference's `SortLexersInAlphabeticalOrder` pins `Search result` last, not first.** `comp(SR, x) = false` + `comp(x, SR) = true` makes it the maximum, so `std::sort` lands it at `_lexerStylerVect.back()` — which is exactly what the Windows Style Configurator shows. The suite expectation was corrected to `index 0 = "ADA"` (wcscmp: all-caps precede `ActionScript`) + SR last.
2. **`RGB()` packs BGR, `%.6lX` of `RGBHEX` re-expands to RRGGBB.** `pEdge->_fgColor = RGB(0xAB,0x12,0xCD)` is `0x00CD12AB` as a COLORREF; `writeStyle2Element` writes `fgColor="AB12CD"` — the byte-swap round trip is the reference's contract with the XML, and the suite assertion had to follow the math, not the intuition.
3. **The first-run file is byte-interchangeable with Windows.** The port's freshly-created `stylers.xml` matches the CrossOver bottle's ground-truth file: `modelDate` + `modelFileLastModifiedDate` stamp (the `updateFromModelXml` early-exit `writeStyles`), 93 + 53 entries, self-closing tags (pugixml `node_output_empty`), and even the two keyword-text nodes (`carp croak`, `download`) that make the `</WordsStyle>` counts match.
4. **`updateFromModelXml`'s two gates are load-bearing for the scenarios.** The `modelFileLastModifiedDate >= file-date` shortcut fires *before* anything is written (so a `20991231` file is never merged), while the `modelDate` compare (`v_user >= v_model` → `handleErrorThenExit` → `writeStyles`) is what stamps the fresh copy — the suite's crafted old/current/future files pin both paths plus the merge's "only missing attributes are added" rule (user `DEFAULT fgColor=FF0000` survives).

**Verification:**
- Build: **zero warnings** (`xcodegen generate` re-run: `stylers.model.xml` resource in, `NppLexerStylerSeed.cpp` out).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 1193 ✅` (**35 new Phase-37 checks**, baseline 1158→1193: boot tables 93/53 + keywordClass/text-node feeds + `_langName`-keyed lookups (`html` yes, `hypertext` no) + the SR-last sort + Default Style/Global override/find-status/tab/NPC entries + `_themeName` fallback; the live editor — python `KEYWORDS` blue-bold + `COMMENT LINE` green, html `VALUE` orange, the JS **modern** branch (`WINDOW INSTRUCTION 19 = 804000 bold`, `TYPE WORD 16 = 8000FF`, embedded 47 untouched), cpp unchanged vs the retired seed; temp-dir scenarios — first-launch copy + stamp, the 20200101 merge (cpp 1→28 styles, user color survives, 1+23+29=53 widgets), the 20991231 skip (2 LexerTypes, user `123456` drives the editor, JS **retro** branch remaps 47→`SCE_C_WORD`), the `writeStyles` round trip (`AB12CD`), the 4+23=27 `addDefaultStyles` synthesis (sibling-derived + literal colors) and the real-dir reload refilling without duplicates).
- Disk: the user `stylers.xml` byte-interchangeable with the Windows ground truth (see lesson 3); the suite's temp tree removed; `session.xml`/`config.xml` free of suite artifacts.
- Screenshot: the demo renders identically to the CrossOver original — the reference instance re-verified live by opening the same `.cpp` (blue bold `for`/`return`, purple `int`/`char`, orange `0`, blue `#include`, green comments, same fold margin); the reference instance restored (tabs emptied, demo tab closed) afterwards.
- Housekeeping: host repo `git status --porcelain` clean; port instance quit after verification.

**Decisions locked:** ThemeSwitcher (`_stylesXmlPath` + `addDefaultThemeFromXml` + `getSavePathFrom` + the dark-mode `windowsMode` config reader) = Phase 38 — the factory editor behavior is fully driven by the tables fed here; the `writeStyles` external-lexer-docs loop = plugins phase; `nppGetUdlStyleName` (`globalMappper().styleNameMapper`) = Phase 39; the reference's unguarded `widgetKey = attribute(...,"name")` nullptr path in `updateStylesXml` is guarded with `? : ""` (a model/user file without a name is malformed; the crash is UB, not behavior).

**Known gaps (by design):** the Style Chooser dialog + `.theme` load/save (`_themeName` switching) = Phase 38; UDL substyle names = Phase 39; external-lexer `WordsStyle` docs = plugins phase; the dark-mode ThemeSwitcher config reader rides with Phase 38/55.

## Phase 38 — Style Configurator dialog + theme load/save: the `ThemeSwitcher`/`WordStyleDlg` chapter ✅ (2026-11-26)

**Goal:** port the theme chapter end to end: `ThemeSwitcher` (`Parameters.h:1267-1333` + `getThemeFromXmlFileName` `Parameters.cpp:902-909`), the `Notepad_plus_Window::init` boot scan (`:229-276`), the `WordStyleDlg` Style Configurator (all of `WordStyleDlg.cpp`/`.rc`), `reloadStylers` (`:1198-1236`), the `writeStyles` save-path redirect (`:8939-8947`), `NppDarkMode::setThemeName`/`getThemeName` (`NppDarkMode.cpp:568-582`) + the `DarkMode` config.xml persistence, the shlwapi HLS trio (the `HLSColour` the tab bar + hover lightening live on), the `initTabCustomColors`/`initFindDlgStatusMsgCustomColors` live seeds (`:9368-9432`), `Notepad_plus::drawTabbarColoursFromStylerArray` (`:6748-6779`) + `setupColorSampleBitmapsOnMainMenuItems` (`:2871-2944`), `WM_UPDATESCINTILLAS` (`NppBigSwitch.cpp:2592-2620`), the `IDM_SETTING_IMPORTSTYLETHEMES` importer (`NppCommands.cpp:3454-3477` + `addNppComponents` `Notepad_plus.cpp:2962-2996`) and the Find status-message colouring (`FindReplaceDlg.cpp:5689-5735`) — so Settings > Style Configurator... opens the real dialog and switching themes re-styles the editor, the tab bar and the menus exactly like Windows.

**Delivered:**
- **`ThemeSwitcher` verbatim** (`Parameters.h`) — `addThemeFromXml`/`addDefaultThemeFromXml`/`themeNameExists`/`getSavePathFrom`/`addThemeStylerSavePath`/`getXmlFilePathFromThemeName` (the reference's inverted guard kept — the dead branch as written) + the static `getThemeFromXmlFileName` (`PathFindFileName`+`PathRemoveExtension` → `nppPathFindFileName` + last-dot strip); `_defaultThemeLabel = L"Default (stylers.xml)"`; **PORT SEAM** `clearThemeList()` (the reference builds the list once per process; the suite re-runs the stylers chapter against redirected dirs). `loadStylersXml` now sets `_stylesXmlPath` + `addDefaultThemeFromXml(_stylerPath)` (:1563-1565) — the Phase-37 seam went live.
- **The 22 shipped themes** (`PowerEditor/installer/themes/*.xml`) copied verbatim to `Resources/themes/` and shipped as a **folder reference** (`project.yml type: folder` — a plain resources entry flattens it; the scan needs the real `themes/` dir).
- **The boot scan** (`AppDelegate bootstrapThemeSwitcher`, re-runnable for the suite): user `themes/` dir first, then the bundle `nppPath/themes/`, per-name dedup via `themeNameExists`, `setThemeDirPath`, the `CreateDirectory`→`mkdir` + `addThemeStylerSavePath(bundlePath → <userPath>/themes/<fn>)` redirect per shipped theme (the read-only bundle replaces the writable Windows install dir); then `drawTabbarColoursFromStylerArray` + `initTabCustomColors` + `initFindDlgStatusMsgCustomColors` (Notepad_plus.cpp:478/547/548) and `prepareFontsFamilies` (CoreText `CTFontManagerCopyAvailableFontFamilyNames` → `NppFontFamilies.mm`, sorted — the Win32 `EnumFontFamiliesEx` callback list).
- **`NppHlsColour` + the shlwapi trio** (`Parameters.h:376-494`) — `nppConvertHue`/`nppColorHLSToRGB`/`nppColorRGBToHLS` verbatim from the ReactOS ordinals on the **0-240 axes**, including the `RGB()` byte-mask wrap; the pre-38 360-scale `HlsToRGB` stand-in in `NppTabBarView.mm` is retired (the Phase-15 pins re-pinned to the Win32 values: `F3F0CB` raw / `E4D945` saturated). `GetRValue`/`GetGValue`/`GetBValue` joined `NppColors.h`.
- **`NppStyleConfigDialog`** (`NppStyleConfigDialog.{h,mm}`, ~1900 lines) — the full `WordStyleDlg`: `doDialog`/`prepare2Cancel`/`display`/`goToCenter` lifecycle; the rc layout (500×246 DLU × 1.5); `WM_INITDIALOG` (theme combo + current-theme match + `Default` fallback, `fontSizeStrs` 17 entries, font list, Save && Close disabled); `loadLangListFromNppParam` + `setStyleListFromLexer` (ext row show/hide, the `WM_SETTEXT`-dirty save/restore) + `setVisualFromStyleList` (colour slots + the `Selected text colour` single-fg gate via `nppSharedSvp()._selectedTextForegroundSingleColor`, font/size/style combos, the keyword block, the `WM_ENABLE` swatch gate via `NppColourPicker.windowEnabled`); the seven Global-override checks; the style-name classifiers (`applicationInfo`/`whichTabColourIndex`/`whichIndividualTabColourId`/`whichFindDlgStatusMsgColourIndex`/`isDocumentMapStyle`); `updateColour/FontName/FontSize/Extension/UserKeywords/FontStyleStatus`; `CPN_COLOURPICKED` (`colourPicked:colour:` → `setColour:forIndex:`/`setFindDlgStatusMsgIndexColor`/`setIndividualTabColor` with the `id5−` offset); `switchToTheme` (the unsaved-theme warning → `writeStyles`, `reloadStylers`, `_restoreInvalid`); `applyCurrentSelectedThemeAndUpdateUI`; `selectThemeByName`; `goToSection` (`"Language:Style"` via `nppTokenizeString` — the `tokenizeString` verbatim port); `apply:` (copy arrays back + `updateScintillasThemeChange:`/`setupColorSampleBitmapsOnMainMenuItems`); Cancel/Save&&Close (`writeStyles` → `updateThemeName` → `setThemeName(!dark && fn=="stylers.xml" ? L"" : fn)` + `writeDarkModeConfig` + `saveConfig_xml`); `addLastThemeEntry`; `syncWithSelFgSingleColorCtrl`; `goToPreferencesSettings` (the full page/ctrl-id map — the jump itself is Phase 43); the `WM_CTLCOLORSTATIC` label tinting (`tintStatic:enabled:`). **Tier drops:** the transparency check+slider (`isTransparentAvailable()` false), the dark-mode follow block, the Preferences jump, localization.
- **Tab-bar live colours** — `+[NppTabBarView setColour:forIndex:]` + `+drawTabbarColoursFromStylerArray` (TabBar.cpp:461) reading the live `WidgetStyle` table (the FFCAB0 "Active tab unfocused indicator" — the C++ static `#FAD296` was always overwritten at boot on Windows) + the `NppTabBarColoursDidChangeNotification` redraw; `individualTabColorAtIndex:` returns nil for `docColorId == -1` (TabBar.cpp:1421).
- **Dispatcher** — `IDM_LANGSTYLE_CONFIG_DLG` (gate `isStylerDocLoaded`, member dialog, create-on-first-use), `IDM_SETTING_IMPORTSTYLETHEMES` (`importStyleThemes`: NSOpenPanel `.xml` multi-pick → copy into `<userPath>/themes/` → `addThemeFromXml` when `!themeNameExists` → `addLastThemeEntry` when the dialog is open), `updateScintillasThemeChange:` (WM_UPDATESCINTILLAS: `defineDocType`+`performGlobalStyles` both views + `drawTabbarColoursFromStylerArray` + `setFinderStyle`), `setupColorSampleBitmapsOnMainMenuItems` (the six Mark-style command groups + the five tab-colour items, saturated swatches).
- **Find status colours** (`FindReplaceDlg.cpp:5689-5715`) — `setStatusbarMessage:status:` tints the strip from `getFindDlgStatusMsgColor(0..3)` (Not found/Message/reached/warning).
- **`NppGUI`** gained `setThemeName`/`getThemeName` (the `stylers.xml`→`""` quirk kept; Tier-2 — the port mutates `_darkmode._advOptions` directly instead of the `g_advOptions` process-global copy) and `writeDarkModeConfig()` — the targeted find-or-create `GUIConfig name="DarkMode"` writer emitting the full reference attribute set (the general config writer does not write DarkMode).

**Lessons this phase:**
1. **The boot scan must run where the scan looks.** xcodegen flattens a plain `buildPhase: resources` folder into the Resources root — the bundle scan found 0 themes until `type: folder` kept `themes/` intact. A folder reference is the correct analogue of the Windows install dir's `themes/`.
2. **`reloadStylers` still merges the model.** Deep Black ships 92 `LexerType`s yet the live table shows 93 after the switch — `getUserStylersFromXmlTree` runs `updateStylesXml` because theme files carry no `modelFileLastModifiedDate` stamp, exactly like on Windows; the theme's own entries win (inverted `Default Style`). The suite assertion follows the math: 92 + 1 merged = 93.
3. **The shlwapi HLS round trip is intentionally lossy.** `Tab color dark mode 1` `807848` → `{34,94,67}` → `807748` — the integer algorithm lands one off on green, and the tab bar paints the HLS-derived value, not the XML literal. The suite pins the ≤1/channel round-trip envelope instead of bit-exactness.
4. **The suite order is load-bearing.** The Phase-37 suite's closing `load()` clears the theme list (PORT SEAM) before Phase-38 runs, so the Phase-38 test replays the (now re-runnable) boot scan before asserting; the same re-run restores the boot state after the temp-dir scenarios.
5. **`EnableWindow` on a control that doesn't exist is a no-op on Windows too.** `IDD_STYLER_DLG` has no OK button, so the reference's `EnableWindow(IDOK, …)` pair ports as documented no-ops; the `WM_ENABLE` gate that *does* matter is the ColourPicker's (3DFACE swatch + blocked popup) — ported as `windowEnabled`.

**Verification:**
- Build: **zero warnings** (`xcodegen generate` re-run: `Resources/themes` folder reference in).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 1221 ✅` (**28 new Phase-38 checks**, baseline 1193→1221: the boot scan replay (22 bundled + user-first + dedup + `theme dir = nppPath/themes/`), the Default entry + `getThemeFromXmlFileName` both separators + the save-path redirects; the HLS trio (`F3F0CB` ↔ `{37,210,150}`, the ±1 round-trip envelope, the L140/S+30 and L146/S+100 tunings); the find-status + font-list seeds; `reloadStylers` (Deep Black 92+1-merge, inverted Default Style, the broken-file host box, restore); the `setThemeName`/`getThemeName` quirk pair; the temp-dir scenarios (Default-only list after the PORT SEAM clear, the `writeStyles` redirect incl. the untouched in-place file, the `DarkMode` config round trip `lightThemeName` → `_themeName` → `0F0F0F` live table + the full attribute set); the dialog smoke test (23-item theme combo, 94-item language combo, 53 styles, `fontSizeStrs` 17, `goToSection`, Cancel with nothing dirty) — plus the three re-pinned Phase-15 tab-colour values).
- Screenshot: `NPP_QA_PHASE38=dlg|theme` — the dialog renders the rc layout (Select theme / Language+Style panels / Colour Style + Font Style groups / Save & Close disabled) and the `Deep Black` switch re-styles the editor live (black bg, white fg, inverted swatches) with the combo showing the new theme. The CrossOver reference's own dialog could not be driven this session (its in-window Win32 menus swallow the AX keystrokes — the Alt+S mnemonic lands in the editor), so the dialog was verified against the `.rc` layout + behavior instead; the reference instance was restored to two empty tabs (`new 1` active) afterwards.
- Disk: the user `themes/` dir stays empty (the boot `mkdir` is the legitimate bootstrap), no suite artifacts in the config dir, the user `stylers.xml` untouched (93 entries); host repo `git status --porcelain` clean; all port instances quit after verification.

**Decisions locked:** the reference has **no "Style System" menu and no dialog Save-As/Remove/Export** — theme switching is the dialog's `Select theme:` combo and the only theme menu item is Settings > "Import style theme(s)..."; `ThemeSwitcher::loadThemeListFromXml` is a dead declaration (not ported); the Preferences jump (`goToPreferencesSettings` + `NPPM_INTERNAL_LAUNCHPREFERENCES`) lands with Phase 43 (the link visibility is already verbatim); the Document-map focus/frost colour sync (`ViewZoneDlg::setColour`) = Phase 50; the dark-mode `windowsMode` follow + `doChangePanel` = the Tier-3 dark-mode chapter (Phase 55); the autocomplete/docking-panel recolouring inside WM_UPDATESCINTILLAS rides their own phases.

**Known gaps (by design):** the Preferences jump = Phase 43; Document map colours = Phase 50; dark-mode theme follow (`enableWindowsMode`) + the dark `drawStatusBarItem` branch = Phase 55; the UDL style-name feed in the dialog's style list = Phase 39; `_pXmlExternalLexerDoc` styles = plugins phase.

## Phase 39 — User Defined Language dialog + UDL engine: the full `UserDefineDialog` + `userDefineLang.xml` chapter ✅ (2026-11-26)

**Goal:** port the UDL chapter end to end: `UserLangContainer` (`Parameters.h:1031-1130`), `GlobalMappers` (`UserDefineDialog.h:42-243`), the load chapter *inline in `NppParameters::load()`* (`Parameters.cpp:1568-1630` — `userDefineLang.xml` + `userDefineLangs/*.xml`), `addUserDefineLangsFromXmlTree` (`:2896-2907`), the `<Settings>`/`<KeywordLists>`/`<Styles>` feeds (`:5143-5275`), `getUserDefinedLangNameFromExt` (`:2020-2054`), the create/remove/import/export chapters (`:5110-5142`, `:4416-4455`), the write chapters (`writeDefaultUDL` `:4621-4678`, `writeNonDefaultUDL` `:4679-4715`, `writeNeed2SaveUDL` `:4716`, `setUdlXmlDirtyFrom*`/`removeIndexFromXmlUdls` `:9206-9261`), the `UserDefineDlg` GUIConfig read (`:6373`) + write (`writeGUIParams` `:7761`), the whole `UserDefineDialog` cluster (2,119 cpp + 295 rc: the 490×470 main dialog, the 4×466×415 pages, the 324×305 Styler popup), the Language-menu plumbing (`Notepad_plus.cpp:667-675` boot add, `NppBigSwitch.cpp:427-481` the `IDM_LANG_USER` range, `NppCommands.cpp:1995-2062` the dialog toggle), the dock/undock (`Notepad_plus.cpp:836-860`), the transparency chapter, and the lexer application (`ScintillaEditView::setUserLexer` `:1099-1216` + the `styleChange` UDL branch `:2324-2332`) on the vendored `lexilla/lexers/LexUser.cxx`.

**What was built:**
- **Engine (`NppCore`)** — `UserLangContainer` (the 24-styler array, the 20-entry `_keywordLists`, the prefix flags, `_isDarkModeTheme`, `getUdlVersion`) + the `GlobalMappers` tables (keyword/style id↔name maps, `nestingMapper`, `dialogMapper`, `setLexerMapper`) hosted in `Parameters.h` (`:605-860`) — **PORT SEAM:** the reference declares them in `UserDefineDialog.h`, the port hoists them so the C++ engine and the ObjC dialog share one home (ObjC classes cannot be C++ friends, so the container members are public); `UserDefineResource.h` (293 lines) carries the `.rc` control ids verbatim. `loadUserDefineLangs()` (`Parameters.cpp:3475`) is the reference's inline chapter factored out — paths recomputed from the live `_userPath` (`:1570-1572`), `getFilesInFolder` → the ✅28 enumerator — with the **PORT SEAM teardown** at the top (see lesson 1); then `addUserDefineLangsFromXmlTree`, the three feed chapters and the 24-styler completion (`:5260-5275`), the ext matcher returning **`nullptr`** on no match (the reference's contract — `Buffer.cpp:327` guards it), the add/remove/import/export/write chapters verbatim (incl. `removeIndexFromXmlUdls`'s index-range walk and `writeDefaultUDL`'s `deleteAll`→`unlink` branch), and `writeUserDefineDlgConfig` (`position="docked|undocked"` + `show|hide`).
- **`NppUserDefineDialog.{h,mm}` (2,085 lines)** — the float window (`IDD_GLOBAL_USERDEFINE_DLG` 490×470 DLU × kDLU 1.5 = 735 pt wide) with the rc's top block (language combo, Create new/Save as/Import.../Export.../Remove, Ignore case, the transparency check+slider, Dock/Undock, OK/Cancel) and the 4 `NSTabView` pages (Folder & Default / Keywords / Comment & Symbol / Operators & Delimiters — each 466×415 DLU of rc boxes via `setBoxType:NSBoxPrimary`); the full `run_dlgProc` chapter — `WM_INITDIALOG` (`reloadLangCombo` + `CB_SETCURSEL 0` + `enableLangAndControlsBy(0)`), the `_pCurrentUserLang` seed (24 stylers in the ctor's id order, `:903-929`), every `EN_CHANGE`/`CB_`/`BN_` handler writing through to the live container + `udlStructuralChange`, rename/create/remove/import/export with the reference's message boxes and the `WM_REMOVE/RENAME_USERLANG` buffer sweeps, `changeStyle` (`:948-994` + the `:1073-1076` reload/select-0/enable-0 tail), and the `NppUdlStylerDialog` popup (`IDD_STYLER_POPUP_DLG` 324×305: font-option checks, the two `NppColourPicker` swatches with their Transparent gates, the 23-cell nesting grid with the rc's enablement gates, the `CPN_COLOURPICKED` ≡ `BN_CLICKED` shared branch, cancel/close restoring `_initialStyle`).
- **Docking (Tier-3)** — the Dock/Undock button + `WM_DOCK/UNDOCK_USERDEFINE_DLG` map to the live `NppDockingManager` **right** container through `NppDockablePanel` (`panelUMask` = `DWS_DF_CONT_RIGHT`, title "User Defined Language") — the reference's `SetWindowPos`-reparent into the `SplitterContainer`'s `RIGHT_FIX` half has no Win32 counterpart here; its `WS_VSCROLL` self-scrolling of the docked dialog is dropped (the container sizes the panel). The undock rehost also clears the container's `hidden` flag (lesson 3).
- **Transparency (Tier-2)** — `isTransparentAvailable()` is true on macOS, the check + 20-200 slider (default 150) drive `NSWindow.alphaValue = percent/100`, visible only while undocked (the reference hides it when docked).
- **Language-menu plumbing (Tier-4, no `HMENU`)** — `udlMenuAddAllEntries` (boot, `MF_BYPOSITION` at `count-1`, tags `IDM_LANG_USER+i+1`), `udlMenuInsertNamed:beforeTag:withTag:` / `udlMenuRenameItemWithTag:toName:` / `udlMenuRemoveItemWithTag:` mutating the cached live Language menu with `MF_BYCOMMAND` semantics (missing tag = silent no-op, exactly like `InsertMenu`/`ModifyMenu`/`RemoveMenu`), the `IDM_LANG_USER < cmd < IDM_LANG_USER_LIMIT` range dispatch → `getCurrentBuffer()->setLangType(L_USER, menuTitle)`, the `udlLanguageRenamedFrom:toName:`/`udlLanguageRemoved:` buffer sweeps, and the `checkMenuItem(IDM_LANG_USER_DLG, !isUDDlgVisible)` **verbatim quirk** (checked when hidden) via the stored `_udDlgMenuChecked` + `validateMenuItem:`. Boot order is the reference's: `udlMenuAddAllEntries` (`:668`) before `initRecentFileList` (`:680`), `restoreUserDefineDlgFromConfig` right after the docking manager is attached.
- **Persistence (Tier-2 immediate)** — the reference writes the `UserDefineDlg` GUIConfig at exit; the port's dispatcher recomputes `(dock ? UDD_DOCKED : 0) | (visible ? UDD_SHOW : 0)` + `writeUserDefineDlgConfig()` + `saveConfig_xml()` on every show/hide/dock/undock/close, and `udlStructuralChange` = `writeNeed2SaveUDL()` + the status write; `restoreUserDefineDlgFromConfig` re-opens a docked+shown dialog at boot (`Notepad_plus.cpp:836-860`).
- **Lexer application** — `setUserLexerName:` (`NppEditorView.mm:3009`) ports `ScintillaEditView::setUserLexer` verbatim (the global flags, the `userDefine.prefixKeywords0` + `itoa(name+25)` name trick, the `setLexerMapper` lists, the quote-strip loop for the rest, `forcePureLC`/`decimalSeparator`, the pointer-numeric `udlName`/`currentBufferID` ids, the per-style nesting props + `setStyle`), the `(null, dialog preview)` fallback going through `+[NppUserDefineDialog currentContainer]`; the `styleChange` UDL branch (`:2324-2332`) and the `setCurrentDefaultFg/BgColor` seed from `STYLE_DEFAULT` (live-refreshed by `updateScintillasThemeChange:`) joined it, all on the **byte-identical vendored `LexUser.cxx`** (2,337 lines, `LexerModule lmUserDefine(SCLEX_USER, …, "user", …)`).

**Lessons this phase:**
1. **`load()` re-runnability needs a chapter teardown.** The first suite runs ended with 4 UDLs after a write round trip: the reference's chapter runs exactly once per process and never resets `_userLangArray`/`_pXmlUserLangsDoc`/`_pXmlUserLangDoc`, so the port's second `load()` appended a second generation (and leaked the folder documents). `loadUserDefineLangs()` now tears the chapter down first — containers, the state list with its owned folder docs (the default doc excluded, it is owned separately), the default document — and the `~NppParameters` pairs stay consistent because they only ever see the current generation.
2. **The `<Styles>` completion breaks the index↔id assumption.** `feedUserStyles` reads the XML's `WordsStyle` rows first, then `addStyler(i, styleNameMapper[i])` completes the missing ids (`:5260-5275`) — so the vector index is *not* the styleID and `getStyler(i)` is wrong for the completion tail; the reference's own `findByID` is the correct lookup, and the fixture rows must be `<WordsStyle>` (the feed iterates that tag only, not `<Style>`).
3. **A docked panel's hidden flag outlives the dock.** `showDockablePanel(visible:NO)` hides the panel view; undock rehosted it into the float window but left it hidden — the window looked right (title, 735×737, 15 subviews, `contentView == _contentView`) yet painted nothing. Re-assigning the content view is not enough; `_contentView.hidden = NO` is the missing half of the reference's `WM_SIZE`-driven re-display.
4. **Wine in-window menus swallow AX input.** The CrossOver reference exposes only `Apple/Notepad++/Edit/Window` in the Mac menu bar — the Win32 menu bar is drawn inside the window and `Alt+A` lands in the editor buffer, and the wine window exposes no usable AX children, so the reference's UDL dialog could not be driven this session (verified against the `.rc` + behavior instead, as in Phase 38).
5. **The QA harness must wait for the act, not for a window.** The first `docked` shot captured the plain main window: the act hook fires 0.7 s *after* the ~10 s suite, so a title poll matches the boot window and shoots the pre-act state. The docked capture now waits for the `p39-qa` log line before raising + shooting.

**Verification:**
- Build: **zero errors / zero warnings**.
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 1255 ✅` (**34 new Phase-39 checks**, baseline 1221→1255: the load chapter (folder path, container consistency, the 2-entry feed + order, the `<Settings>`/`<KeywordLists>`/`<Styles>` feeds incl. the 24-completion + `_isUnset`, the `darkModeTheme="yes"`/`udlVersion` attributes), `getUserDefinedLangNameFromExt` (space-separated ext match, the dark-only fallback row, `nullptr` for unknown/empty), `addUserLangToEnd`/`removeUserLang`/`exportUDLToFile`/`importUDLFromFile`, the `writeDefaultUDL` round trip (the rewritten `userDefineLang.xml` re-feeds identically), the `UserDefineDlg` GUIConfig find/create + the `status=3` → docked+shown round trip, the dialog smoke test (window build + combo contents + the 24-styler `_pCurrentUserLang` seed + `enableLangAndControlsBy`/`updateDlg` over both the engine entry and the generic one + `closeUserDlg`), the menu primitives (insert before the last item / rename / remove back to baseline), **the LexUser install (`SCI_GETLEXER == SCLEX_USER` and `styleAt("alpha")`/`styleAt("beta")` == `SCE_USER_STYLE_KEYWORD1`)**, the `WM_RENAME/REMOVE_USERLANG` buffer sweeps, the `IDM_LANG_USER_DLG` toggle + the checked-when-hidden quirk, the dock → hide → undock round trip and the real-dir reload restore).
- Screenshot: `NPP_QA_PHASE39=dlg|keywords|comment|symbols|styler|docked` (`qa/phase39-udl/`) — the float window (735×737 pt = 490×470 DLU × 1.5) renders the rc's top block and all four pages (8 keyword groups with Prefix mode, the comment-position radios + Comment/Comment line/Number style + Decimal separator, the Operators style + 8 Delimiter Open/Forceat/Close boxes), the Styler popup (486 pt = 324 DLU) shows Font options / Foreground-Background (Transparent gates) / the nesting grid / OK-Cancel, and `docked` shows the panel in the main window's right container with the editor re-flowed to the left. The CrossOver reference's own dialog could not be driven (lesson 4), so parity rests on the `.rc` metrics + the suite.
- Disk: no `userDefineLang.xml` and an empty `userDefineLangs/` in the user's config dir (suite + QA write only into temp trees), the live `config.xml` carries no `UserDefineDlg` row (the SIGKILLed QA instances never reach a write), the user's pre-existing `session-*.xml` snapshots untouched, `backup/` empty; host repo `git status --porcelain` clean; all port instances quit after verification.

**Decisions locked:** the UDL dialog is created lazily on first open (Tier-2 — the reference creates it at boot and fills the combo at `WM_INITDIALOG`; the port's combo refresh points match the reference's exactly: creation, `changeStyle`, import); `WM_DOCK/UNDOCK/REMOVE/RENAME_USERLANG` + `NPPM_INTERNAL_GETMENU` become direct dispatcher calls (no windowing message); `getUserDefinedLangNameFromExt` keeps the `nullptr` return contract (callers guard); the `checkMenuItem(IDM_LANG_USER_DLG, !visible)` inversion is kept verbatim; the transparency slider's 20-200 range and the docked `WS_VSCROLL` are Tier notes, not gaps.

**Known gaps (by design):** the docked `WS_VSCROLL` self-scroll (Tier-3 — the docking container sizes the panel); the dialog's `NativeLangSpeaker` localization = Phase 58; dark-mode tinting of the dialog + the Styler popup = Phase 55; the plugin-facing `NPPM_LOADUSERDEFINE_LANG`/`NPPM_GETUSERDEFINEDLANGNAME` API = the plugins phase; the UDL entries in the Language drop-list menu variant ride the ✅21 drop-list branch.

## Phase 40 — Autocompletion (words + API files) + auto-insert pairs: the full `AutoCompletion` chapter ✅ (2026-11-26)

**Goal:** port `ScintillaComponent/AutoCompletion.cpp` (1,332 lines) end to end so the three completion sources, the auto-insert matched pairs and the calltip plumbing behave exactly like Windows: `showAutoComplete` (`:308-457`), `getWordArray` (`:288-305`), `showWordComplete`/`showApiComplete`/`showApiAndWordComplete`/`showFunctionComplete` (`:459-532`, `:678-693`), the path completion (`:534-676`), `getCloseTag` (`:695-766`), `insertMatchedChars` + the `MatchedCharInserted` bookkeeping (`:768-1044`), `update` (`:1047-1084`), `callTipClick` (`:1086-1099`), `setLanguage` + `getApiFileName` (`:1101-1260`), the colour statics + `setColour`/`drawAutocomplete` (`:1262-1332`) and the four list glyphs (`:46-273`); plus the `Notepad_plus`-side wiring — the `_autoCompleteMain`/`_autoCompleteSub` pair (`Notepad_plus.h:400-401`), the `SCN_CHARADDED`/`SCN_UPDATEUI`/`SCN_CALLTIPCLICK`/`SCN_AUTOCSELECTION` routes (`NppNotification.cpp:205-227`, `:508`, `:625-660`), the `BufferChangeLanguage` fan-out (`Notepad_plus.cpp:6990-7040`), the six Edit commands (`:6726-6776`), `drawAutocompleteColoursFromTheme` (`:6748-6779` + the boot seed `:478-494`) — and the two config chapters (`Parameters.cpp:6787-6825` read / `:7998-8031` write) with `MatchedPairConf` (`Parameters.h:646-662`).

**What was built:**
- **Engine (`NppCore/src/NppAutoCompletion.cpp`, 1,461 lines + `NppAutoCompletion.h`)** — the whole class verbatim on the abstract `ScintillaEditView` seam: `showAutoComplete` (the `autocFunc` early-out, the `_autocStatus`/`_autocInsertSelectedUseENTER|UseTAB` action maps, `SCI_AUTOCSHOW` + `AutoCSetSeparator('\n')` + `AutoCSetIgnoreCase`/`CaseInsensitiveBehaviour`/`DropRestOfWord`/`MaxHeight`, the `_autocBrief` type-column drop, the single-match `AutoCChoose`); `getWordArray` (the regex-free `searchInTarget` word walk + the case-folded lexicographic order); `showWordComplete` (the `_autocIgnoreNumbers` digit gate, the 256-byte word cap, the single-match auto-insert through the type-aware `SCI_ADDTEXT`); `showApiComplete`/`showApiAndWordComplete`/`showFunctionComplete`; the path chapter (`:534-676` — **Tier-2 POSIX**: the reference anchors a path on a Windows drive letter and walks `\` components with `FindFirstFile`, the port anchors on `/…`, `~/…`, `./`/`../` and walks `/` through `opendir`/`readdir` + `stat`, keeping the ≤`PATH_MAX` pre-caret window, the raw-path/`pathToMatch` split, the missing-file → parent-directory rule, the 2000-entry cap, the `.`/`..` skip, the trailing slash on directories and the `allowed-before-path-start` set verbatim); `getCloseTag` (the HTML scripting-style guard, the W3C void-element list, the attribute/value scan, the `tolower` of the tag); `insertMatchedChars` (the non-ASCII early-out, the user-defined-pair-first rule, the twin insert + caret stays, the swallow-on-type, the quote blank-surroundings gate, the `search`/`add`/`removeInvalidElements` bookkeeping); `update` (the empty-character early-out, `isStartWord`, the `_autocFromLen` threshold, the `autoc_word`/`autoc_both` dispatch); `callTipClick` (the `direction` 1/2 arrows); `setLanguage` (the same-language short-circuit, the `_keyWords`/`_keyWordArray` build from `<api>.xml`, the four `SCI_REGISTERIMAGE` glyph registrations, the calltip `_start`/`_stop`/`_param`/`_terminal`/`_ignoreCase`/`_additionalWordChar` config); `getApiFileName` (`L_TEXT` → `normal`, `L_JS_EMBEDDED` → `javascript`, …); the seven colour statics with the reference defaults + `setColour` + `drawAutocomplete` (the `SC_ELEMENT_LIST`/`ListBack`/`ListSelected`/`ListSelectedBack` quartet with `|0xFF000000`); and the four XPM image blocks (FUNC + BOX, light and dark) copied **byte-for-byte** — the vendored Cocoa list box parses the same XPM text, so the glyphs are pixel-identical. The dark pair stays gated behind `isThemeDark()` → `false` (Phase 55).
- **`NppFunctionCallTip.h` (the Phase-42 seam)** — the complete calltip data surface `AutoCompletion` touches (`setLanguageXML`, `updateCalltip`, `isVisible`, `showFunctionDescription`, prev/next, the six config members) with the calltip bodies stubbed (`updateCalltip` → false, `isVisible` → false, prev/next no-ops), so the engine above is byte-for-byte the reference and Phase 42 only fills in the 470-line body. `callTipClick` and the `SCN_CALLTIPCLICK` route are already live.
- **View seam (`NppScintillaEditView.h`)** — the members the engine needs: `getText` (`:2717-2724`), `getGenericText` in both the `char*` and `wchar_t*` flavours (`:2747-2780`), `getWordToCurrentPos` (`ScintillaEditView.h:348-354`), `searchInTarget` (both overloads, `:2899-2905`), `replaceTarget`/`replaceTargetRegExMode` (`:2941-2970`), `setElementColour` (`|0xFF000000`), `showAutoCompletion` (`:2975-2979` — `SCI_AUTOCSHOW` + the `setDarkAutoCompletion()` Tier-3 seam for Phase 55). All Tier-2 UTF-8 (the document is always `SC_CP_UTF8`), and the documented COLORREF `0x00BBGGRR` wire format makes the colour calls verbatim on macOS.
- **Config (`Parameters.{h,cpp}`)** — `MatchedPairConf` verbatim (the five flags, `_matchedPairs`, `isMatchedPairOpenChar`/`isMatchedPairCloseChar`/`isUserDefinedPairOpenChar`/`isUserDefinedPairCloseChar`) + the seven `NppGUI` autocompletion fields with the factory defaults (`autoc_both`, `triggerFromNbChar` 1, ignore-numbers/ENTER/TAB/funcParams on, brief off); the `auto-completion` (`:6787-6804`) and `auto-insert` (`:6805-6825`) feeds incl. the `getRangeDefaultAttribute`/`getRangeClampAttribute` gates and the `<UserDefinePair open="60" close="62">` code-point pairs (0-127 gate, a failed pair is dropped as a pair); and the Tier-2 targeted writers `writeAutoCompleteConfig()`/`writeAutoInsertConfig()` (`:7998-8011`/`:8013-8031` — the pair children dropped and rebuilt from the live conf) with the mutators landing in the Preferences phases (51-53).
- **App layer (`NppCommandDispatcher (AutoCompletion)`)** — `_autoCompMain`/`_autoCompSub` as `std::unique_ptr<AutoCompletion>` built lazily over each view's `nppEngine`, with `autoCompletionForMainView:`/`autoCompletionForActiveView` mirroring `isFromPrimary`; the `autoCompletionCharAdded:inView:` gate (`allowAutoCompletion()` for the completion call, `insertMatchedChars` **always** — `NppNotification.cpp:205-227`), `autoCompletionUpdateUIInView:`, `autoCompletionCallTipClickInView:direction:`, `autoCompletionSelectionInView:` (the `completionMethod`) and `autoCompletionSetLanguage:inMainView:`; the six Edit commands (`IDM_EDIT_AUTOCOMPLETE`, `..._CURRENTFILE`, `..._PATH`, `IDM_EDIT_FUNCCALLTIP`, `..._PREVIOUS`, `..._NEXT`) — the reference gates none of them, so they are always enabled; the `drawAutocompleteColoursFromTheme` pair (the no-arg call-site block reading the live `WidgetStyle`, + the `:bgColor:` half verbatim incl. the `-20`/`+20` darker/lighter arithmetic and the white-bg early `return`), with `GetSysColor(COLOR_WINDOW/COLOR_HIGHLIGHT/COLOR_WINDOWTEXT/COLOR_HIGHLIGHTTEXT)` → `NppAutoCompSysColor(NSColor.textBackgroundColor/selectedContentBackgroundColor/textColor/selectedTextColor)`; and the boot + `updateScintillasThemeChange:` colour hooks (`Notepad_plus.cpp:478-494` + `WM_UPDATESCINTILLAS`).
- **Notification bridge** — `SCN_CHARADDED` (payload gained `ch`), `SCN_UPDATEUI`, `SCN_CALLTIPCLICK` (`direction`) and `SCN_AUTOCSELECTION` (`completionMethod`) forwarded from `editorScintillaNotification:`; `NppViewManager.autoCompletionLangHook` + the `notifyBufferActivated` refresh, and `NppAppBufferHost`'s `BufferChangeLanguage`, replay the reference's `setLangType` → `autoCompletion.setLanguage` fan-out.
- **API files** — `Resources/autoCompletion/` (34 `.xml`, byte-identical to `PowerEditor/installer/APIs/`) shipped as a `type: folder` reference (the `themes/` precedent — a plain resources entry flattens the tree); `setLanguage` reads `<nppPath>/autoCompletion/<getApiFileName()>.xml` with `_nppPath` = the bundle Resources.

**Lessons this phase:**
1. **`SCI_GETTEXT` writes a NUL *past* the requested length.** The suite's document-window helper kept the terminator in the returned string, so every path/word-window assertion was one byte long until the read was trimmed; the engine's own reads go through the view seam (`getText`/`getGenericText`), which keeps the reference's contract of never returning the terminator.
2. **Element colours come back sign-extended.** `SCI_GETELEMENTCOLOUR` returns the stored `int` (`0xFF……` → negative) inside a 64-bit `sptr_t`, so the colour assertions must compare `(uint32_t)` on both sides — the wire format is COLORREF `0x00BBGGRR` on every platform (documented in `NppColors.h`).
3. **The reference's colour function and its call site are two different halves.** `drawAutocompleteColoursFromTheme(fg,bg)` `return`s inside the white-background branch *before* the arithmetic, while the call site then runs `AutoCompletion::drawAutocomplete` on both views anyway — so the port splits the same pair of steps (statics-only method + the call-site block). A test that mutates the statics and reads the element slots must run `drawAutocomplete` itself, exactly like the call site does.
4. **`update(0)` from `SCN_UPDATEUI` is inert** — the engine's first line early-returns on a 0 character. The route is wired anyway for parity and pinned by a test, so a future change in the reference is visible immediately.
5. **A re-runnable `load()` needs the chapter cleared** (the ✅37/38/39 precedent): the reference feeds `auto-insert` exactly once per process into a fresh `NppGUI`, so the port drops `_matchedPairs` on chapter entry — without it a second load accumulated duplicate user pairs and the round-trip test failed.
6. **An unfiltered path list is correct.** `showPathCompletion` lists *every* entry of `pathToMatch` (`*.*` on Windows) and hands Scintilla `lenEntered = rawPath.length()`; the narrowing happens on the characters the user types next (`AutoComplete::Char`), not at show time — so `/etc/pa` legitimately opens with the whole `/etc` listing, exactly like `C:\Wind` on Windows.

**Verification:**
- Build: **zero errors / zero warnings** (`xcodegen generate` re-run with the `Resources/autoCompletion` folder reference).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 1302 ✅` (**47 new Phase-40 checks**, baseline 1255→1302, in 14 sections): the factory defaults; the instance pair + the `isFromPrimary` resolution; the `auto-completion` chapter round trip (`autoCAction=2`, `triggerFromNbChar=4`, the bool set); the `auto-insert` chapter round trip (flags + the two `<UserDefinePair>` children); the four `MatchedPairConf` predicates; the `SCN_CHARADDED` gate (a fresh conf keeps it closed, `allowAutoCompletion` opens it); the matched-pair engine (twin insert, the typed `)` swallow + jump, the quote twin on blank surroundings + the jump-over, the user-defined pair winning, `<`→`>` and `>` at `L_XML` producing the close tag, HTML void elements never closing); the `getCloseTag` guards; the API feed (`python.xml` via `setLanguage`, `L_TEXT` staying off because no `normal.xml` ships, `setLangType` driving the view's instance through the `BufferChangeLanguage` hook); the word scan + the single-match auto-insert + the digit gate; the `update()` driver (`update(0)`, the `triggerFromNbChar` threshold, the `autoc_none` no-list case); the path completion (positive `/etc` listing + the negative "not a path" case); the six commands and their always-enabled state; the colour slots (the slot `|0xFF000000` write, the `-20`/`+20` darker/lighter math, the full restore to the live theme) — plus the saved-state/restore tail.
- Screenshot: `NPP_QA_PHASE40=auto|api|words|path` (`qa/phase40-autocomplete/`) — `auto` shows the typed-word list on `pri` in Python (factory `autoc_both` + trigger from 1 char), `api` shows the API list from `python.xml` with the **FUNC glyph on `pop`/`popitem`/`pow` and the BOX glyph on the selected `print`** (the registered XPMs render through the vendored Cocoa list box), `words` shows the current-file word list from `IDM_EDIT_AUTOCOMPLETE_CURRENTFILE`, and `path` shows the `/etc` listing for `/etc/pa` with directories carrying the trailing slash. As in Phases 38-39 the CrossOver reference could not be driven by AX (its Win32 menu bar is drawn inside the window and `Alt+A` lands in the buffer), so parity rests on the verbatim engine, the suite and the menu/command wiring.
- Disk: the live `config.xml` carries both chapters at the factory values (`autoCAction="3" triggerFromNbChar="1" autoCIgnoreNumbers="yes" insertSelectedItemUseENTER="yes" insertSelectedItemUseTAB="yes" autoCBrief="no" funcParams="yes"` and `auto-insert` all-`no` with no stale `<UserDefinePair>` children) — the suite's mutated values are restored; the SIGKILLed QA instances wrote nothing (they run against a redirected temp config tree); the legacy nested `<GUIConfigs>` block of the seeded config stays untouched (the port's chapters live at the `<NotepadPlus>` root like every other ported GUIConfig chapter — the reference's `<GUIConfigs>` rebuild is the Phase-43 GUIParameters family); reference repo `git status --porcelain` clean; all port instances quit after verification.

**Decisions locked:** `AutoCompletion` lives in `NppCore` over the abstract view seam (no AppKit in the engine) with the two instances owned by the dispatcher, mirroring `Notepad_plus.h:400-401`; `FunctionCallTip` is a data-surface seam with stubbed bodies (Phase 42) so the engine stays verbatim; the six autocompletion/calltip commands have **no enablement gate** (the reference has none) and are always enabled; `maintainIndentation()` + the `MaintainIndent` chapter are **not** part of this phase (auto-indentation is its own feature — documented seam at the exact `charAdded` call site) and the macro-recorder guard stays false until Phase 43; the path completion is the documented Tier-2 POSIX mapping (drive letter + `FindFirstFile` → POSIX anchor + `opendir`); `L_TEXT` has no API file on either platform (the installer ships no `normal.xml`); the dark FUNC/BOX images + `setDarkAutoCompletion()` ride Phase 55; the reference's `update(0)`-from-`SCN_UPDATEUI` quirk is kept.

**Known gaps (by design):** the real calltip UI (the parameter calltip window, `updateCalltip`/`isVisible`/prev-next highlighting) = Phase 42 — the click route and the API `KeywordDesc` parsing are already live; the Preferences "Auto-completion"/"Insert" mutators (the `_autocBrief`/`funcParams`/pair-editor UI) = Phases 51-53; dark-mode list colours + the dark glyph set + `setDarkAutoCompletion()` = Phase 55; the macro-recorder guard in the `charAdded` handler = Phase 43; the `MaintainIndent` auto-indent chapter = its own feature phase; the list/calltip strings' `NativeLangSpeaker` localization = Phase 58.

## Phase 41 — Function List panel (parser, tree, jump-to): the full `FunctionList` chapter ✅ (2026-11-27)

**Goal:** port `WinControls/FunctionList/functionParser.cpp` (746 lines), `WinControls/FunctionList/functionListPanel.cpp` (1,025) and the tree behaviour `WinControls/TreeView/TreeView.cpp` (858) actually uses, so the panel parses, displays, filters, sorts, remembers, jumps and exports exactly like Windows: `FunctionParsersManager::init` (`:24-37`), `getZonePaserParameters` (`:40-100`), `getUnitPaserParameters` (`:102-143`), `loadFuncListFromXmlTree` (`:145-246`), `getOverrideMapFromXmlTree` (`:248-300`), `getParser` (`:302-377`), `FunctionParser::funcParse` (`:379-460`), `parseSubLevel` (`:462-498`), `parse` (`:500-513`), `FunctionZoneParser::getBodyClosePos` (`:515-576`), `classParse` (`:578-627`), `getCommentZones`/`isInZones`/`getInvertZones` (`:629-696`), the three parser `parse` bodies (`:698-745`); `FunctionListPanel::serialize` (`:200-271`), `addInStateArray`/`getFromStateArray` (`:115-147`), `addEntry` (`:81-108`), `reload` (`:273-372`), `markEntry`/`findMarkEntry` (`:400-461`), `openSelection` (`:506-531`), `sortOrUnsort` (`:149-185`), `searchFuncAndSwitchView` (`:608-647`), `shouldSort`/`setSort` (`:694-712`), `initPreferencesMenu`/`showPreferencesMenu` (`:374-398`), `setTVImageList` (`:714-732`), `notified` (`:596-605`), the `WM_CTLCOLOREDIT` palette (`:738-790`), `WM_INITDIALOG` (`:792-913`), `WM_COMMAND` (`:942-989`) and `WM_SIZE` (`:999-1019`); the `TreeView` members the panel drives (`addItem` `:220-242`, `removeAllItems` `:258-268`, `searchSubItemByName` `:291-318`, `getImageIds` `:381-407`, `selectItem` `:63-65`, `expand`/`fold`/`toggleExpandCollapse` `:79-100`, `searchLeafAndBuildTree` + `searchLeafRecusivelyAndBuildTree` `:727-733`/`:735-772`, `sort`/`customSorting` with `categorySortFunc` `:834-858`/`:187-198`, `retrieveFoldingStateTo`/`restoreFoldingStateFrom` `:775-832`, `init` `:37-69`); and the `Notepad_plus` side — `launchFunctionList` (`Notepad_plus.cpp:7976-8020`), the two View commands (`NppCommands.cpp:1271-1303`), the three reload guards (`:6998-7001`, `:7077-7081`, `NppIO.cpp:843-846`), `SCN_UPDATEUI` → `markEntry` (`NppNotification.cpp:504-505`), `NPPM_INTERNAL_EXPORTFUNCLISTANDQUIT` (`NppBigSwitch.cpp:787-797`), `NPPM_INTERNAL_REFRESHDARKMODE` (`:2638-2643`) — plus the `multiInst` (`Parameters.cpp:6950-6967` read / `:8127-8142` write) and `MISC` (`:7005-7030` / `:8144-8167`) GUIConfig chapters and the 48 shipped rule files.

**What was built:**
- **Parser engine (`NppCore/src/NppFunctionParser.cpp`, 746 lines + `NppFunctionParser.h` 179)** — `FunctionParsersManager`/`FunctionParser`/`FunctionZoneParser`/`FunctionUnitParser`/`FunctionMixParser` verbatim on the abstract `ScintillaEditView` seam: the `<Rule>`/`<Zone>`/`<Unit>`/`<Mix>` feeds (incl. `start`/`end`/`method`/`ignorecase`/`comment`/`disableFunction` attributes and the `<OverLoadMap>` per-language start/end pairs), the `getParser` resolution order (the language override map → the association → the UDL index), `funcParse` (the `start`/`end` scan, the comment-zone skip through `getCommentZones`/`isInZones`/`getInvertZones`, the `parseSubLevel` recursion that turns a class body into its method list, the `foundInfo` emission with the `_data`/`_data2`/`_pos` triple), `getBodyClosePos` (the brace-balance walk with the string/comment gates) and `classParse` (the `class`/`struct` prefix hunt + the `classStructName` hand-off). The `foundInfo` struct keeps the reference's fixed 1024-byte `std::string(1024, '\0')` buffers (`:420`, `:495`) — see lesson 1.
- **Rule files** — `Resources/functionList/` (48 `.xml`, byte-identical to `PowerEditor/installer/functionList/`) shipped as a `type: folder` reference (the `autoCompletion/` precedent); `initParser` points `_userPath/functionList` (the user override dir, empty on a fresh install) at the manager with `_nppPath/functionList` as the installed fallback, and the reference's `CopyFile` seeding of the user directory is Tier-3-skipped (it copies a *directory* and fails on Windows too — the manager's own fallback is the real mechanism).
- **Panel (`Sources/App/NppFunctionListPanel.{h,mm}`, 220 + 1,762 lines)** — `NppFunctionListPanel : NSPanel <NppDockablePanelInterface>` mirroring `FunctionListPanel : DockingDlgInterface`, and the two `SysTreeView32` controls (`_treeView`, `_treeViewSearchResult`) as two `NppFlOutlineView`s over **one** `NppFuncListTreeNode` model (`displayName`/`imageIndex`/`lParamStr`/`children`/`isExpanded`), with `_pTreeView` = the visible one, exactly like the reference's pointer swap. `IDD_FUNCLIST_PANEL`'s client area is rebuilt from the code's own numbers (`:799-801` edit 100×20 + the 105pt separator, `:813` 16pt icons, `:1003`/`:1008`/`:1012` the 4pt band→tree gap, `TreeView.cpp:47-58` the 16+1+1 row height and the 19px indent), the toolbar band carries the three flat buttons (`BTNS_CHECK` sort → `NSButton.state`, reload, prefs) and the search field, and `WM_SIZE` (`:999-1019`) is the `layoutPanelContent:` re-stack. Ported behaviour: `reload` (the folding-state capture, `addInStateArray`, `removeAllEntries`, the field reset + `setSort(NO)`, the `_foundFuncInfos` reparse, the root row at `INDEX_ROOT` with the `-1` → full-path `lParam` swap, the `getFromStateArray` replay of the remembered search/sort/folding, the first-parse expand), `addEntry` (the per-name node + the `TVI_LAST` leaf with the position string), `sortOrUnsort` (`TreeView::sort` label order vs `customSorting`/`categorySortFunc` position order — both levels), `searchFuncAndSwitchView` (the empty-field switch back, the aux-tree rebuild with the `-1` root, `searchLeafAndBuildTree`'s case-insensitive substring filter, the tree swap, the sorting replay), `markEntry`/`findMarkEntry` (the deepest-first caret walk with the two reference quirks kept: the item read through `_treeViewSearchResult` and the `_findLine` range that only ever moves below `-1`), `openSelection` (jump + centre + the "no function above the caret" decline), the per-file folding-state table (`retrieveFoldingStateTo`/`restoreFoldingStateFrom`), the `WM_CTLCOLOREDIT` not-found palette, the preferences popup (`FL_PREFERENCES_INITIALSORT_ID` → `NppAppDefaults._shouldSortFunctionList` + `writeMiscConfig`), the `DMN_SWITCHIN` reload / `DMN_CLOSE` → `IDM_VIEW_FUNC_LIST` round trip, and the `NM_DBLCLK`/`TVN_KEYDOWN`/`WM_CHAR` key plumbing (Return opens, Tab hops field↔tree, Escape clears the field).
- **`NppMiniJson.{h,cpp}` (62 + 155)** — the Tier-4 stand-in for the vendored `nlohmann::json` the reference's `serialize()` dumps: object/array/string/number/null nodes with insertion-order or `std::map` (sorted-key) objects and `dump(indent)`, reproducing `dump(4)` byte for byte — sorted keys, 4 spaces **per level** (the reference's `current_indent` is a level counter scaled by the step, not a constant), `": "` between key and value, no trailing newline. `serializeTo:` writes `<file>.result.json` from the live `_foundFuncInfos` with the same `nodes`/`leaves`/`root` shape.
- **Glyphs (`Resources/funcList/`, 18 PNGs)** — the tree triplets (`funclist-root|node|leaf` + `-light`/`-dark`) from `PowerEditor/src/icons/{standard,light,dark}/panels/treeview/funcList_*.ico` (the root is `IDI_FUNCLIST_ROOT == IDI_PROJECT_FILE`, `resource.h:313`) and the three toolbar glyphs (`funclist-sort|reload|prefs` + `-dark`) from `icons/{standard,dark}/toolbar/funcList_off.ico`; `setTVImageList` picks the standard triplet (`getImageIds`' classic answer) and `refreshDarkMode` is the Phase-55 seam.
- **App layer (`NppCommandDispatcher (FunctionList)`)** — `_funcList` + `_funcListMenuChecked` (the `checkMenuItem` + `ToolBar::setCheck` store), `launchFunctionList` (the news-once guard, `registerDockablePanel:` for `NPPM_DMMREGASDCKDLG`, the editor-default tree colours, `display`), `funcListReload`/`funcListMarkEntry` (the open+visible guards, identical in all three call sites), `funcListRefreshThemeColours` (`NPPM_INTERNAL_REFRESHDARKMODE`), `funcListExportAndQuit` (`NPPM_INTERNAL_EXPORTFUNCLISTANDQUIT` — the existing panel only, never a launch, then `serialize()`); `IDM_VIEW_FUNC_LIST` (the toggle on `isClosed`, not `isVisible`) and `IDM_VIEW_SWITCHTO_FUNC_LIST` (focus if visible, else relaunch + re-check) with the check state answered from the same store in `validateMenuItem:` and `commandState:` (the toolbar reads it too); the `NppViewManager.funcListReloadHook` (`notifyBufferActivated` `:7077-7081` + the `notifyBufferChanged` language branch), the `doSave` tail (`NppIO.cpp:843-846`) and the `SCN_UPDATEUI` route.
- **Config (`Parameters.{h,cpp}`)** — the `multiInst` chapter (`_multiInstSetting` + the `_funcListKeepState`/`_docMapKeepState`/… keep-state flags, `Parameters.h:856-864`) and the `MISC` chapter's `muteSounds` + `sortFunctionList` half (`Parameters.h:885-886`), with the Tier-2 targeted `writeMultiInstConfig()`/`writeMiscConfig()` find-or-create writers standing in for the two `writeGUIParams` blocks (the reference rebuilds the whole `<GUIConfig>` family at exit — the ✅40 precedent); the `_doFunctionListExport` flag + setter/getter pair (`Parameters.h:1667-1670`/`:1898`) with the `winmain.cpp` `FLAG_FUNCLSTEXPORT` parser left as the Phase-65 seam.

**Lessons this phase:**
1. **`foundInfo::_data`/`_data2` are 1024-byte NUL-padded buffers, and the reference truncates on conversion.** `funcParse`/`parseSubLevel` hand back `std::string(1024, '\0')` (`functionParser.cpp:420`, `:495`), and every consumer converts with `MultiByteToWideChar(…, c_str(), -1, …)` — i.e. the string ends at the first NUL, and `serialize()` likewise reads `info._data.c_str()` (`functionListPanel.cpp:236`, `:241`). The port's UTF-8 `string2wstring` has no `-1` convention, so `NppFlParsed()` makes the stop explicit at both sites; without it every label carries ~1,021 invisible `\0`s and the JSON export grows by a kilobyte per name.
2. **nlohmann's `dump(4)` indents per level, not per call.** `serializer::dump` keeps `current_indent` as a counter it grows by `indent_step` on entry, so a nested element is padded to `current_indent + indent_step` — a writer that appends `indentStep` spaces at every level flattens the tree by one step per depth. The byte-exact export check caught it immediately.
3. **The panel follows the *activated* buffer, not the opened one.** `loadBufferIntoView` only runs `activateBuffer` (→ `notifyBufferActivated` → the reload) on its close-the-clean-untitled branch; a further tab is merely added. Suite/QA flows therefore have to activate the fixture (the reference's `DocTabView` click path) — `doOpen` alone leaves the panel showing the previous document.
4. **The hidden half of the two-tree switch is the scroll view.** The Win32 tree *is* its own scrolled window, so `display(false)` maps to hiding the `NSScrollView`, not the `NSOutlineView` inside it (hiding the outline leaves an empty framed box), and the newly visible scroll view needs an explicit `setNeedsDisplay:` — AppKit does not repaint a scroll view that stopped being hidden.
5. **A view-based `NSTableCellView` needs its subviews pinned.** `textField`/`imageView` with `translatesAutoresizingMaskIntoConstraints = NO` and no constraints both land on the cell origin, so the 16px icon covered the label's first glyph on every row (`idget.cpp`); the reference's treeview draws icon + label as one unit with the label a couple of pixels behind the icon, which is what the constraint set now encodes.
6. **A bezeled `NSTextField` ignores `backgroundColor` — and COLORREF is BGR.** The `WM_CTLCOLOREDIT` not-found brush (`RGB(255,102,102)` + white text) never reached the screen through `-setBackgroundColor:` (the square bezel fills its interior with the control colour in a layer-backed hierarchy), so `NppFlSearchField.errorFill` now paints the client area itself and replays the text pass through `drawInteriorWithFrame:`. The same row exposed a second bug: `NppFlColorFrom` decoded `0x00BBGGRR` as RGB, turning the error red into blue — the decode now matches `NppColourPopup.mm`'s helper. Pixel sampling of the QA shot is what proved the field was still white.
8. **A chapter's field survives a `load()` on a config that does not carry it.** The ✅34 MISC test feeds `muteSounds="yes"` from a temp config and restored only `_userPath`; the live config has no root-level MISC row (the seeded file keeps its chapters inside the legacy `<GUIConfigs>` block), so the flag stayed `true` for the rest of the session — and the new `writeMiscConfig` then persisted it into the user's `config.xml`. The reference's `load()` has no `NppGUI` reset either, so this is faithful behaviour, but the test now restores both MISC fields: a chapter without a writer hides its tests' leaks, and adding the writer exposes them.

7. **`BufferID` is a recycled pointer, so suite hygiene must re-read the live list.** The restore's liveness test ran on a snapshot taken before its own step 1 (and before the reference's replace branch) created documents; a foreign tab holding a recycled pointer read as a boot buffer and survived into the user's session. `liveBufferIds()` is now a lambda called at every step.

**Verification:**
- Build: **zero errors / zero warnings** (`xcodegen generate` re-run for the new sources + the `Resources/functionList` and `Resources/funcList` folder references).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 1337 ✅` (**35 new Phase-41 checks**, baseline 1302→1337, in 10 sections + restore): the lazy launch (`Notepad_plus::_pFuncList` starts null, the news-once guard, the menu + toolbar check), the rule feed (the 48 shipped XMLs), the parse (5 `foundInfo`s, the root at `INDEX_ROOT`, the full-path `lParam`, the first-parse expand, the class node over its two leaves, the leaf position strings), the two orders (A→Z ordinal with the capital class riding first at both levels, unsort back to the parser order), the search field (the aux-tree build + `_pTreeView` swap, the flat document-order result, the default palette on a hit, the case-insensitive filter, `RGB(255,102,102)` + white text on a miss, the empty-field switch back), `markEntry` + `openSelection` (the caret line's function, the jump, the decline with no function above the caret), the per-file folding-state table (the remembered search + sort replay), the language hook (HTML parses no C++ functions, back to C++ re-parses), the JSON export (`serializeTo:` writes the document and the bytes are `dump(4)` — sorted keys, 4-space indent, no trailing newline), the `multiInst` + `MISC` chapters (both writers find-or-create, the setting/keep-state/`sortFunctionList` round trip, and `sortFunctionList=yes` sorting a stateless file on the first parse), the toggle + `IDM_VIEW_SWITCHTO_FUNC_LIST` re-check and the config restore tail. Suite hygiene re-verified over 16 consecutive runs (1337/1337 every time).
- Screenshot: `NPP_QA_PHASE41=open|sorted|search|notfound` (`qa/phase41/01-open|02-sorted|03-search|04-notfound.png`) — `open` shows the parsed tree in document order (`Widget` → `zulu`/`alpha`, then `zeta`, `gamma`, `main`), `sorted` the same tree A→Z (`alpha`/`zulu`, `gamma`, `main`, `zeta`), `search` the field with `a` and the flat result (`alpha`, `zeta`, `gamma`, `main`) swapped into the aux tree, `notfound` the field in the error palette with white text over the empty result tree. The fixture's names are deliberately non-alphabetical so the two orders are visibly different; the tree geometry (row height, 19px indent, icon pitch, band height) matches the reference's empty-panel capture.
- Disk: the live `config.xml` carries the `multiInst` and `MISC` chapters at the boot values (`setting="0"`, every keep-state `no`, `muteSounds="no" sortFunctionList="no"` — the suite's mutated values are restored, and the stale `muteSounds="yes"` a pre-fix run had written is cleared, see lesson 8), no `<file>.result.json` survives outside the temp trees (the export tests write into `NSTemporaryDirectory()`), the user dir holds no copied `functionList/` (the rules stay in the bundle), reference repo `git status --porcelain` clean; all port instances quit after verification.

**Decisions locked:** the panel keeps the reference's two-`TreeView` structure as two `NSOutlineView`s over one node model rather than a single filtered outline (so `_pTreeView`, `display(true/false)`, the per-tree `sort`/`customSorting`/`expand` and the folding-state capture stay 1:1); `isVisible` = the panel window is visible **and** no ancestor is hidden (the docking container's page is the reference's `IsWindowVisible` equivalent); `setSearchEditText:` is the Tier-3 replay of `SetWindowText`-fires-`EN_CHANGE` (AppKit's `setStringValue:` is silent) and is the only way the field's programmatic writes reach `searchFuncAndSwitchView`; the JSON writer is a documented Tier-4 stand-in (`NppMiniJson`) — the vendored `nlohmann/json` header is not pulled into `NppCore` for one dump call; the tree/toolbar glyphs are PNG conversions of the reference's `.ico` triplets shipped in `Resources/funcList/` (the dark/light triplets stay unread until Phase 55); `serialize()` is reachable through `funcListExportAndQuit` only (the `--function-list`/`-export=functionList` parser is the Phase-65 command-line chapter); the user `functionList/` override directory is created lazily and never seeded by copy (Tier-3, matches the Windows effect); `sortFunctionList` writes through `writeMiscConfig` (the targeted writer, not the full `writeGUIParams` family).

**Known gaps (by design):** the dark/light tree triplets + `NppDarkMode::getTreeViewStyle`/`getTreeViewIcon` and the panel's dark-mode toolbar glyphs = Phase 55 (`refreshDarkMode` is the seam); the panel's `NativeLangSpeaker` strings (the title, the tooltips, the preferences item, the "no matching names found" balloon) = Phase 58; the `-export=functionList`/`--function-list` command-line chapter = Phase 65 (the flag field + export path are live); the plugin-facing `NPPM_*` function-list messages and the `NPPM_INTERNAL_*` message wire = the plugins phase; the `Document Map`/`Symbol List` panels that reuse the same `TreeView` family = their own phases (46-50); the `functionList` rule-file *editor* UI does not exist in the reference (rules are edited as XML).

## Phase 42 — CallTips + parameter completion: the full `FunctionCallTip` chapter ✅ (2026-11-27)

**Goal:** port `ScintillaComponent/FunctionCallTip.cpp` (470) and `.h` (97) verbatim so the parameter calltip resolves, renders, highlights and cycles exactly like Windows: `setLanguageXML` (`:77-88`), `updateCalltip` (`:90-106`), `showNextOverload` (`:108-117`), `showPrevOverload` (`:119-125`), `close` (`:127-135`), `getCursorFunction` (`:137-300`), `loadFunction` (`:305-383`), `showCalltip` (`:385-451`), `reset` (`:453-463`), `cleanup` (`:465-470`), the `Token`/`FunctionValues` structs (`:31-45`), `testNameNoCase` (`:49-75`) and the header's `isBasicWordChar`/`isAdditionalWordChar`/`skipStringLiteral` (`:83-96`); the two view primitives it talks to (`ScintillaEditView::getLine(lineNumber, char*, size_t)` `.cpp:3014-3021` + `.h:321`, `showCallTip` `.cpp:2981-2984` + `.h:319`); the `AutoCompletion` side that was already verbatim at ✅40 and only needed the bodies to become real (`showFunctionComplete` `AutoCompletion.cpp:683-693`, `update` `:1047-1084`, `callTipClick` `:1086-1099`, the `<Environment>` feed inside `setLanguage` `:1262-1300`); the notification/command routes (`NppNotification.cpp:226` `SCN_CHARADDED` → `update(ch)`, `:625-632` `SCN_CALLTIPCLICK` → `callTipClick(notification->position)`, `NppCommands.cpp:3888-3901` `showFunctionComp`/`showFunctionNextHint`); and the popup cancel of `Notepad_plus::process`'s `WM_SIZE` (`NppBigSwitch.cpp:838-842`) / `WM_MOVE` (`:850-854`).

**What was built:**
- **The calltip engine (`NppCore/src/NppFunctionCallTip.cpp` 509 + `NppCore/include/NppFunctionCallTip.h` 121)** — the header went from the ✅40 seam (the data surface + stubbed bodies) to the real class, keeping `friend class AutoCompletion` and the private `<Environment>` surface exactly as the reference declares them (so `AutoCompletion::setLanguage` still writes `_start`/`_stop`/`_param`/`_terminal`/`_ignoreCase`/`_additionalWordChar` directly, and the class stays non-copyable through the same private-undeclared pair). Every body is verbatim: `getCursorFunction` (the line read through the seam's `getLine` into the 256-byte zero-filled buffer, the `isBasicWordChar`/`isAdditionalWordChar` tokenizer, the string-literal skip with its escape handling, the scope stack over the `lastIdentifier`/`lastFunctionIdentifier`/`param` triple with the `startFunc` push / `stopFunc` pop / `terminal` invalidate, the `offset < 2` and `len >= 256` bail-outs, and the `_funcName` cache compare through `testNameNoCase` or `strncmp` per `_ignoreCase`), `loadFunction` (the `<KeyWord>` walk, the `func="no"` abort that kills the whole lookup, the `_overloads`/`_retVals`/`_descriptions` fill with the API document's own attribute pointers), `showCalltip` (the `_currentNbOverloads == 0` guard, the re-pick loop, the `retVal + ' ' + name + ' ' + start + params + stop` build, the `\001N of M\002` prefix for multi-overload names, the `\n<descr>` line, the cancel-then-reshow pair that keeps `_startPos` and the `SCI_CALLTIPSETHLT` span), `updateCalltip`'s `ch != _start && ch != _param && !isVisible()` gate, `close`'s `!isVisible() || !_selfActivated` guard, `reset` (which keeps `_funcName` — see lesson 2) and `cleanup`. Tier-2: `::strcpy_s(dst, len, src)` → the same bounded copy (`memcpy` into the exact `length + 1` allocation + the explicit NUL), `execute(...) == TRUE` → `!= 0`, and a file-local `getSysLocale()` (the ✅40 `NppAutoCompletion.cpp:282` precedent).
- **The two seam primitives (`NppCore/include/NppScintillaEditView.h`)** — `getLine(size_t, char*, size_t)` (`:3014-3021` verbatim: the `SCI_LINELENGTH` guard first so a too-small buffer leaves the caller's bytes untouched, then `SCI_GETLINE`; the reference's "the buffer is not terminated by a 0 character" note kept, which is why `getCursorFunction` zero-fills), and `virtual showCallTip(size_t, const std::string&)` (`:2981-2984`) — virtual so the App side can do the macOS window bookkeeping without touching the engine's single `SCI_CALLTIPSHOW`.
- **The calltip window (`Sources/App/NppEditorView.mm`, Tier-3)** — `NppEditorViewEngine::showCallTip` overrides the seam: the base `SCI_CALLTIPSHOW` first (the reference's whole body), then the two macOS jobs — the text is recorded through `-[NppEditorView noteCallTipText:]` (Scintilla keeps `CallTip::val` to itself, so `lastCallTipText`/`clearLastCallTip` are the suite + QA seam), and `attachCallTipWindow` takes the engine's panel (the only `CallTipView` on screen) and turns it into a child of the editor's window at the parent's level: the Win32 calltip is a `WS_POPUP` owned by the main window (`ScintillaWin::CreateCallTipWindow`, `ScintillaWin.cxx:3178-3184`, passes `MainHWND()`), so the owner keeps it above itself, it moves and vanishes with the window and it never floats above other applications, while `ScintillaCocoa.mm:1195-1216` creates a free-floating panel at `NSModalPanelWindowLevel + 1`.
- **The popup cancel (`Sources/App/NppCommandDispatcher.mm`)** — `closeAutoCompletionAndCallTip` runs `SCI_AUTOCCANCEL` + `SCI_CALLTIPCANCEL` on both views, wired to `NSWindowDidResizeNotification`/`NSWindowDidMoveNotification` (the AppKit sources of `WM_SIZE`/`WM_MOVE`), observers removed in `dealloc`.
- **Live, not new:** the ✅40 half needed no edit — `showFunctionComplete`, `update`'s calltip branch, `callTipClick`, the `SCN_CALLTIPCLICK` route (the arrows' `position`), the three `IDM_EDIT_FUNCCALLTIP*` commands, the `<Environment>` feed and the three calltip colours (`SCI_CALLTIPSETBACK`/`SETFORE`/`SETFOREHLT`) all started working the moment the bodies were real. The stale ✅40 comments and the two p40 check names that asserted the inert seam were rewritten to describe the live state.
- **QA hook `NPP_QA_PHASE42=show|param|overload|cycled`** — types one fixture call, drives one calltip state, logs mode + `SCI_CALLTIPACTIVE` + `SCI_CALLTIPPOSSTART` + the recorded text, and the shots are captured as a **screen region** so the free-floating panel lands inside the frame.

**Lessons this phase:**
1. **`SCI_CALLTIPPOSSTART` is the engine's caret, not the port's `_startPos`.** `showCalltip` re-anchors only on a fresh show (`:440-443`), but `ScintillaBase::CallTipShow` → `CallTip::CallTipStart(sel.MainCaret(), …)` (`CallTip.cxx:287`) writes `posStartCallTip` from the caret on *every* show. The anchor test failed on the comma refresh until it split in two: the panel *frame* proves `_startPos` stayed put, `SCI_CALLTIPPOSSTART` follows the caret.
2. **`reset()` deliberately keeps `_funcName`, so the same name after a bail-out stays silent.** `reset()` (`:453-463`) clears the overloads but not the name, so `getCursorFunction` takes its "same name" branch (`:278-297`) and never reloads — and `showCalltip`'s `_currentNbOverloads == 0` guard (`:387-391`, the reference's `//ASSERT`) returns. A ≥ 256-byte line or a 1-character offset therefore silences the calltip for that *name* until another name is typed or the language changes. Reproduced, tested and documented rather than fixed.
3. **The re-pick prints the old parameter list.** `showCalltip` binds `const stringVec& params = _overloads.at(_currentOverload)` (`:394`) *before* the loop that may move `_currentOverload` (`:399-407`), so the prefix, the `retVal` and the description follow the new overload while the parameter list keeps printing the old one: `substr($a,$b,$c,1)` renders `2 of 3` + `(EXPR, OFFSET)`. Kept verbatim, and the suite asserts the exact string.
4. **`close()` is the only writer of `_selfActivated`, and an engine-side cancel leaves it set.** `SCI_SETTEXT` and plain typing cancel the calltip inside Scintilla while the port's flag stays true, so the next `close()` sees `!isVisible()` and does nothing. The suite therefore moves the caret *within* the same document when it tests the guard — a `setText` between the show and the close would cancel the tip in the engine and leave the guard with nothing to prove.
5. **The calltip is a separate window, so both verification paths had to change shape.** The QA shot must capture a screen region (`screencapture -R`), not the app window, and the highlight is verified by pixels: the `SCI_CALLTIPSETFOREHLT` navy (`RGB(0,0,128)`) span measured against the reported tip frame gives 94.5 pt for `const char *path` at x+78, 52 pt for `int amode` at x+186 and 23.5 pt for `EXPR` — the parameters' own widths at the calltip's font.
6. **A wrong anchor is invisible to `SCI_CALLTIPACTIVE`.** `CallTipShow` re-measures at the caret, so a stale `_startPos` still shows the tip; the only symptom is the panel jumping on every keystroke, which is exactly what the frame-equality check now catches.
7. **A ported class's comments can outlive its stub status.** Eight ✅40 comments still said "the Phase-42 seam returns false", and two p40 check names asserted the inert behaviour Phase 42 removed — they still passed, but only because the caret happened to sit outside a call. All of them now describe the live state, and the p40 names say why the answer is still false there.

**Verification:**
- Build: **zero errors / zero warnings** (`xcodegen generate` re-run for the new `NppCore` source).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 1395 ✅` (**58 new Phase-42 checks**, baseline 1337→1395, in 13 sections + restore): the text build (`retVal + name + (params)`), the anchor, the param-separator refresh, the single-overload case with no prefix, the `updateCalltip` gate + the `stopFunc` close, the API lookup (an unknown name, `func="no"`, `ignoreCase="no"` vs `"yes"`), the marker pair + the typed name + the description line, the carousel (next, prev, the wrap, the no-tip no-op), the nested call + the pop-back + the terminal, the string-literal skip + the re-pick, `additionalWordChar="."` (`Console.WriteLine` as one token), the two `getCursorFunction` bail-outs + the `reset()` quirk pair, the language switch (`setLanguageXML` drops the caches, `L_TEXT` can never show), the `funcParams`/`autoc_func` gates + `showFunctionComplete`'s forced path + the three Edit commands, the `_selfActivated` pair (own tip cancelled, foreign tip left alone), the panel (`exists` / `parentWindow == mainWindow` / `level` equal / destroyed on cancel) and the `WM_SIZE`/`WM_MOVE` cancel for both the calltip and the completion list. Stable over 3 consecutive runs.
- Screenshots: `qa/phase42/01-open|02-param|03-overload|04-cycled.png` — `01` the `access()` calltip with the first parameter in navy, `02` the same tip after the comma keystroke with the navy span moved to `int amode` (the panel itself unmoved), `03` the `substr()` calltip with the `1 of 3` marker and the description line under it, `04` the same after `IDM_EDIT_FUNCCALLTIP_NEXT` showing `2 of 3`. The palette matches the reference's `RGB(0x80,0x80,0x80)` text / `RGB(0,0,128)` highlight (booted at ✅40), and the pixel spans above are the highlight check.
- Disk: reference repo `git status --porcelain` clean; all port instances quit after verification.

**Decisions locked:** the engine stays in `NppCore` behind the abstract `ScintillaEditView` seam (no AppKit in `FunctionCallTip.cpp`); the calltip *window* stays Scintilla's own (the reference has no calltip window of its own either — `ScintillaWin`/`ScintillaCocoa` create it), with the macOS panel attached to the editor window and levelled with it (Tier-3) instead of floating at `NSModalPanelWindowLevel + 1`; the missing 1px raised border is upstream's own gate (`CallTip.cxx:261-268` in `PaintCT`: `#if !defined(__APPLE__) && !PLAT_CURSES` — "OSX doesn't put borders on \"help tags\"") and stays, since vendored code is never patched (documented Tier-3); `strcpy_s` → the bounded copy + explicit NUL and `execute() == TRUE` → `!= 0` (Tier-2); `lastCallTipText` is a test/QA seam only, never read by ported logic; the `WM_SIZE`/`WM_MOVE` cancel is one dispatcher method on both `NSWindow` notifications rather than a per-view hook.

**Known gaps (by design):** the calltip colours' dark-mode half (`NppDarkMode` + the `drawAutocompleteColoursFromTheme` seam) = Phase 55; the Preference dialog's "Call tips on function parameters" checkbox (`preferenceDlg.cpp:5919`/`:6176`) = Phases 51-54 (the `_funcParams` flag and its `MISC funcParams` round trip are already live); the `NativeLangSpeaker` pass has no calltip strings to load (the calltip renders only API-file text); the plugin-facing calltip messages arrive with the plugins phase.

## Phase 43 — Macro recording engine: the command chain ✅ (2026-11-27)

**Goal:** port the recording engine so a macro is recorded, stored and replayed exactly like Windows: `WinControls/shortcut/shortcut.h:283-306` (`recordedMacroStep`, `Macro`) with `shortcut.cpp:881-921` (the ctor's text-message classification), `:923-1058` (`isMacroable`, the 110-case list) and `:1060-1109` (`PlayBack`); `MacroStatus` (`Notepad_plus_msgs.h:46`); the `Notepad_plus` state (`_macro`/`_recordingMacro`/`_playingBackMacro`/`_recordingSaved`, `Notepad_plus.h:389-392`) with `macroPlayback` (`NppCommands.cpp:83-154`), the five `IDM_MACRO_*` bodies (`:1449-1514`) and the recording tail of `command()` (`:4423-4649` — 189 recorded ids, 5 skipped ids, 3 date/time ids); `NppNotification.cpp:538-575` (`SCN_MACRORECORD` + the EOL normalizer); `NppBigSwitch.cpp:1640-1647` (`NPPM_GETCURRENTMACROSTATUS`) and `:1668-1681` (`WM_FRSAVE_INT`/`WM_FRSAVE_STR`); `Notepad_plus.cpp:2840-2848` (`checkMacroState`); and the Find/Replace half — `FindReplaceDlg.cpp:2012` (the recording gate), the 13 `saveInMacro` call sites (11 ported, the 2 Find-in-Projects ones = Phase 48), `saveInMacro` (`:4467-4516`), `execSavedCommand` (`:4647-4926`) and the `SCI_STOPRECORD`/resume pair around the found-match positioning (`:3215`, `:3221-3224`).

**What was built:**
- **The engine (`NppCore/src/NppMacro.cpp` 698 + `NppCore/include/NppMacro.h` 184)** — `recordedMacroStep` verbatim including the member order (that *is* the macro format Phase 44 writes into `shortcuts.xml`): the 3-arg ctor's 19-message text-carrying list (the 4 Find/Replace ids included, so a hand-written `<Macro>` step behaves the same) copies `lParam` into `_sParameter` and switches to `mtUseSParameter`; `isMacroable` is the reference's 110-case list with both of its return groups (`mtUseSParameter` for the six text messages, `mtUseLParameter` for the rest); `PlayBack` replays the step on the active view and re-raises `SCN_CHARADDED` for the six text-inserting messages. `Macro` = `std::vector<recordedMacroStep>`, `MacroStatus` verbatim. `NppMacroRecorder` holds the four `Notepad_plus` members (public, like the reference's) plus `macroStatus`, `toggleRecording` (the one handler of the three ids: `SCI_SETCURSOR` 9 + `SCI_STARTRECORD` on **both** views, `_macro.clear()`, `SCI_STOPRECORD` + `SC_CURSORNORMAL` on both, `_recordingSaved = false`, `checkMacroState`), `playbackRecordedMacro`, `macroPlayback` (verbatim, **by-value macro** and the reference's `new vector<Document>` + dead `if (!pDocs4EndUA) return;` kept, the per-document `SCI_BEGINUNDOACTION` and the closing sweep through the scratch view with its `SCI_GETDOCPOINTER` save/restore), `recordMacroRecord` (the EOL normalizer: `SCI_REPLACESEL` of a single `\n`/`\r` becomes `SCI_NEWLINE`, and in a CRLF document the `\n` of the pair pops the step the `\r` just pushed), `recordCommand` (the 197-case tail) and `recordSavedSnRInt`/`recordSavedSnRStr`.
- **`NppMacroHost` — the seam for the `Notepad_plus` members the engine touches** (`macroMainView`/`macroSubView`/`macroActiveView`/`macroScratchView`, `macroMenuCommand`, `macroCharAdded`, `macroExecSavedCommand`, `macroStateChanged`, `macroListRefreshed`, `macroListEmpty`). Windows mechanisms mapped Tier-1: `::SendMessage(WM_COMMAND)` → the dispatcher's single command funnel, `::SendMessage(WM_NOTIFY, SCN_CHARADDED)` → the port's notification bridge (with the reference's `if (!notifyView) return FALSE` main/sub filter), `_findReplaceDlg.execSavedCommand` → a direct call, `_invisibleEditView` → `MainFileManager.getScratchView()`, `_runMacroDlg.initMacroList()`/`getMacroList()` → inert hooks until Phase 44.
- **The wire ids (`NppCore/include/NppFindCommandIds.h`, 85)** — the `FindReplaceDlg_rc.h` control ids (`IDFINDWHAT` 1601 … `IDC_FRCOMMAND_*` 1700-1702), the `IDF_*` option bits, the `FR_OP_*` `cmdType` bits and `IDOK`. The macOS dialog has no control ids, but these numbers are the *saved-command stream's* wire format, and Phase 44 must write the `shortcuts.xml` the Windows app reads, so they are ported as data with the "different namespaces" note (the `IDC_FINDALL_*`/`FR_OP_*` overlap) intact.
- **The dispatcher (`Sources/App/NppCommandDispatcher.{h,mm}`, new `NppCommandDispatcher (Macro)` category)** — `_macroHost` + `_macroRecorder` (lazy, `NppDispatcherMacroHost` the shim that borrows the dispatcher), the `IDM_MACRO_STARTRECORDINGMACRO`/`STOP`/`IDC_EDIT_TOGGLEMACRORECORDING` and `IDM_MACRO_PLAYBACKRECORDEDMACRO` bodies, the `recordCommand` call at the exact end of `_command:` (after the whole switch, so commands that returned early are not recorded), the `SCN_MACRORECORD` entry (`recordMacroRecordMessage:wParam:lParam:`), the `WM_FRSAVE_*` entries (`wstring2string` = the reference's `wstring2string(..., CP_UTF8)`), `macroStatus`/`isMacroRecording` (`NPPM_GETCURRENTMACROSTATUS`), `macroStateChanged` (the toolbar wake-up — AppKit revalidates the menu through `validateMenuItem:`), the five `validateMenuItem:` cases (the ✅14 stubs replaced by the recorder's predicates) and the `autoCompletionCharAdded:` guard.
- **The Find dialog (`Sources/App/NppFindDialog.{h,mm}`)** — the `_env` pointer (the reference's *static* `_env = &_options` pair, `FindReplaceDlg.h:284-289`): `getCurrentOptions` now returns `*_env`, `processReplace:replace:options:` grew the reference's default argument, `replaceInFilesConfirmCheck` reads `_env` (both call sites in the reference pass live options), `saveInMacro:cmdType:` verbatim (INIT → "Find what" → the mode on `IDNORMAL` → "Replace with" for `FR_OP_REPLACE` → dir/filters for `FR_OP_FIF`/`FR_OP_FIP` → the `IDF_*` word → EXEC with the clicked verb, with the `IDC_CLEAR_ALL` and `FR_OP_FIND + FR_OP_GLOBAL` special cases), `execSavedCommand:intValue:stringValue:` verbatim (the `_env = new FindOption` accumulate, the 15 verbs, the `regexBackward4PowerUser` no-action steps, the `throw std::runtime_error` pair + the "Play Macro Exception" box, the `delete _env; _env = &_options;` tail) and the 11 recording gates. `macroHost` is the dispatcher (the reference's `_hParent`).
- **The record pause/resume pair** — the engine already stopped recording around `displaySectionCentered` (`FindReplaceDlg.cpp:3215`); the resume (`:3221-3224`, `NPPM_GETCURRENTMACROSTATUS == RecordInProgress` → `SCI_STARTRECORD`) now runs in `-[NppFindDialog processFindNext:options:status:findNextType:]` right after the strip clear, i.e. at the reference's exact position. Without it every recorded Find Next poisoned the chain with the search's own `SCI_GOTOPOS` steps.
- **`-[NppEditorView addGenericText:]`** — `ScintillaEditView.cpp:2925-2931` (`SCI_ADDTEXT` with the byte length). The two date/time inserters used `SCI_INSERTTEXT`; the reference's tail only recognizes the `SCI_REPLACESEL` + `SCI_ADDTEXT` pair it erases, so the wrong message silently survived in the chain.
- **`-notification:` payload** (`NppEditorView.mm`) — `sciMessage`/`sciWParam`/`sciLParam` alongside the existing fields (`SCNotification`'s `SCN_MACRORECORD` union members); posting is synchronous, so the step's ctor copies the `lParam` text before the notification returns, exactly like the Windows `LPARAM`.
- **Live, not new:** the five toolbar Macro buttons and the five menu items already existed with their ✅14 greyed stubs — they became live through the same `validateMenuItem:`/`isCommandEnabled:` surface, and the ✅14 boot-state checks were updated to the real `checkMacroState` answer (Start Recording live, the four chain items greyed).
- **QA hook `NPP_QA_PHASE43=idle|recording|stopped|played`** — types a CRLF-document fixture through the `SCI_REPLACESEL`-per-keystroke path Scintilla reports for typing, logs status + step count + `SCI_NEWLINE` count + the five toolbar enablements + the document text.

**Lessons this phase:**
1. **Half of `PlayBack` is upstream-dead code.** `mtSavedSnR` steps never reach it — `macroPlayback` dispatches them to `_findReplaceDlg.execSavedCommand` itself (`NppCommands.cpp:123`), so the `WM_COMMAND`/`IDC_FRCOMMAND_EXEC` send inside `PlayBack` (`shortcut.cpp:1062-1070`) can never fire for a saved command. Ported as a comment, and the host therefore needs three hooks, not four.
2. **The by-value `Macro` parameter of `macroPlayback` is load-bearing.** The reference's `macroPlayback(Macro macro)` copy is what keeps a step that clears `_macro` (a Start-Recording step inside a played-back chain) from pulling the rug out of the loop. Kept, with the copy made at `playbackRecordedMacro` like the reference's call site.
3. **`arm64` `char` is unsigned, Windows `char` is not.** `PlayBack`'s `scnN.ch = _sParameter.at(0)` sign-extends a first byte ≥ 0x80 on Windows. Spelled as `static_cast<unsigned int>(static_cast<int>(static_cast<signed char>(…)))` so both platforms compute the same value instead of silently differing.
4. **`_env` is the whole playback mechanism, and it is *static*.** `FindReplaceDlg::_options`/`_env` are static members with `_env = &_options` set in the constructor, and *every* engine-facing getter reads `_env`. `execSavedCommand`'s swap of a temporary `FindOption` is therefore what makes a recorded step search for its own text rather than the dialog's. The port has one dialog, so `_options` is the same single struct — but the `_env` indirection had to be ported too, or playback would have read the live dialog.
5. **`SCI_NEWLINE` is replayable but never recordable.** Scintilla filters `Message::NewLine` out of `NotifyMacroRecord` (`Editor.cxx:3116-3119`) while Notepad++'s `isMacroable` keeps it (`shortcut.cpp:1050`) — the EOL normalizer is its only producer, and the pair-fold is what keeps one Return keystroke one step (verified: 11 steps, 1 of them `SCI_NEWLINE`, for `HELLO` + Return + `twice`).
6. **The reference's macroable list contains two ids Scintilla never sends** (`SCI_SETVIRTUALSPACEOPTIONS`, `SCI_SETCARETLINEBACKALPHA`) and Scintilla's list contains four Notepad++ filters back out (`SCI_LINEINDENT`, `SCI_LINEDEDENT`, `SCI_LINEREVERSE`, `SCI_CUTALLOWLINE`). The two lists are near-duplicates, not copies; both kept as they are, since `isMacroable` is what the *stored* format is judged by.
7. **An inert-looking flag can be a live seam.** `NppFinder.cpp` had been running the reference's `SCI_STOPRECORD` for phases with a "resume arrives later" note; while the recorder did not exist the stop was invisible, and the moment it existed every recorded search started leaking its positioning into the chain. Same for `addGenericText` (lesson in "What was built") and for the `_recordingMacro`/`_playingBackMacro` guard, which turned a Phase-40 comment into live code.
8. **`_isFindReplacing` has no port consumer.** Its only two readers are the SmartHighlighter branch (`NppNotification.cpp:459`) and the `_linkTriggered` branch (`:608`), neither ported, so the port sets nothing and the recorded/playback behaviour is unchanged — documented rather than invented.

**Verification:**
- Build: **zero errors / zero warnings** (`xcodegen generate` re-run for the two new `NppCore` sources).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 1456 ✅` (**61 new Phase-43 checks**, baseline 1395→1456, in 9 sections + restore): the step format (text-copy vs integer vs menu vs saved, the null string), `isMacroable` (both groups, the wrong-shape pair, `SCI_NEWLINE`, the display filter, a verb id), the state machine (idle → recording → stopped → toggle-clears, `NPPM_GETCURRENTMACROSTATUS` as the plugin int, and the five `checkMacroState` enablements in all three states), the notification route (a `SCI_GOTOPOS` on a recording view arrives, a `SCI_SETZOOM` never does), the EOL normalizer (the CRLF fold, the LF document keeping the previous step, a multi-char `ReplaceSel` untouched), the command tail (the not-recording gate, the skipped group, a recorded id both directly and through `command:`, the date/time erase and its "only behind that pair" guard), playback (the matched-pair baseline, the recording guard, the playback guard, the sender resolution incl. the scratch-view drop, the one-undo-action wrapping + the scratch view's document), the saved Find/Replace step (the 5-step stream with each of its five steps, the 6-step replace stream with `IDREPLACEWITH` + `IDREPLACEALL`, playback against a dialog that asks for something else, the `_env` restore, the no-recording gate) and the restore. Stable over 4 consecutive runs.
- Screenshots: `qa/phase43/01-idle|02-recording|03-stopped|04-played.png` — `01` the boot state (the toolbar's Macro group: Start Recording live, the four chain items dimmed) over the fixture; `02` a recording in progress (`HELLO`, Return, `twice` typed, Stop live, the chain's items dimmed); `03` stopped — Playback, Run Multiple and Save Current now coloured; `04` after Playback, the recorded text in the document twice (status bar `Ln: 3 Col: 6 Pos: 25`, `Windows (CR LF)` — the document the fold was proven on).
- Disk: reference repo `git status --porcelain` clean; all port instances quit after verification.

**Decisions locked:** the engine lives in `NppCore` (`NppMacro`) with everything `Notepad_plus`-specific behind `NppMacroHost`, and the four members + the host shim are owned by the command dispatcher (the port has no `Notepad_plus` object); the recorder's state is public, like the reference's members, so `checkMacroState` and the dialog's gate read it directly; the `MacroStatus` values, the step's member order and the `FindReplaceDlg_rc.h` numbers are the **wire format** Phase 44 must keep byte-compatible; `PlayBack`'s dead `IDC_FRCOMMAND_EXEC` send is documented, not ported (no fourth host hook); `SCI_SETCURSOR(9)` passes through unchanged and is Tier-3 (the value is outside `SC_CURSOR*` on both platforms, so neither build changes the cursor); the reference's `new vector<Document>` + unreachable null check and the `RUNMULTIMACRODLG` `break` inside its `if` stay verbatim; `MessageBoxA("Play Macro Exception")` → a one-button `NSAlert` (Tier-1); the two Find-in-Projects verbs record and play back as no-ops (Phase 48); the `_runMacroDlg`/`getMacroList` hooks are inert until Phase 44, which is why `IDM_MACRO_RUNMULTIMACRODLG`'s second enablement half is always false today.

**Known gaps (by design):** saving, naming, running N times and editing macros (`addCurrentMacro`, `_macroList`, `shortcuts.xml <Macro>`, `WM_MACRODLGRUNMACRO`, the Run-Macro dialog) = Phase 44 — both its command bodies are documented stubs while their `checkMacroState` enablements are already live; macro shortcuts = Phase 45; the `_macroList` half of the Run-Multiple condition and `initMacroList` ride the same phase; `maintainIndentation()` (the other half of the guarded `charAdded` body) = its own auto-indent chapter; the SmartHighlighter + `_linkTriggered` readers of `_isFindReplacing` = their own phases; the Find-in-Projects verbs = Phase 48; `NPPM_GETCURRENTMACROSTATUS` for plugins = the plugins phase (the value itself is already exposed on the dispatcher); the "Play Macro Exception" title + the Macro menu's localization = Phase 58.

## Phase 44 — Run a Macro Multiple Times + save/modify/load macros ✅ (2026-11-27)

**Goal:** make a macro survive the session and run on demand, byte-compatibly with Windows: the `shortcuts.xml` `<Macro>`/`<ScintillaKeys>` chapters (`Parameters.cpp:1676-1740` the load + the HMAC seed, `:2910-2925` `getShortcutsFromXmlTree`, `:2924-2960` `getMacrosFromXmlTree`, `:4073-4094` `feedMacros`, `:4096-4176` `getActions` + its old-macro EOL normalizer, `:4329-4390` `getShortcuts`, `:4738-4770` `insertMacro`, `:5018-5130` `writeShortcuts` + its HMAC recompute) + the `config.xml` `shortcutsXmlHMAC` chapter (`:6943-6946` read, `:8196-8202` write) + `MISC/hmac/hmac.h:11-21`/`:24-58` (`getMachineGUID`, `computeHMAC`) + `WinControls/shortcut/shortcut.h:61-66`/`:69-176`/`:179-203`/`:307-314` and `shortcut.cpp:30-222`/`:223-294`/`:295-309`/`:311-336`/`:425-452`/`:534-700` (the key table and the "Shortcut" popup) + `RunMacroDlg.{h,cpp}` (62 + 222) with `RunMacroDlg.rc:22-40` + `Notepad_plus.cpp:552-559` (the Macro `DynamicMenu` attach) and `:5954-5993` (`addCurrentMacro`) + `Parameters.h:1370-1402`/`Parameters.cpp:911-1041` (`DynamicMenu`) + `resource.h:433-475` (the `ID_MACRO` range) + `NppCommands.cpp:4335-4392` (the integrity gate + the range dispatch), `:2962-2976` (`Validate shortcuts.xml`) + `NppBigSwitch.cpp:1683-1825` (`WM_MACRODLGRUNMACRO`) + `Notepad_plus.cpp:1174-1177` with `NppBigSwitch.cpp:3026-3035` (the quit order: `saveShortcuts` → `saveGUIParams` → `saveConfig_xml`).

**What was built:**
- **The key model (`NppCore/src/NppShortcut.cpp` 587 + `NppCore/include/NppShortcut.h` 307)** — the 174-row `namedKeyArray` **verbatim** (row order is the popup's dropdown order and the ids are the `Key` attributes a Windows install reads), `nbKeys`, `getKeyStrFromVal` (the `%03d` fallback for an unnamed row), `mapOemVirtualKeys`/`getKeyNameAtIndex`/`oemVkUsedIDs` (the parallel list the popup indexes), `KeyCombo`, `Shortcut` (`isValid`, `isKeyUsed` with the hard-coded Ctrl+Shift+Tab pair, `toString`'s `Ctrl+Alt+Shift+K` order, `setName`), `CommandShortcut`, `MacroShortcut`. `MapVirtualKeyW(vk, MAPVK_VK_TO_CHAR)` + the dead-key mask → `UCKeyTranslate(kUCKeyActionDisplay, 0, kUCKeyTranslateNoDeadKeysBit)` over a `VK_* → kVK_*` table for the `VK_OEM_*`/keypad rows; `VK_OEM_102` and `VK_SEPARATOR` answer "no character" (the ISO extra key and the keypad separator have no Mac key).
- **The integrity primitives (`NppCore/src/NppHmac.cpp` 78 + `.h` 43)** — `getMachineGUID` → the I/O Kit `IOPlatformUUID`, `computeHMAC` → `CCHmac(kCCHmacAlgSHA256, …)` with the reference's lowercase `%02x` encoding and its `""`-on-failure.
- **The dynamic-menu model (`NppCore/include/NppDynamicMenu.h` 111) + the id ranges (`NppCore/include/NppDynamicCommandIds.h` 69)** — `MenuItemUnit` (`_cmdID`/`_itemLabel`/`_folderName`), `DynamicMenu`'s `attach`/`clearMenu`/`createMenu`/`getTopLevelItemNumber` over `NSMenu` (`FolderName` → a submenu holder, `_cmdID 0` → a separator), and the `ID_MACRO`/`ID_USER_CMD`/`ID_PLUGINS_CMD` blocks as data, GROUPED margin comments included.
- **`shortcuts.xml` in `NppParameters` (`NppCore/src/Parameters.cpp:4572-4915`)** — `loadShortcutsXml` (the `SHORTCUT_XML_CONTENT` bootstrap, `NppConstants.h:387-466` = the reference's `NppConstants.h:416-466`, CRLF bytes kept because the HMAC signs them), the read family, `insertMacro`/`writeShortcuts` (**read-modify-write of `<Macros>` only**, plus the `_shortcutsOnDiskHmac` recompute at the reference's `:5105`), `getFileContent`/`writeFileContent` (the ✅31 `NppCommon.cpp:717-` pair — the raw bytes the digest covers, no encoding conversion), `writeShortcutsXmlHMACConfig` and the `config.xml` chapter, and the port seam `setShortcutModified(bool)`.
- **`NppRunMacroDialog.{h,mm}` (97 + 402)** — the modeless dialog: the macro popup (the chain's name while the recorder holds one, then every saved macro), Run / Run-until-EOF with the reference's grey-out of the `times` label, the 4-character digit field, Run → `runMacroFromDialog`. `_times`/`_macroIndex` are members (kept between showings) and `doDialog` re-runs `initMacroList` every time (issue #4526).
- **`NppShortcutDialog.{h,mm}` (87 + 432)** — the modal `IDD_SHORTCUT_DLG` popup over a `Shortcut&`: `runModalForWindow:` → 0 (OK) / −1 (Cancel), the name field (editable for a `MacroShortcut`, which sets `_canModifyName`; `EM_SETREADONLY` → `setEditable:NO` is the other case, `:545-546`), CTRL/ALT/SHIFT, the key list, the "This will disable the accelerator" line, and OK gated by `isValid() && (textlen > 0 || !_canModifyName)`. The `CONFLICT FOUND!` label is built and hidden — `updateConflictState` is Phase 45.
- **The dispatcher (`:7477` `_rebuildMacroMenuDynamicRegion:`, `:12921`-`13209`)** — `runMacroDialog`, `shortcutsXmlIntegrityOk` (the three branches, each opening shortcuts.xml read-only **and switching to it**, the `MessageBox` → `shortcutsXmlWarningHandler` seam / `NSAlert`), `runMacroFromDialog` (the `WM_MACRODLGRUNMACRO` loop verbatim: `times >= 0` vs the EOF direction loop, `docs4EndUA`, the scratch-view `SCI_ENDUNDOACTION` sweep), `addCurrentMacro` (`:13121`, the `MacroShortcut` at `ID_MACRO + n`, the menu row, `setShortcutDirty`), `validateShortcutsXml` (`:13174`), `updateMacroAccelerators` (`:13195`) + `accelFromKeyCombo`/`dynamicAccels` (`:244`/`:258`), the `ID_MACRO`-range dispatch behind the gate (`:4259`), and the quit tail `writeShortcuts` → `writeShortcutsXmlHMACConfig` → `saveConfig_xml` (`:12209-12230`, the reference's exit order).
- **Live, not new:** the Macro menu's 5 rc items and `Run a Macro Multiple Times…` were already there with ✅14/✅43 enablements; `IDM_MACRO_SAVECURRENTMACRO` and `IDM_MACRO_RUNMULTIMACRODLG` stopped being stubs, and the Run menu's `Validate shortcuts.xml` (a Phase-11 rc row with no handler) got its body.
- **QA hook `NPP_QA_PHASE44=menu|runmacro|runeof|shortcut`** — the open Macro menu, the dialog over a recorded chain, the same dialog in EOF state, the save popup.

**Lessons this phase:**
1. **`-[NSPopUpButton addItemWithTitle:]` de-duplicates; `CB_ADDSTRING` does not.** The key list is indexed in lockstep with `oemVkUsedIDs`, so a collapsed duplicate title slides every later row off its virtual key. Rows go into `[[popup menu] addItemWithTitle:action:keyEquivalent:]` instead.
2. **`0` is both "no such key" and `kVK_ANSI_A`.** `macKeyForVk` answers 0 for a `VK_*` with no Mac key, and 0 is also a real keycode — translating it named every unmapped row `a` and inflated the list from 102 rows to 152. The reference's `MapVirtualKeyW` answers 0 for a key with no character, and the empty name hides the row; the port has to say so explicitly.
3. **A menu without a delegate never updates.** The Macro menu's dynamic region is rebuilt from `menuNeedsUpdate:`, which AppKit only sends to `menu.delegate` — `_buildMacroMenu` must set it (the File menu already did). The first symptom was an `NSRangeException` from `itemArray[i]` past the end: ObjC raises unwind out of the whole suite block and AppKit's Apple-event handler swallows it, so the app simply went idle and never printed a summary line.
4. **The reference's Macro menu ends in a bare separator, on purpose-by-accident.** `InsertMenu(_hMacroMenu, macroPosBase - 1, MF_BYCOMMAND, IDM_SETTING_SHORTCUT_MAPPER_MACRO, 0)` can never match — that command is not in the Macro popup — so the "Modify Shortcut / Delete Macro…" row never appears and only the separator does. Reproduced verbatim rather than "fixed".
5. **Accelerator precedence is asymmetric.** `TranslateAccelerator` walks the table in build order, so dispatch finds the *static* row first while the menu shows the *dynamic* one; the port keeps the same asymmetry (static first for dispatch, dynamic first for display), which is why two macros saved with Ctrl+Alt+K both look bound and only the first runs.
6. **The gate is a state machine, not a check.** `_shortcutsXmlHmacInConfig` is seeded at load only when shortcuts.xml was just generated (`Parameters.cpp:1699`); for a file that already existed the gate trips on every saved-macro run until the user picks Validate. And `writeShortcuts` updates `_shortcutsXmlHmacInConfig` but leaves `_shortcutsOnDiskHmac` at the load-time digest, so **saving a macro makes the file look tampered until the next start** — asserted as a reference quirk, not patched.
7. **A tripped gate steals the view.** Both failing branches `doOpen(..., readOnly) + switchToFile`, so a test that exercises them must remember the buffer id and switch back — and it must not assume the caret is still in its own document afterwards.
8. **`SCI_LINEDOWN` keeps the column, so a "prefix each line" macro drifts.** Play it three times over `aaa\nbbb\nccc\n` and the X lands at columns 0/1/2 and the third pass wraps onto the empty last line (`Xaaa\nbXbb\nccXc\nX`). That is Windows' behaviour too; the suite asserts the drift rather than a tidier result.
9. **ObjC blocks capture the object, not the variable.** `disp.shortcutsXmlWarningHandler` keeps the first `warnings` array for its whole life; resetting the local variable to a fresh array leaves the block writing into the old one. `removeAllObjects` is the only reset that works.
10. **Win32 checkbox widths are not NSButton widths.** The rc's 33/28/35 DLU frames truncate CTRL/ALT/SHIFT on macOS; the port's convention (`sizeToFit`, keep the rc origin and height) fixes it, and the two `+` separators are then centred in the gaps that leaves — the same rule the rc used.

**Verification:**
- Build: **zero errors / zero warnings** (`xcodegen generate` re-run for the four new `NppCore` files and the two new app sources).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 1583 ✅` (**127 new Phase-44 checks**, baseline 1456→1583, in 13 sections + a full state restore): the VK name table (`nbKeys == 174`, the hidden rows, the `getKeyStrFromVal` fallback), the `Shortcut` model (`isValid`, `isKeyUsed`, `toString`, `setName`), HMAC + raw file IO (a fixed digest, `""` GUID, the byte round trip), `DynamicMenu` (top-level vs `FolderName` counts, `clearMenu`, the separator rows), the `shortcuts.xml` bootstrap + read (a fixture with every shape: `FolderName` submenus, `ItemText`, `MenuEntryNameHtml`, the old-macro CR fold, a `<Macro>` with no `Key`, a `Key="0"` row) + write (the unmodified-model bail, the read-modify-write leaving the foreign sections intact, the tampered-file quirk), the `config.xml` HMAC chapter, the gate's three branches + `validateShortcutsXml`, the Macro menu's dynamic region (the 5 rc rows, the `posBase - 1` separator, `ID_MACRO + n` rows, the trailing separator, the accelerator), `addCurrentMacro` through the popup seam (Cancel changes nothing; OK appends the model + the menu row + the dirty flag + `_recordingSaved`), the Shortcut popup (row count = `oemVkUsedIDs.size()`, `None`/F1 rows, the OK gate, the modifier/key handlers, Cancel vs OK results), the Run-a-Macro dialog (the list + the `#4526` reload, the radio/EOF state, Run 3 times, the one-undo-action sweep, run-until-EOF, the empty-list bail) and the `ID_MACRO` range (out-of-range no-op, the gate in front of a saved macro, playback by id). Stable over 3 consecutive runs.
- Screenshots: `qa/phase44/01-menu|02-runmacro|03-runeof|04-shortcut.png` — `01` the Macro menu open: the 5 rc items (Stop Recording/Playback/Save Current Recorded… greyed at boot), the separator, **Trim Trailing Space and…** from the freshly generated shortcuts.xml, and the reference's trailing bare separator; `02` the dialog over a recorded chain — "Run" selected, the times field live, the chain + the saved macro in the popup; `03` the same dialog with "Run until the end of file" and the times label greyed to `disabledControlTextColor`; `04` the Shortcut popup — the empty editable name field, CTRL/SHIFT/ALT staggered with the two `+` separators, `None` in the key list, and OK disabled (the name is empty while `_canModifyName` is set, and no key is chosen).
- Disk: reference repo `git status --porcelain` clean; all port instances quit after verification.

**Decisions locked:** the key model is the **Windows VK code space** (shortcuts.xml is a shared file), with the macOS step being only the display-name mapping and the VK→Cocoa accelerator conversion; `Shortcut` stays split model (`NppCore/NppShortcut`) vs popup (`NppShortcutDialog`) because the reference's `Shortcut : StaticDialog` cannot survive the port; `updateConflictState`/`NPPM_INTERNAL_FINDKEYCONFLICTS` are **Phase 45** (the label exists, hidden); `writeShortcuts` owns only `<Macros>`/`<ScintillaKeys>` and read-modify-writes them so a Windows-written file's other chapters survive byte-intact (a documented port difference from the reference's five rebuilt sections); the gate's `MessageBox` goes through the `shortcutsXmlWarningHandler` seam with `NSAlert` as the default, so the suite can assert all three branches without a modal loop; `NppParameters::setShortcutModified(bool)` is a **port seam** (the reference's `setShortcutDirty` only ever sets); the Macro menu's dynamic region is rebuilt from `menuNeedsUpdate:` — the same seam the Run menu's user commands will use in Phase 57.

**Known gaps (by design):** the Shortcut Editor (`ShortcutMapper`, the grid, conflict detection, editing/deleting a saved macro's name and key — Phase 45); `ID_USER_CMD`/`Validate shortcuts.xml`'s sibling `Run…` dialog and the Run menu's dynamic region (Phase 57); the `ScintillaKeys` chapter's own editor (Phase 45); localization of the two `Security Warning` strings and the menu labels (Phase 58, the English defaults are in place); dark-mode `WM_CTLCOLOR*` equivalents (Phase 55).

## Phase 45 — Shortcut Editor (conflict detection, Mac key equivalents) ✅ (2026-11-27)

**Goal:** let every binding in the program be read, re-bound, cleared and deleted from one dialog, with the same conflict answers and the same `shortcuts.xml`. Windows sources: `WinControls/Grid/ShortcutMapper.h:33-113` + `ShortcutMapper.cpp:42-57` (`initTabs`), `:85-220` (`getTabString`, the grid's colour table, the two conflict strings), `:222-303` (the filter), `:305-545` (`fillOutBabyGrid`), `:546-643` (the resize + `EXTENDLASTCOLUMN`), `:726-764` (`TCN_SELCHANGE`), `:766-785` (`NPPM_INTERNAL_FINDKEYCONFLICTS`), `:822-943` (Clear), `:945-1101` (Modify), `:1103-1326` (Delete + the row's context menu), `:1328-1387` (`BGN_ROWCHANGED`), `:1422-1615` (`findKeyConflicts`) + `ShortcutMapper.rc:26-42` (`IDD_SHORTCUTMAPPER_DLG`, 450×353 DLU) + `WinControls/Grid/BabyGrid.cpp:40-110` (the control's state), `:255-290` (`CalcVisibleCellBoundaries`), `:455-549` (the per-cell paint), `:2714-2745` (`WM_SETFOCUS`/`WM_KILLFOCUS`) + `WinControls/shortcut/shortcut.cpp:518-533` (`updateConflictState`), `:709-838` (`Accelerator::updateShortcuts`), `:840-868` (`Accelerator::updateFullMenu`), `:1122-1148` (`ScintillaAccelerator::updateKeys`), `:1176-1245` (the Scintilla popup's list editors) + `shortcut.h:107-135` (`KeyCombo`, `keyTranslate`) + `shortcut.rc:25-42`/`:45-66` (`IDD_SHORTCUT_DLG`, `IDD_SHORTCUTSCINT_DLG`) + `Parameters.cpp:103-514` (`winKeyDefs`, 369 rows), `:535-645` (`scintKeyDefs`, 100 rows), `:2979-2988` (`initMenuKeys`), `:5018-5107` (`writeShortcuts`) + `NppCommands.cpp:3502-3512` (the three `IDM_SETTING_SHORTCUT_MAPPER*` commands) + `NppBigSwitch.cpp:1955-1975` (the detached probe session) and `:1047` (`NPPM_INTERNAL_PLUGINSHORTCUTMODIFIED`) + `Notepad_plus.cpp:740-776` + `:7466-7468` (the startup order: the name fills → `updateCommandShortcuts` → `Accelerator::init` → `ScintillaAccelerator::init` → `updateFullMenu`).

**What was built:**
- **The two shipped tables (`NppCore/include/NppShortcutDefs.h` 594)** — `winKeyDefs` (369 rows, 119 of them keyed) and `scintKeyDefs` (100 rows) **verbatim**, names, `L` strings and the `CTRL`/`ALT`/`SHIFT` triples included: the row index of `winKeyDefs` is the accelerator table's row and the row order of `scintKeyDefs` is Scintilla's priority order, so neither may be re-sorted. `NppParameters::initMenuKeys`/`initScintillaKeys` (`Parameters.cpp:5062`/`:5103`) build the five model lists from them, and the 100 Scintilla rows fold into **96** map rows because four commands (`SCI_UNDO`, `SCI_REDO`, `SCI_NEWLINE`, `SCI_DELETEBACK`) ship with a second combination.
- **The model (`NppCore/include/NppShortcutMapper.h` 244 + `NppCore/src/NppShortcutMapper.cpp` 1072)** — the whole decision surface of the dialog, UI-free: `GridState` + the five tabs, `initTabs`/`getTabString`, the filter (lower-cased, space-split, AND semantics, `_shortcutIndex` back-mapping), `fillOutGrid` (the row matrix, the header, the conflict-marker set, the per-tab `_lastHomeRow`/`_lastCursorRow`), `findKeyConflicts` (the scan of all five tables with the reference's `itemIndexToTest` "don't catch oneself" skip, the `\r\n`-joined location list, the two stock strings — `L"No conflicts . . ."` is the *editing* line), `findKeyConflictsForCombo` (the popup's live probe), Clear / Modify / Delete with their per-tab index bookkeeping, the three button predicates, the context-menu enablements, and the `NppShortcutMapperHost` seam for the five platform services (`updateShortcuts`, `updateScintillaKeys`, `pluginShortcutModified`, `localize`, `confirmDelete`).
- **The shell (`Sources/App/NppShortcutMapperDialog.{h,mm}` 200 + 1406)** — the 450×353-DLU dialog at 1.5 pt/DLU (675×529.5 pt content), the `SysTabControl32` strip → `NSSegmentedControl` with the five tab titles, the BabyGrid control → a view-based `NSTableView` that paints like BabyGrid: the row-number gutter in `COLOR_BTNFACE`, three columns on the menu tabs and two on Scintilla, `RGB(255,130,120)`/`RGB(244,10,20)`/`RGB(230,194,190)` marker colours, the cursor row in its focused (`highlightcolor` + white text) and unfocused (`RGB(200,200,200)` + black text) variants, the row's own bottom line and column separators, `makeColAutoWidth` + `EXTENDLASTCOLUMN` measured on the real text, `setLastView` scroll-and-select, `BGN_CELLDBCLICKED`/`BGN_CELLRCLICKED`/`BGN_DELETECELL`/`BGN_ROWCHANGED`; the read-only multiline info box, the filter row with its ✕ button, the four rc buttons at their DLU frames, the row's Modify/Delete/Clear context menu, `Esc` → `IDCANCEL`, and `VK_DELETE` → fn+⌫ (key code 117).
- **The Scintilla-commands popup (`Sources/App/NppScintillaKeyDialog.{h,mm}` 132 + 615)** — `IDD_SHORTCUTSCINT_DLG`: the read-only name, the key list, the CTRL/ALT/SHIFT + key scratch, the `IDC_LIST_KEYS` list with its Add / Apply / Remove editors for a command that carries several combinations, the "This will remove shortcut from this command" warning, the Add/Apply/Remove/OK enablement rules (`validateDialog`, `:1187-1210`) and the `toKeyDef` conversion that feeds `SCI_ASSIGNCMDKEY`.
- **The "Shortcut" popup's conflict probe (`NppShortcutDialog.{h,mm}` 128 + 502)** — `updateConflictState` is no longer a hidden label: `conflictProbe` answers from the editor's five tables (and writes the locations into the editor's info box), `NppDetachedConflictProbe` is the reference's other parent (`NppBigSwitch.cpp:1955-1975` — a private `ShortcutMapper` that exists only while a probe session is open, testing against every row with `itemIndexToTest = (size_t)-1`), and the `IDOK`/`IDCANCEL` cleanup message ends the session. Both popups take the probe in their **initializer**, because `WM_INITDIALOG` probes before the caller gets the window back.
- **The accelerator layer (`NppCommandDispatcher.mm:281-620`, `:13451-13553`)** — one runtime table (`accelTable()`) rebuilt row by row from the model by `rebuildAccelTable()` in the reference's build order (`winKeyDefs` rows → macros → user commands → plugin commands): a row still on its shipped default uses the curated `kAccels` entry (`defaultAccelForRow`), a re-bound row goes through `accelFromKeyCombo`, a cleared row is simply absent. `NppAccel` carries the `vk` so the dispatcher can fold a shifted main-row key (`nppUnshiftMainRow`: ⌘⇧1 is what ⌘! arrives as). `updateAccelerators` is `Accelerator::updateShortcuts`, and `refreshMenuAccelerators` is `updateFullMenu`'s Tier-2 form — it re-applies or clears `keyEquivalent`/`keyEquivalentModifierMask` over `shortcutRowCmds()` and skips unchanged values, so a cleared row loses its menu text suffix and a re-bound row replaces it. `updateScintillaKeys` is `SCI_CLEARALLCMDKEYS` + the reverse-order `SCI_ASSIGNCMDKEY` sweep on both views. `NppAcceleratorUpdate()` is the public seam the model's host calls.
- **The write side (`Parameters.cpp:4847-4955`, `NppXml.h:67`)** — `writeShortcuts` now deletes and re-creates all five sections from the model in the reference's order (`InternalCommands`, `Macros`, `UserDefinedCommands`, `PluginCommands`, `ScintillaKeys`), which closes the Phase-44 port difference (it rewrote `<Macros>` only, because the other four were not in the model). Reading all five is what makes the rebuild safe, and `NppXml::saveFileShortcut` is the writer.
- **Live, not new:** the Settings menu's `Shortcut Mapper…` row (an rc item with no handler since Phase 11) opens the editor on the Main-menu tab; the Macro menu's `IDM_SETTING_SHORTCUT_MAPPER_MACRO` row (the row Phase 44 proved the reference's `posBase - 1` quirk leaves orphaned) now opens the Macros tab; the startup tail (`AppDelegate.mm:520-540`) runs the reference's order — `updateCommandShortcuts` → `reloadPluginCmds` → `updateAccelerators` → `updateScintillaKeys`. `IDM_SETTING_SHORTCUT_MAPPER_RUN` is reachable from the model today; its menu row belongs to the Run menu's dynamic region (Phase 57).
- **QA hook `NPP_QA_PHASE45=menu|filter|conflict|macros|scintilla|modify|focused`** — the editor on the Main-menu tab, the same with the filter on, a deliberately clashed pair, the Macros tab over two added macros, the Scintilla tab, the nested "Shortcut" popup, and the grid holding the focus.

**Lessons this phase:**
1. **A raised `NSException` inside a suite silently truncates the method.** A `valueForKey:@"frame"` on an `NSTableColumn` (no such key on the macOS 27 SDK, where `columnWidth:`/`frameOfColumn:` are gone in favour of `rectOfColumn:`/`rectOfRow:`) raised, the raise unwound out of the enclosing method, and the only symptom was that the `EXTENDLASTCOLUMN` stretch and the `tile` never happened. Use the SDK's accessors, and never reach for KVC to read a frame.
2. **AppKit's grid is not BabyGrid's grid.** Trimming the clip in `drawGridInClipRect:` changed nothing on screen — that hook does not own the column separators — and the table draws them down the whole empty area below the last row. BabyGrid strokes each *cell* rectangle (`:504-549`) inside a row loop that stops at `BGHS.rows` (`CalcVisibleCellBoundaries`, `:255-290`), so its grid ends where the data does. The port sets `NSTableViewGridNone` and has the row view stroke its own bottom line and column separators: same ownership, same empty strip under the last row.
3. **`NSTableRowView`'s background hook never fires here, and its `isSelected` is never true.** `drawBackgroundInClipRect:` is not called in this configuration; the row's own `drawRect:` is (134 calls for one paint), so the row's background — the cursor row's `highlightcolor`, the marker's `protectcolor` — goes there with `super`'s drawing left out, since that drawing is the default white row plus the blue selection bar this replaces. `selectionHighlightStyle` is None (the reference has no selection bar), so the cursor test reads the table's selection back through the dialog, and the row view is handed its row number because `NSTableRowView` exposes none.
4. **`NSColor.windowBackgroundColor` is pure white on this OS.** The gutter is `::GetSysColor(COLOR_BTNFACE)` = `RGB(240,240,240)`; the semantic colour does not resolve to that here, so `kGridTitle` is the explicit value. Pixel parity needs the number, not the nearest semantic name.
5. **`GRIDHASFOCUS` is the grid's focus, not the window's.** BabyGrid sets it in `WM_SETFOCUS`/`WM_KILLFOCUS` (`:2714-2745`), and Windows also sends `WM_KILLFOCUS` when the *application* deactivates — so the port's test is "the window is key **and** `firstResponder == _grid`". The rc's first `WS_TABSTOP` is the tab bar (`rc:30`), so `initialFirstResponder` is pinned to the content view and a freshly opened editor shows the cursor row in the no-focus variant — the same thing Windows shows.
6. **A modal popup's first probe runs before the caller can hand it anything.** `WM_INITDIALOG` calls `updateConflictState` (`shortcut.cpp:582`, and `:1273` for the Scintilla popup). Setting the probe after the popup is built means the first probe answers for itself, and the row the user just selected in the editor then reports a conflict with its own key. The probe is an initializer argument now — the reference knows `_hParent` before `doDialog` creates the window.
7. **A transcribed table needs a field-by-field diff, not a read.** Three `scintKeyDefs` names had been silently truncated (`SCI_SELECTAL`, `SCI_CLEARAL`, `SCI_CANCE`) and nothing failed, because those names only appear in the grid's second column. A row-by-row comparison of both tables against the reference (0 differences apart from the `L` prefix) is the only check that catches that class of defect.
8. **There is no such thing as a per-feature accelerator table.** Windows keeps one `HACCEL` rebuilt from every source in a fixed order, so once a row is editable the curated `kAccels` table can no longer be the source of truth — it is only the *rendering of a row that still has its default*. The Phase-44 name of the seam (`updateMacroAccelerators`) said otherwise; it is `updateAccelerators` now, and the table is rebuilt row by row from the model.
9. **`_shortcutIndex` is what lets the probe skip a row.** With the filter on the cursor sits on visible row 1 while its real index is the table's, and `findKeyConflicts` skips `itemIndexToTest` only when the real index matches — so the probe must pass `_shortcutIndex[getSelectedRow() - 1]` (`:773-774`). The suite tripped on the same distinction from its own side: it asserted against a mapper it had built instead of the dialog's live one (`[opened mapper]`).
10. **`VK_DELETE` is fn+⌫ on a Mac keyboard.** The grid's `BGN_DELETECELL` maps to key code 117; plain ⌫ is `VK_BACK`, which the reference's grid does nothing with, so neither does the port (Tier-1).

**Verification:**
- Build: **zero errors / zero warnings** (`xcodegen generate` re-run for the three new sources: `NppCore/src/NppShortcutMapper.cpp`, `Sources/App/NppShortcutMapperDialog.mm`, `Sources/App/NppScintillaKeyDialog.mm`).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 1688 ✅` (**105 new Phase-45 checks**, baseline 1583→1688, in 6 sections + a full state restore): the two tables and the model's starting state (369 / 100 rows, the 100→96 fold, `initMenuKeys`, the `winKeyDefs` order, no two shipped rows sharing a combination), the one accelerator table driven by the model (a default row keeps its curated rendering, `⌘1` is the first `Ctrl+1` row because the numpad row loses to it, `Ctrl+Alt+F` is the documented `⌃⌥F`, the F3 row dispatches on the function key, the `Ctrl+Ins` Copy row has no Mac key, a re-bound row enters the table and the menu item, a cleared row leaves both, the shifted main-row fold, putting the default back restores the curated rendering), the model's five tabs / grid / filter (the tab titles, the per-tab column count and header text, the three button flags, the row's three cells, the lower-cased split, one word and the AND of two, empty words dropped, `_shortcutIndex`, the empty-tab info line), conflicts (the two stock strings, the conflict text's tab / 1-based row / name / combo format, `itemIndexToTest`, an empty combination conflicting with nothing, the Scintilla tab's clash, the popup's live probe writing locations into the info line and the editing line when it finds nothing), Clear / Modify / Delete (the model write-back, the `Accelerator::updateShortcuts` and `ScintillaAccelerator::updateKeys` re-runs, the `<Override>` mark + dirty flag, Clear on an already-empty row still being a change, the Scintilla tab's Clear doing nothing at all, Delete shifting the ids and the Macro menu region with it, a filtered row's real index, `nbItems` before the filter), the shell (the Settings command opening the editor, the tab strip, the rows, the title row, the gutter numbers, the Windows spelling in the Shortcut column, `BGN_ROWCHANGED` writing the info line, the cursor row being the selected row only, `GRIDHASFOCUS` false at open because the tab bar holds the focus, the text colour in both focus states across a real modal session, `WM_KILLFOCUS` via the filter field, the context menu's order and enablements, `EN_CHANGE` + the ✕ button, the filtered row's probe skipping by real index, Modify writing back a changed copy and refilling the grid without losing the view, Cancel not writing back, the Clear button, `TCN_SELCHANGE`, Close → 0, the Macro and Run commands opening their own tabs) and the restore (all five lists, the Macro menu region, the dirty flag and the shipped accelerators back as found). Stable over 3 consecutive runs.
- Screenshots: `qa/phase45/01-menu|02-filter|03-conflict|04-macros|05-scintilla|06-modify|07-focused.png` — `01` the editor on the Main-menu tab: 369 rows, the gray gutter numbered 1…n, `Name / Shortcut / Category`, the selected row in the unfocused cursor variant, the info line "No shortcut conflicts for this item."; `02` the filter field holding `print` — 3 rows survive and the grid refills from row 1; `03` Save re-bound to Save As's `Ctrl+Alt+S` — both rows carry the marker colour and the info line reads `Main menu  |  10   Save As...  ( Ctrl+Alt+S )`; `04` the Macros tab (2 columns) over two added macros plus the built-in `Trim Trailing Space and Save`; `05` the Scintilla tab — 96 rows, 2 columns, no Category column; `06` the nested "Shortcut" popup over Find — the read-only name `Find...`, CTRL checked, `F` in the key list, OK live, and **no** `CONFLICT FOUND!` because the probe skips the row being edited; `07` the same editor with the grid as first responder — the cursor row in `RGB(0,0,128)` with white text.
- Disk: reference repo `git status --porcelain` clean; all port instances quit after verification.

**Decisions locked:** the reference's `ShortcutMapper` splits into `NppCore`'s `NppShortcutMapper` (every decision, UI-free) and `NppShortcutMapperDialog` (the AppKit shell that renders the matrix and forwards clicks), with the dialog holding the mapper as a `MapperHost : NppShortcutMapperHost` member — the reference's one object that is both dialog and logic cannot survive the port (Tier-2); the **accelerator table is data derived from the model**, rebuilt row by row, and the curated `kAccels` table is only the rendering of a row that still has its shipped default; `refreshMenuAccelerators` is the Tier-2 form of `Accelerator::updateFullMenu` (Windows rewrites the item string with `ModifyMenu`, the port sets the two properties and skips unchanged values); the grid lines are drawn by the row view, not by `NSTableView`'s grid; `gridHasFocus` is window-key + `firstResponder == _grid`; the nested popups take their conflict probe in the initializer (the first probe belongs to `WM_INITDIALOG`); `modifyPopupHandler` (the editor's seam for suite + QA) is deliberately not the dispatcher's Phase-44 `shortcutPopupHandler` — one is the editor's row, the other is the Macro menu's; the Shortcut column keeps the **Windows spelling** (`Ctrl+Alt+S`) like the reference, with the Mac rendering living only in the accelerator table and the menus; `<PluginCommands>` is rebuilt from a list that is still always empty (the plugin loader owns it in Phase 59+), so a Windows-authored entry there is dropped on save exactly as on a Windows install without that plugin.

**Known gaps (by design):** the Run menu's dynamic region and its `Modify Shortcut` row for `IDM_SETTING_SHORTCUT_MAPPER_RUN` (Phase 57); `NPPM_INTERNAL_PLUGINSHORTCUTMODIFIED`'s plugin-manager notify and the Plugin-commands tab's contents (Phase 59-60); the dialog's localization (`getShortcutMapperLangStr`, the two message boxes, the conflict strings) = Phase 58 — `localize()` answers with the English defaults today; dark-mode `WM_CTLCOLOR*` equivalents for the grid's colour table (Phase 55); `NativeLangSpeaker`'s RTL layout (the reference's `doDialog(isRTL)`) is not ported; the grid's cell-editing affordances BabyGrid exposes but the dialog never uses (scrollbars-as-cell-drag, `BGN_BEGINEDIT`) stay unported; the tab-order of the four buttons on macOS (the rc's first `WS_TABSTOP` is the tab bar) is documented rather than matched key-by-key.

---

## Phase 46 — Document List panel ✅ (2026-11-28)

**Goal:** show every open document of both views in one dockable list — name/ext/path columns, status icons, per-document colours, group bands per view, header sorting, the columns + multi-file popups — with the same list semantics and the same `config.xml` attributes. Windows sources: `WinControls/VerticalFileSwitcher/VerticalFileSwitcher.h:36-161` + `.cpp:42-681` (`initPopupMenus`, `run_dlgProc`, `NM_RCLICK` `:371-409`, `WM_CONTEXTMENU` `:499-509`, `WM_COMMAND` → `popupMenuCmd` `:511-583`, the `HDN_ENDTRACK`/`HDN_DIVIDERDBLCLICK` resizers `:438-460`, `ListViewCompareProc` `:52-68`, `setHeaderOrder` `:620-657`, `updateHeaderArrow` `:658-680`, `startColumnSort` `.h:99-118`, `reload` `.h:106-109`, `updateTabOrder` `.h:111-115`) + `VerticalFileSwitcherListView.h:63-107` + `.cpp:42-522` (`initList` `:115-196`, `add` `:360-401`, `newItem` `:238-246`, `closeItem` `:333-339`, `activateItem` `:341-358`, `setItemIconStatus` `:248-292`, `setItemColor` `:294-316`, `getFullFilePath` `:318-331`, `getBufferInfoFromIndex` `:222-236`, `find` `:436-455`, `resizeColumns` `:467-498`, `getSelectedFiles` `:500-522`) + `VerticalFileSwitcher.rc` (`IDD_DOCLIST_DLG`, a 1×1 dialog whose only child is the `SysListView32`) + `Notepad_plus.cpp:7619-7671` (`launchDocumentListPanel`), `:6018-6044` (`getTaskListInfo`), `:6950-7075` (the `notifyBuffer*` fan-out), `:4954` (the `closeItem` in `loadBufferIntoView`'s replace branch), `:5260` (`setItemColor`) + `NppIO.cpp:508-510` (the `newItem` in `doOpen`), `:929/:944/:947` (the three `closeItem` calls in `docClose`) + `NppCommands.cpp:1128-1170` (`IDM_VIEW_DOCLIST` + `IDM_VIEW_SWITCHTO_DOCLIST`) + `NppBigSwitch.cpp:774` (the `DOCORDERCHANGED` sink), `:2654-2655` (the style colours), `:3822` (`NPPM_INTERNAL_DOCLIST` reload) + `TabBar.cpp:1938` (the `DOCORDERCHANGED` post inside `exchangeTabItemData`) + `Parameters.cpp:7005-7016`/`:8144-8158` (the five `fileSwitcher*` MISC attributes).

**What was built:**
- **The panel (`Sources/App/NppDocListPanel.{h,mm}` 288 + 1806)** — the whole control in one class, mirroring the reference's own class pair (`VerticalFileSwitcher` = shell + popup + sort, `VerticalFileSwitcherListView` = the item list). The `SysListView32` (report view, `LVS_EX_FULLROWSELECT | LVS_EX_LABELTIP | LVS_EX_GROUPVIEW | LVS_EX_BORDERSELECT`, `:80-92`) becomes a view-based `NSTableView` with `selectionHighlightStyle` None — **no blue selection bar**, the reference's `LVS_EX_BORDERSELECT` means the selected row only ever shows a dotted focus rectangle (hot rows get a 1 pt `controlTextColor` frame, matching the `LVN_HOTTRACK` tracking-area reimplementation). The row model keeps the LVITEM fields (`_nameText`, `_iImage`, `_extText`, `_pathText`) **separate from the `TaskLstFnStatus` payload** so the reference's split quirks survive verbatim: `add()` stores `_status 0` / `_docColor -1` / `_docIndex 0` in the payload while the icon shows the real status (`:366-382`); `setItemIconStatus` rewrites the name from `Buffer::getFileName()` (no directory) while `initList` builds it from the full path, and it never touches the payload's `_status` — the record stays 0 until a `reload()`; `getFullFilePath` keeps the `i > nbItem` bound (not `>=`) and answers empty for the one-past row instead of throwing. `activateItem` selects via `currentView()` — the reference ignores the view argument (`Notepad_plus.cpp:7069`).
- **The group bands (Tier-3)** — `LVS_EX_GROUPVIEW` with the two `LVGROUP`s (`LVGS_NORMAL` + `LVGS_COLLAPSIBLE`, `LVITEM`'s `iGroup`) becomes empty-title `NppDocListDisplayItem`s interleaved into the same table: a band row (bottom separator + collapse chevron, click toggles, height `kDlGroupHeight`), then its view's document rows; an empty view draws no band at all. uxtheme paints the real group header text; the port documents the delta (the reference's `L"MAIN VIEW"`/`L"SUB VIEW"` group titles are not drawn — the band is a separator + chevron).
- **The columns + sort** — `initList`'s column half builds Name / `Ext.` / `Path` from the `NppGUI` flags; `setHeaderOrder` cycles NONE→UP→DOWN→UP (the reference reads `_lastSortingColumn` **after** the call, and `-headerClicked:` reproduces that order), `ListViewCompareProc`'s `lstrcmp` (case-sensitive code-unit compare, negated for DOWN) is the `compareRow:withColumn:` comparator, `updateHeaderArrow` maps to `NSTableColumn.sortDescriptorPrototype` + `sortDescription`, and `startColumnSort` runs from `reload` like `VerticalFileSwitcher::reload` (`.h:106-109`). `updateTabOrder` (`.h:111-115`) rebuilds only while the direction is NONE — the sort survives tab drags.
- **The two popups** — the header right-click `WM_CONTEXTMENU` menu (`Ext.` / `Path` / separator / `Group by View`, check marks = the NOT-without flags, `:541-549`) and the >1-selected `NM_RCLICK` menu (`Close Selected files` / `Close Other files` / `Copy Selected Names` / `Copy Selected Pathnames`, `:517-549`), both through `popUpMenuPositioningItem:` (the `TrackPopupMenu` TPM_LEFTALIGN equivalent); `popupMenuCmd` flips the `NppGUI` field then `reload()`s. The `IDM_DOCLIST_FILESCLOSE`/`CLOSEOTHERS`/`COPYNAMES`/`COPYPATHS` commands (`NppCommands.cpp:1178-1240`) dispatch through the same `popupMenuCmd`-equivalent handlers, with `buf2Clipboard` inlined for the two copy commands.
- **The launch + docking (`NppCommandDispatcher (DocumentList)`)** — `launchDocumentList` is `launchDocumentListPanel` (`:7619-7671`): lazy create, `initPanel` (the `init(hInst, hParent, hImgLst)` hop — see lesson 1), dock LEFT (`DWS_DF_CONT_LEFT`), the panel title + close button, `DWS_ICONTAB` from `Resources/docList/doclist-panel.png` (converted from `IDR_DOCLIST_ICO` by `tools/convert_doclist_icons.py`), the editor's default colours fed in (`:7668-7670`), then `display`. `IDM_VIEW_DOCLIST` toggles + checks the menu/toolbar item (`NppCommands.cpp:1128-1170`), `IDM_VIEW_SWITCHTO_DOCLIST` docks + grabs focus; `validateMenuItem:` keeps the check honest.
- **The notification fan-out** — every reference call site is live: `doOpen` → `newItem` (`NppIO.cpp:508-510`); `docClose` → `closeItem` at the three `:929/:944/:947` sites (via the VM's `docListCloseItemHook` at both `doClose` sites); `loadBufferIntoView`'s replace branch → `closeItem` (`Notepad_plus.cpp:4954`); `notifyBufferActivated` → `activateItem` with the `currentView()` quirk; `notifyBufferChanged` → `setItemIconStatus` **before** the `!mainActive && !subActive` early-out (the reference posts it unconditionally, `:6963-6965`); `TAB_COLOUR` → `setItemColor` unconditionally, even for a null buffer (`:5260`); `NPPM_INTERNAL_DOCORDERCHANGED` → `updateTabOrder`, fired from the new optional `NppTabBarView` delegate `tabBarDidReorderTabs:` (the `exchangeTabItemData` internal post, `TabBar.cpp:1938`) at the live-drag / wheel / drop sites, plus the `tabToStart`/`tabToEnd` loops, `TAB_MOVEFORWARD`/`BACKWARD`, `doSort` and the Windows-Dialog `WDT_SORT` — the rotation loops call it once after the rotation instead of once per swap (documented Tier-2 equivalence); `NPPM_INTERNAL_DOCLIST` reload on the session load; `WM_DWMCOMPOSITIONCHANGED`-era style colours on the theme refresh (`NppBigSwitch.cpp:2654-2655`).
- **The five parameters (`NppGUI` + MISC)** — `_fileSwitcherWithoutExtColumn`, `_fileSwitcherExtWidth` (50), `_fileSwitcherWithoutPathColumn`, `_fileSwitcherPathWidth` (50), `_fileSwitcherDisableListViewGroups`; read (`Parameters.cpp:7010-7016`) and written (`:8151-8155`) with the same attribute names and `getBoolAttribute`/`intAttribute` fallbacks, so a Windows-authored `config.xml` round-trips unchanged.
- **QA hook `NPP_QA_PHASE46=open|collapsed|sorted|columns|multifile`** — the panel over the fixture trio (`alpha.cpp`, `beta.txt`, `gamma.md` + the dirty boot doc): the open list, the collapsed band, the Name-column sort, the columns popup and the multi-file popup over two selected rows.

**Lessons this phase:**
1. **The reference's `new X` + later `init(...)` split is load-bearing.** `launchDocumentListPanel` news the panel (constructor only), *then* calls `init(hInst, hParent, hImgLst)`, and only that second hop's `WM_INITDIALOG` runs `initList` — by which time the caller has wired everything the list build reads. Building the UI inside `-init` made the first `initList` read `docTab`/`nonDocTab` through a still-unwired `viewManager` and crashed at `nbItem()`. The port splits the same way: `-init` stores state, `-initPanel` (called by the dispatcher after `viewManager`/`docking`/`dispatcher` are set) builds the interface, the popups and the first list.
2. **A raised `NSException` inside a launch-time suite can look like a hang.** The table's delegate methods indexed `_displayList[row]` unguarded; AppKit re-consults `isGroupTableRow:`/`heightOfRow:`/`rowViewForRow:` for rows its cached count still believes in during a reload race, raised `NSRangeException`, and the raise unwound into the AppleEvent/launch machinery — the suite simply stopped mid-method with the main thread idle in the event loop. Guard every data-source index; the reference's ListView control simply never paints a missing item.
3. **`closeItem` lives in `docClose` only — the low-level `removeBufferFromView` never touches the panel.** The reference's three calls are `NppIO.cpp:929/:944/:947` (inside `docClose`) plus the `loadBufferIntoView` replace branch; a buffer removed behind `docClose`'s back leaves a stale row on Windows too. The port's suite-hygiene restore deliberately uses that low-level path, so the panel can legitimately hold stale rows when the QA act runs — the act documents that and re-syncs with `reload()` as test staging, not product behaviour.
4. **`DOCORDERCHANGED` is posted from inside `exchangeTabItemData`** (`TabBar.cpp:1938`, before the `setActiveTab` tail), so *every* tab swap — live drag, wheel move, drop, the `tabToStart`/`tabToEnd` loops, `TAB_MOVE*`, `doSort` — refreshes the list. A delegate that only fires on user-visible drops loses rows; the port fires `tabBarDidReorderTabs:` at all three `exchangeTabItemData` sites in the tab-bar view.
5. **The payload and the cells are different animals.** `add()`'s `TaskLstFnStatus` carries `_status 0`, `_docColor -1`, `_docIndex 0` while the LVITEM's image shows the real status; `setItemIconStatus` updates the cells + `_fn` but never the payload; only `initList` (via `getTaskListInfo`) fills the payload. A row model that merges the two fields fails the reference's own quirks — the port keeps `_rows[i]._tlfs` and `_rows[i]._nameText/_iImage/_extText/_pathText` as separate storage and each writer touches exactly what the reference's writer touches.
6. **Suite checks must be relative to the tab count the suite starts with (`nb0`).** Earlier phases' suites leave clean fixture tabs open (the hygiene restore runs after the last suite), so absolute counts like `nbItem == 3` pass in isolation and fail in the full run. Every p46 check counts from `nb0`.
7. **`getFullFilePath`'s bound is `i > _items.size()`, not `>=`** (`:320`) — the index equal to the count reaches `_items.at(i)` and would throw on Windows; the port keeps the bound verbatim and answers empty for that one-past row (the tooltip control simply never asks for it).

**Verification:**
- Build: **zero errors / zero warnings** (`xcodegen generate` re-run for `NppDocListPanel.{h,mm}` + the `Resources/docList` resource entry).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 1732 ✅` (**44 new Phase-46 checks**, baseline 1688→1732, in 12 sections + a full state restore): the lazy launch + the menu/toolbar check + the second-launch guard, `initList`'s row build + the `_currentIndex = 0` quirk, `newItem` through `doOpen` + the `add()` payload quirks + the name/ext split, `setItemIconStatus`'s icon-vs-payload split across dirty→clean, `getFullFilePath` + the one-past bound, `closeItem` through `fileClose`, the multi-selection + `getSelectedFiles` reverse order, the header sort cycle (UP's ordinal order, the DOWN flip, the NONE-reset through `updateTabOrder`'s guard, the tab-colour rows keeping their payload), the group bands' collapse + the collapsed display count, the column toggles + the width persistence, the five MISC attributes' read-modify-write, the toggle + `IDM_VIEW_SWITCHTO_DOCLIST`, and the restore (all five flags, the panel state and the tabs back as found). Stable over 4 consecutive runs.
- Screenshots: `qa/phase46/open|collapsed|sorted|columns|multifile.png` — `open` the four rows with the dotted focus rectangle on row 0 (`_currentIndex = 0`), the red unsaved glyphs on the dirty `new 1` + `beta`, blue saved glyphs on `alpha`/`gamma`, the band separator + chevron under the header; `collapsed` the band alone (display count 1); `sorted` alpha → beta → gamma → `new 1` after one Name-column click; `columns` the `✓ Ext.` / `Path` / `✓ Group by View` popup; `multifile` the four-item menu over two dotted rows.
- Disk: reference repo `git status --porcelain` clean; all port instances quit after verification.

**Decisions locked:** the panel lives entirely in `Sources/App/NppDocListPanel.{h,mm}` (no `NppCore` model split) — the Phase-45 `NppFunctionListPanel` precedent, the list has no UI-free decision surface worth extracting beyond what the row model already is; the group bands are interleaved display rows in the one table (not `NSBox`/section headers) because the reference's collapse hides *items*, not a container; the bands draw separator + chevron only (Tier-3 delta vs the uxtheme `EVP_GROUPHEADER` text); no blue selection anywhere (`LVS_EX_BORDERSELECT`); `getIndividualTabColor(docColor, dark, false)` fills the row background per reference `CustomizeToolbar` semantics; `NppDlIsThemeDark()` is a stub returning NO — the dark branches are inert until Phase 55; the rotation loops (`tabToStart`/`tabToEnd`) call `updateTabOrder` once after the rotation instead of once per swap (Tier-2, documented); the reference's `activateItem` `currentView()` quirk is kept, not fixed.

**Known gaps (by design):** `NPPM_SHOWDOCLIST` / `NPPM_ISDOCLISTSHOWN` / `NPPM_DOCLISTDISABLEEXTCOLUMN` / `NPPM_DOCLISTDISABLEPATHCOLUMN` (the plugin API) land with the plugin phase (59+); `docList2Columns` / `keepDocListOnTop` / the tree-mode panel do not exist at this reference commit and are not ported; the dark-mode group band + `NPPM_INTERNAL_REFRESHDARKMODE` colour refresh (Phase 55); the panel title/menu strings are English — `NativeLangSpeaker` localization is Phase 58; the tooltip is the native `NSToolTipManager` hop rather than `LVN_GETINFOTIP`'s lazy text pull (Tier-4, same text).

**Reference-document disclosure:** probing the reference app earlier in this phase's research changed its unsaved scratch buffer from 179 chars / 13 lines to 172 chars / 12 lines (nothing was ever saved to disk; the Save-As dialog was dismissed via its close button, and the reference repo's `git status --porcelain` is clean).

## Phase 47 — Folder as Workspace panel ✅ (2026-11-29)

**Goal:** show the on-disk structure of any number of root folders in one dockable tree — live-watched roots, the three tool buttons, the four node-type popups, expand-state persistence — with the same scan, sort, guard and persistence semantics and the same `config.xml` `<FileBrowser>` chapter + session embed. At this reference commit there is **no `FolderAsWorkspace` module** — the "Folder as Workspace" menu entries and the View panel open the **File Browser** control; the port's class carries the user-facing name (`NppFolderAsWorkspacePanel`), the model carries the reference's (`FileBrowserRootsInfo`, `IDM_FILEBROWSER_*`). Windows sources: `WinControls/FileBrowser/fileBrowser.h:28-220` + `.cpp:42-1936` (`splitFileName`/`isRelatedRootFolder` `:95-130`, the tool buttons `:313-329`, `initPopupMenus` `:408-456`, `selectItemFromPath` `:458-495`, `FB_CMD_AIMFILE` `:497-504`, `getNodePath` `:514-546`, `getNodeName` `:548-551`, `showContextMenu` `:782-817`, `getNodeType` `:758-780`, `popupMenuCmd` `:819-997`, `getDirectoryStructure` `:1001-1053`, `addRootFolder` `:1055-1128`, `createFolderItemsFromDirStruct` `:1130-1168`, `getRoots` `:1213-1230`, `getSelectedItemPath` `:1232-1241`, `getFilesFromParam` `:1243-1265`, `addToTree` `:1267-1449`, `deleteFromTree` `:1451-1574`, `getExpandedPathsFromFaW` `:1576-1607`, `applyExpandState` `:1609-1641`, `categorySortFunc` `:1643-1657`, the `FolderUpdater` watcher thread) + `WinControls/TreeView/TreeView.{h,cpp}` (154 + 858) + `Notepad_plus.cpp:7758-7830` (`launchFileBrowser`) + `:1048-1059` (`saveFileBrowserParam`) + `NppCommands.cpp:273-295` (`IDM_FILE_CONTAININGFOLDERASWORKSPACE`), `:325-360` (`IDM_FILE_OPENFOLDERASWORKSPACE`) + `:1211-1247` (`IDM_VIEW_FILEBROWSER`/`IDM_VIEW_SWITCHTO_FILEBROWSER`) + `NppIO.cpp:2830-2836` (the session-load forced launch), `:2921-2982` (the `fileSaveSession` embed + `saveFileBrowserParam` in the quit tail) + `NppBigSwitch.cpp:2981` + `Parameters.cpp` (config feed `:3785-3830`, write `:5679-5730`, session write `:4938-4960`, session read `:3627-3655`, MISC `isFawSymlinkAllowed` `:7038`/`:8166`).

**What was built:**
- **The panel (`Sources/App/NppFolderAsWorkspacePanel.{h,mm}` 294 + 2,164)** — the whole control in one class. The `SysTreeView32` + `NppTreeView` wrapper becomes a view-based `NSOutlineView` whose item objects (`NppFavTreeNode`) do double duty as the `HTREEITEM` and the `SortingData4lParam` — every `TVM_*` message maps to a node mutation + outline refresh (`TVM_INSERTITEM` → `createFolderItemsFromDirStruct`, `TVM_SETITEM` → `updateItem`, `TVM_EXPAND` → `expandItem`/`collapseItem`, `TVM_SELECTITEM` → `selectItem`, `TVM_DELETEITEM` → `removeItem`). Multi-root hangs off one invisible synthetic `_favRoot`, but **visible roots keep `parent == nil`** — `TreeView_GetParent` answers NULL for a root-level item and `IDM_FILEBROWSER_REMOVEROOTFOLDER`'s guard (`:838-840`) is built on that fact; sibling traversal for roots goes through a weak `ownerRoot` pointer to `_favRoot.children`. The three-button strip (`:313-329` — Locate / Fold All / Expand All), the four popups (`initPopupMenus` `:408-456` — global / root / folder / file, always fully enabled like the reference's `showContextMenu`, which has no `EnableMenuItem` at all), and `popupMenuCmd` (`:819-997`) are verbatim: Remove-root's watcher-stop + `getParent/rootPath` guard `:833-851`, Explorer/CMD/PowerShell-here operating on a file's *parent* `:860-918`, Copy path `:925-936`, Copy file name `:946-956`, Find in Files `:938-944`, Open `:946-951`, Remove All `:963-972`, Add with the `folderBrowser` picker `:968-977`, Run by system `:979-995`.
- **The scan + sort** — `getDirectoryStructure` (`:1001-1053`) verbatim: a symlink is the reparse-point stand-in and is skipped unless `_isFawSymlinkAllowed` (`:1017`); when allowed, `stat()` resolves the target so a link-to-directory joins as a **folder** row — the same attribute reading the reference gets from its find-data; a dot-name directory is the hidden-directory case the `isInHiddenDir` walk skips (`:1022-1026` — the flag never flips, so hidden dirs never enter, kept quirk); files pass `matchInList` `*.*`. `createFolderItemsFromDirStruct` (`:1130-1168`) gives roots the open/close root icons (`:1134-1144`), folders the close-node icon and files the leaf icon (`:1148-1163`), and folds the whole new subtree at the tail (`:1167`). `categorySortFunc` (`:1643-1657`): folders first, then files, each category in `lstrcmpi` order.
- **`addRootFolder`'s guards (`:1055-1128`)** — `doesDirectoryExist` `:1057-1058`, the trailing-`/` strip *before* the dedup test `:1060-1062`, the `_rootPath` equality return `:1065-1067`, the sub-folder-of-an-existing-root case that only **selects the child** `:1071-1079`, and the super-folder refusal: the `FolderAsWorspaceSubfolderExists` box with the `$STR_REPLACE$` split text + `Folder as Workspace adding folder problem` title `:1081-1093`, then the `FolderUpdater` spawn `:1126-1127`.
- **The watcher (Tier-2)** — the `FolderUpdater` thread's `ReadDirectoryChangesW` loop becomes one **recursive `FSEventStream` per root** on the main queue. FSEvents reports resolved paths (`/var` → `/private/var`), so both sides of the root-prefix test go through `realpath()` (`nppFavResolved` — a vanished path, the deleted half of a rename, resolves through its parent). The composite fed to the verbatim `FB_RMFILE`-then-`FB_ADDFILE` passes is the same `root + "//" + rel` string the reference builds, and the guards (`addToTree`'s exists-on-disk check `:1312-1329`, `deleteFromTree`'s gone-from-disk check `:1451-1456`) make the pair idempotent — which is what makes renames work.
- **Expand state + selection** — `foldAll`/`expandAll` (`:319-329`), `getExpandedPathsFromFaW` (`:1576-1607` — reads the per-item expanded state, so a childless node never carries it: `expandItem` on a leaf is inert), `applyExpandState` (`:1609-1641`), `selectItemFromPath` (`:458-495`), Locate (`FB_CMD_AIMFILE` `:497-504` — the current buffer's full path, `getSelectedItemPath` `:1232-1241`). `selectItem` expands the collapsed ancestor chain before selecting — `TVM_SELECTITEM` reveals, which is what makes Locate work on a folded tree.
- **The dispatcher side** — `launchFileBrowser:selectedItemPath:fromScratch:roots:` is `launchFileBrowser` (`Notepad_plus.cpp:7758-7830`): the `if (!_pFileBrowser)` lazy create (`:7760`), the `DockedWidgetData` block (`DWS_DF_CONT_LEFT | DWS_ICONTAB | DWS_USEOWNDARKMODE`, `FB_PANELTITLE`, dlgID `IDM_VIEW_FILEBROWSER`, `:7773-7787`), the first-launch roots from `config.xml` + `applyExpandState` + the selected item (`:7799-7818`), the `fromScratch`/`roots` parameter branches. `IDM_VIEW_FILEBROWSER` toggles + checks the menu/toolbar item and `IDM_VIEW_SWITCHTO_FILEBROWSER` **never takes the close branch** (`NppCommands.cpp:1211-1247`); `IDM_FILE_CONTAININGFOLDERASWORKSPACE` (`:273-295`) and `IDM_FILE_OPENFOLDERASWORKSPACE` (`:325-360` — the `folderBrowser` directory picker + the open-all-files loop) landed with their menu items; `saveFileBrowserParam` (`:1048-1059`) runs from the quit tail (`NppBigSwitch.cpp:2981`), the `fileSaveSession` embed writes the `<FileBrowser>` session node only while the panel is *open* (`NppIO.cpp:2938`), the session-load forced launch (`:2830-2836`) and the `dropURLs:` folder branch are live.
- **The parameters** — `_fileBrowserRoots` (`FileBrowserRootsInfo` verbatim) + `_fileBrowserSelectedItemPath`, `feedFileBrowserParameters` (`:3785-3830`, appends — the suite calls `resetFileBrowser()` before a re-`load()`), `writeFileBrowserSettings` (`:5679-5730` — the case-insensitive prefix filter `:5703-5716` splits the flat expanded list back per root), the session pair (write `:4938-4960`, read `:3627-3655`), the MISC `isFawSymlinkAllowed` attribute (`:7038`/`:8166` — the 3-arg keep-current form kept; `folderAsWorkspace` is the separate `_fileBrowserKeepState` toggle), `resetFileBrowser()`.
- **Icons** — `tools/convert_fav_icons.py` → 24 PNGs in `Resources/fav/` (the panel tab `IDR_FAV_ICO` + open/close root, open/close folder, file, and the Locate/Fold-All/Expand-All glyphs, three states each); the enum is `NppFavItemIdx`/`FAV_INDEX_*` because `NppFunctionListPanel.h` already `#define`s `INDEX_LEAF` and both headers reach one TU through the dispatcher.
- **Shared dispatcher helpers** (added once, used by the popups): `nppOpenShellInDir:launchCommand:` (also re-backs Phase-31 `openShellInCurrentDirectory:`), `folderBrowserWithTitle:` (`NSOpenPanel` directories-only), `revealPathInFinder:`, `openShellInDirectory:`, `openPowerShellInDirectory:`, `findInFilesInDirectory:`, `messageBoxSubfolderExists:`.
- **QA hook `NPP_QA_PHASE47=open|folded|locate|rootmenu|filemenu`** — the panel over the two-root fixture tree (rootA with `sub/`, `alpha.txt`, `Zulu.cpp`, the skipped `.hidden/` + `zlink`; rootB with `beta.txt`): every branch expanded, Fold All, the folded tree with Locate selecting the current file, and the root's / a file's context menu tracked modally.

**Lessons this phase:**
1. **The reference has no FolderAsWorkspace module at this commit.** The menu text, the `folderAsWorkspace` config attribute (`_fileBrowserKeepState`) and the View entry all name the **File Browser** panel (`WinControls/FileBrowser/`). The port names the class after the UI and the model after the source — matching the reference, not the folklore.
2. **A visible root must answer `parent == nil`.** `IDM_FILEBROWSER_REMOVEROOTFOLDER`'s guard is `TreeView_GetParent` + the parent's `_rootPath` comparison, and `TreeView_GetParent` returns NULL for root-level items; hanging roots under a real parent item breaks Remove. The invisible `_favRoot` holds the children while each root node keeps a nil `parent` + a weak `ownerRoot` for sibling walks.
3. **FSEvents reports resolved paths** — a watch on `/var/folders/…` answers with `/private/var/folders/…`. The root-prefix test runs on `realpath()`-resolved spellings on *both* sides, with a parent-resolve fallback for paths the file system no longer reports (the deleted half of a rename).
4. **FSEvents flushes its backlog when a stream starts** — a watcher created in the same breath as the fixture writes replays those writes (ReadDirectoryChanges never does). The QA act builds the fixture first, waits 2.2 s, then launches the panel, so the shot shows the scan's tree, not a watcher replay.
5. **`InsertMenu(0, MF_BYCOMMAND)` appends.** The `MF_BYCOMMAND` position is an item *ID* search key; ID 0 never matches, so every insert lands at the end and the popups display in insertion order (Remove first on the root menu). And `showContextMenu` never disables anything — all four popups are fully enabled, PowerShell-here included (the reference's miss is a silent `return` from the registry lookup).
6. **A childless item never carries the expanded state** — `TVM_EXPAND` leaves `TVIS_EXPANDED` clear without children and `getExpandedPathsFromFaW` (`:1585`) reads exactly that bit, so `expandItem` on a leaf is inert. Related: `NSOutlineView`'s `reloadData` drops the selection a Win32 tree keeps through `TVM_EXPAND`/sort — `refreshOutline` carries it across (Tier-3).
7. **`_includeFileBrowser` is write-only.** The reference's session reader never sets it from the file (`Parameters.cpp:4944` is the writer alone), so a loaded session always reports `false`; the round-trip check asserts the roots, the selected item and the per-root expanded sets instead of the flag.
8. **A modal menu needs the tree drawn first.** The reference paints through `WM_PAINT` before `TrackPopupMenu`; the port's `trackContextMenuForNode` does `displayIfNeeded` + `CATransaction flush` (the outline is layer-backed and the run loop turn that would commit it never arrives while the menu tracks), and the QA act spins the run loop once as test staging.
9. **ObjC properties cannot be `copy` for `std::wstring`** (clang rejects the non-object type) — plain `@property (nonatomic)`; and shared `#define`d icon names collide across headers in one TU (`INDEX_LEAF` from the Function List panel) — the FAV icons are `FAV_INDEX_*`.

**Verification:**
- Build: **zero errors / zero warnings** (`xcodegen generate` re-run — `Sources/App` is globbed; the `Resources/fav` entry was added to `project.yml`).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 1784 ✅` (**52 new Phase-47 checks**, baseline 1732→1784, in 11 sections + a full state restore): the lazy launch + the `DockedWidgetData` data + the menu/toolbar check + the second-launch guard + the first-launch roots/watchers, `getRoots` + the seeded `applyExpandState`, `addRootFolder`'s five guards (dedup, trailing-`/`, non-directory, the super-folder box text + title via the `subfolderExistsHandler` seam, the sub-folder child-select), the scan's folder-first `lstrcmpi` order + the symlink and hidden-dir skips + the icons + the created-folded tail + `nodePathOf`/`nodeTypeOf`, the `isFawSymlinkAllowed` on/off flip, Fold/Expand All + `getExpandedPathsFromFaW` full paths, `selectItemFromPath`'s miss/hit/reveal + the Locate button + `getSelectedItemPath`, Copy path / Copy file name through the pasteboard, the watcher's add + remove passes (run-loop spin), Remove-root's watcher accounting + the file-node guard + Remove All, the `<FileBrowser>` config chapter round trip incl. the per-root expanded split + `saveFileBrowserParam` + the `isFawSymlinkAllowed` MISC attribute, the session pair (open panel embeds roots, closed panel writes the node with none, `_includeFileBrowser` write-only quirk), the toggle + both Switch-To branches, and the restore (config.xml back to the boot values, the panel left closed, the fixture deleted). Stable over 3 consecutive runs.
- Screenshots: `qa/phase47/01-open|02-folded|03-locate|04-rootmenu|05-filemenu.png` — `open` both roots expanded with the open-root/open-folder/file icons and `sub`'s children; `folded` after Fold All; `locate` the folded tree with `alpha.txt` current in the editor and Locate having revealed + selected its row; `rootmenu` the Remove / Copy path / Find in Files… / Explorer-here / CMD-here / PowerShell-here popup over the fully drawn tree; `filemenu` the Open / Copy path / Copy file name / Run by system / Explorer-here / CMD-here / PowerShell-here popup over the selected `alpha.txt`.
- Disk: reference repo `git status --porcelain` clean; all port instances quit after verification.

**Decisions locked:** the panel lives entirely in `Sources/App/NppFolderAsWorkspacePanel.{h,mm}` (Phase-45/46 precedent); the node objects are the item handles (no separate `HTREEITEM` layer); the `subfolderExistsHandler` block on the dispatcher is the suite seam for the super-folder guard box; the shell/Finder/picker hops are shared dispatcher helpers rather than panel-local copies; `DWS_USEOWNDARKMODE` is carried from the reference's `DockedWidgetData` but the dark rendering joins Phase 55; the Switch-To no-close quirk and the `isInHiddenDir` never-flips quirk are kept, not fixed.

**Known gaps (by design):** the keep-state boot restore (`folderAsWorkspace="yes"` opens the panel at startup) is not ported — the port restores **no** dockable panel at boot, the same documented seam as the earlier panels; the plugin API messages (`NPPM_ADDFOLDERASWORKSPACE`, `NPPM_GETFILEBROWSERROOTSFOLDERLIST`, …) land with the plugin phase (59+); the dark-mode icon variants stay placeholders until Phase 55; the panel strings are English — `NativeLangSpeaker` localization is Phase 58; the `FolderUpdater`'s 1 s sleep + error-report branches are Tier-4 (the FSEvents callback needs neither).

**Reference-document disclosure:** the reference app was not touched during Phase 47; its scratch buffer still carries the 172-chars/12-lines state disclosed in the Phase-46 recap (nothing was ever saved). The port's own `config.xml` on this machine now carries an empty `<FileBrowser/>` chapter — the reference writes the chapter on every quit too, so this matches factory behaviour.


## Phase 48 — Project Panel (.nppProject workspaces) ✅ (2026-11-29)

**Goal:** three independent project panels over `.nppProject` workspace files — the tree with its seven icons, the two toolbar popups, the in-place label edit, the drag & drop with its two refusal lists, the nine message boxes, the workspace read/write with its relative `<File name>` paths, the Find dialog's **Find in Projects** tab and the `config.xml` `<ProjectPanels>` chapter — with the same guards, the same file format and the same look. Windows sources: `WinControls/ProjectPanel/ProjectPanel.{h,cpp}` (174 + 1,482, `FileRelocalizerDlg` included at `:1408-1482`) + `ProjectPanel.rc` (`IDD_PROJECTPANEL`, `IDD_FILERELOCALIZER_DIALOG`) + `WinControls/TreeView/TreeView.{h,cpp}` (154 + 858 — `beginDrag` `:473-493`, `dragItem`/`dropItem` `:495-521`, `moveTreeViewItem` `:523-552`, `canBeDropped` `:554-570` + `isDescendant` `:573-586`, `moveUp`/`moveDown` `:613-627`, `swapTreeViewItem` `:629-692`, `canDropIn` `:694-708`, `canDragOut` `:710-725`) + the panel side of `ProjectPanel.cpp` (the two `addCanNotDropInList`/`addCanNotDragOutList` calls `:128-133`, the `WM_LBUTTONUP` drop tail `:163-167`, `DMN_CLOSE` `:671-677`, `TVN_ENDLABELEDIT` `:698-737`, `checkIfNeedSave` `:240-270`, `openWorkSpace` `:357-405`, `newWorkSpace` `:407-414`, `saveWorkSpace` `:416-430`, `writeWorkSpace` `:432-482`, `buildProjectXml` `:486-514`, `enumWorkSpaceFiles` `:516-547`, `getRelativePath` `:533-547`, `getAbsoluteFilePath` `:549-561`, `buildTreeFrom` `:563-627`, `getNodeType` `:841-868`, `saveWorkspaceRequest` `:992-1019`, `popupMenuCmd` `:1080-1264`, the adders `:1304-1391`) + `Notepad_plus.cpp:7871-7925` (`launchProjectPanel`) + `:7832-7869` (`checkProjectMenuItem`) + `:1026-1045` (`saveProjectPanelsParams`) + `:2023-2046` (`createFilelistForProjects`) + `:2072-2081`/`:2277-2289` (`replaceInProjects`/`findInProjects`) + `NppCommands.cpp:1167-1207` (the toggle + Switch-To) + `NppBigSwitch.cpp:526-530`/`:548-559` (`findAllIn(FILES_IN_PROJECTS)` + `NPPM_INTERNAL_FINDINPROJECTS`) + `FindReplaceDlg.cpp:4382-4421`/`:4454-4470`/`:4981-5046`/`:5636-5651`/`:5824-5834`/`:2547-2560` + `Parameters.cpp:2884`/`:3834-3853`/`:5648-5670`/`:6837-6842`/`:8041-8047` + `NppCommon.cpp:571-590` (`matchInList`).

**What was built:**
- **The panel (`Sources/App/NppProjectPanel.{h,mm}` 384 + 2,747)** — the whole control in one class. `IDD_PROJECTPANEL`'s two-button text toolbar (`TBSTYLE_FLAT | TBSTYLE_LIST`, "Workspace" / "Edit", `I_IMAGENONE`) is a two-button band; the `SysTreeView32` is one view-based `NSOutlineView` with **one visible root item** — unlike the Folder as Workspace tree this is a single-root tree, so the workspace node *is* the outline's root item and `TreeView_GetParent` maps straight through. The `HTREEITEM` and its `std::wstring*` lParam are one `NppProjTreeNode` (a file node carries its full path; `getNodeType` reads image first, then the payload, exactly like `:841-868`, so a folder answers `folder` because its payload is empty and a project answers `project` from its `INDEX_PROJECT` image). The seven-icon list is `NppProjItemIdx`/`PRJ_INDEX_*`: clean/dirty workspace root, project, folder open/closed, leaf, invalid leaf.
- **The load (`openWorkSpace` `:357-405` + `buildTreeFrom` `:563-627`)** — a `<Folder>` becomes a closed-folder node with no payload, a `<File name>` a leaf whose payload is the path resolved against the workspace folder (`getAbsoluteFilePath`) and iconed by `doesFileExist` (`:620` — the missing file loads with `INDEX_LEAF_INVALID`); the root takes the file's name and the expanded state, and a workspace that cannot be opened (missing file, unparsable XML, no `<Project>` element) answers false so `launchProjectPanel` falls back to `newWorkSpace()` (`:139-142`).
- **The save (`writeWorkSpace` `:432-482` + `buildProjectXml` `:486-514`)** — `<NotepadPlus><Project name>` with `<Folder>`/`<File name>` rows written **relative** to the workspace folder (`getRelativePath`), the `doUpdateGUI = !saveCopyAs` rule kept (a copy does not rename the root nor clear `_isDirty`), and the write failure raising the `ProjectPanelSaveError` box with the `has not been saved` text while leaving the tree dirty (`:466-480`).
- **The label edit (`TreeView_EditLabel` + `TVN_ENDLABELEDIT` `:698-737`)** — an inline `NSTextField` over the row. The reference's `ENDLABELEDIT` is reproduced line for line: a cancelled edit (`pszText == NULL`) changes nothing and never dirties; the workspace root is refused by the `getNodeType` guard; a file rewrites the **tail** of its payload (`rfind` the old label, `replace`, then re-check existence for the leaf/invalid icon) and the icon is applied to the **selection** — the reference's `tvItem.hItem` is the selection, not the notification's item; folders and projects just take the new text. `_editNode` is recorded on the `TVM_EDITLABEL` hop, before the row lookup, so the model half of the edit survives a panel that is not on screen yet (Tier-3 note in the source).
- **The move + the drop (`TreeView.cpp`)** — `moveDown` swaps with the **next** sibling and `moveUp` with the **previous** (`:613-627`), `swapTreeViewItem` re-creates both items (`dupTree`) and restores the selection on the 2nd/1st inserted item per the reference's `itemSelected` arithmetic, and the drop is the reference's `canBeDropped` gate (`:554-570`: self → no, own descendant → no, target image in `canNotDropIn` → no, else `canDragOut(dragged)`) then `moveTreeViewItem` (copy the subtree, remove the original), with the dirty flag set by the `WM_LBUTTONUP` tail only on a real move and the caret landing on the target outside that gate. Both refusal lists are the reference's: `canNotDropIn` = `INDEX_LEAF` + `INDEX_LEAF_INVALID` (`:128-129`) and `canNotDragOut` = the two root images + `INDEX_PROJECT` (`:131-133`).
- **The four popups + the nine boxes** — the workspace / project / folder / file `NSMenu`s from `initPopupMenus`, dispatched by `popupMenuCmd` (`:1080-1264`) verbatim: `Add New Project` appends `PM_NEWPROJECTNAME` and opens the label edit, `Add Folder`/`Add Files`/`Add Files from Directory` (`:1022-1032`, `:1304-1325`, `:1327-1391` — the walk adds the picked folder's **contents**, recurses sub-folders, skips dot-directories and remembers the last pick in `_selDirOfFilesFromDirDlg`), `Remove` on a folder asks only when it has children and then runs the parent-icon tail **outside** both branches (`:1186-1203`), `Remove` on a leaf always asks, `Modify File Path` refuses a payload-less node (`:1228-1230`) and otherwise opens the `Change file full path name` modal, `Reload Workspace` asks on a dirty tree and answers `Cannot find the file to reload.` when the file is gone, and the New/Open/Save/Save As/Save a Copy As group runs through `checkIfNeedSave`/`saveWorkspaceRequest` (`:240-270`, `:992-1019`). All nine boxes go through one `askHandler` seam (`messageBox:title:style:`), which the suite drives and the UI answers with an `NSAlert`.
- **The three panels + the docking hops** — `launchProjectPanel:panelIndex:` is `launchProjectPanel` (`:7871-7925`): the `if (!_pProjectPanel_N)` lazy create, the `DockedWidgetData` block (`DWS_DF_CONT_LEFT | DWS_ICONTAB | DWS_USEOWNDARKMODE`, `IDM_VIEW_PROJECT_PANEL_N`, the `Project Panel N` title, the tab icon), the second launch taking only the display path, and the `openWorkSpace(path)` **non-forced** launch of the path `config.xml` names. `IDM_VIEW_PROJECT_PANEL_N` toggles (`NppCommands.cpp:1167-1197` — `checkIfNeedSave` first, so a Cancelled prompt keeps the panel open and checked) and `IDM_VIEW_SWITCHTO_PROJECT_PANEL_N` never takes the close branch (`:1199-1207`); `checkProjectMenuItem` (`:7832-7869`) checks the first View submenu that carries the three items whenever any panel is open; `DMN_CLOSE` (`:671-677`) posts the panel's own toggle command and answers `_isClosed ? 0 : 1` — a Cancelled prompt leaves the model open while the container still hides the panel, kept as the quirk it is.
- **The Find in Projects tab** — `NppFindDialog` gained the `IDD_FINDINPROJECTS` page (Find what / Replace with / Filters + the `?` help + the in-history arrow, Find All / Replace in Projects / Close, the three `Project Panel N` boxes, the shared Match/Regex/Backslash/Wrap/Warp group and the Transparency group). `enableProjectCheckmarks` (`FindReplaceDlg.cpp:4981-5016`) reads the three View checks and disables + **unticks** a closed panel in **both** option sets (`_isProjectPanel_N` and `_isFifProjectPanel_N`) — that is why unticking is a two-set write; `setProjectCheckmarks` (`:5018-5046`) takes the `1 << _panelID` mask from the panel's own `Find in Projects…` command (`NPPM_INTERNAL_FINDINPROJECTS`, `NppBigSwitch.cpp:548-559`), `enableFindInProjectsFunc` (`:5636-5651`) turns both right-column buttons off when no panel is checked, `getAndValidatePatterns`' empty-field → `*.*` rule and `matchInList`'s `!` exclusions drive `createFilelistForProjects` (`Notepad_plus.cpp:2023-2046` + `enumWorkSpaceFiles`), and `replaceInProjectsConfirmCheck` (`:5824-5834`) is the "Are you sure?" gate in front of the `WM_REPLACEINPROJECTS` hop, which the dispatcher's runner answers.
- **The parameters** — `getWorkSpaceFilePath(int)`/`setWorkSpaceFilePath(int, const wchar_t*)` (the reference's unchecked index kept), `feedProjectPanelsParameters` (`:3834-3853` — `<ProjectPanels><ProjectPanel id="N" workSpaceFile="…"/>`), `writeProjectPanelsSettings` (`:5648-5670`), `saveProjectPanelsParams` (`Notepad_plus.cpp:1026-1045` — every live panel writes its *current* path, so a pathless panel clears its stale row), and the `workspaceExt` GUIConfig pair (`:6837-6842` read / `:8041-8047` write) on `NppGUI::_definedWorkspaceExt`, which the panel's Open/Save-As filters read.
- **Icons** — `tools/convert_project_icons.py` → 24 PNGs in `Resources/project/` (the panel tab `project-panel` + the seven tree glyphs, light/dark pairs with the `_light`/`_dark` names the loader resolves); the enum is `NppProjItemIdx`/`PRJ_INDEX_*` because the Function List header already `#define`s `INDEX_LEAF` and both reach one TU through the dispatcher.
- **QA hook `NPP_QA_PHASE48=open|newproj|rootmenu|editmenu|fip|reloc`** — the panel over the `demo.nppProject` fixture (two projects, `src/` with `nested/` + `main.cpp`, an empty folder, `readme.txt` and the deliberately missing `gone.txt`, plus a `walk/` tree with a hidden `.hidden/`): both panels open on the workspace with `readme.txt` current, `New Project` with the inline label editor up on the dirty root, the workspace root's Workspace popup and a folder's Edit popup (both tracked modally), the Find in Projects tab, and the File Relocalizer over the missing file.

**Lessons this phase:**
1. **`std::wstring` properties hand out copies.** `item.fullPath.rfind(...)` + `item.fullPath.replace(...)` compiles and silently edits a temporary — the rename never reached the payload. The reference edits the `std::wstring` the item's lParam *points at*; the port has to read the property into a local, edit it and write it back. The suite's rename check is what caught it.
2. **`-selectText:` closes the edit session it opens.** It runs `-endEditingFor:` first, so the field editor that `makeFirstResponder:` had just installed was torn down and `controlTextDidEndEditing:` fired immediately with the unchanged text — every label edit "committed" its old value. The selection goes to the field editor directly (`currentEditor` → `setSelectedRange:`). Win32's `TVM_EDITLABEL` selects the label without a second thought because the edit control is its own window.
3. **The reference's two refusal lists are both real.** An earlier reading of `ProjectPanel.cpp` suggested the leaf list was unused; `:128-129` does call `addCanNotDropInList(INDEX_LEAF)` and `(INDEX_LEAF_INVALID)`, so a file node accepts no drop at all — which is what `canBeDropped` then proves in the suite. Reading the constructor, not the folklore, is the only safe source.
4. **`Add Files from Directory` walks the picked folder's *contents*.** `recursiveAddFilesFrom(dirPath, hTreeItem)` hangs the sub-folders and files directly on the target node — the picked folder itself never becomes a node. A test that expects a `walk` node under the project is testing a different program.
5. **A docked panel's `isVisible` is the tab group's business.** Panel 2 on top hides panel 1 while `isClosed` stays false, and the toggle reads only `isClosed()` (`NppCommands.cpp:1183-1195`). The Cancelled-prompt check therefore asserts the model state, not the visibility.
6. **The Remove-folder parent-icon tail sits outside both branches** (`:1186-1203`): a box answered No keeps the folder but still flips a folder parent to its closed icon. Asserting "the tree is unchanged" there would be wrong; the suite asserts the folder survives *and* the icon.
7. **Docked containers draw their caption and tab strip into their own layer, which never reaches the screen.** Proven with a red `NSRectFill` and a red `layer.backgroundColor` on `NppDockingContainerView`: the view's `drawRect:` runs with a full dirty rect and its backing layer is in the window's tree, yet only its *subviews* composite (a blue probe subview at the caption rect is visible). This is a **Phase-17 surface**, affects every docked panel equally (Function List, Document List, Folder as Workspace, Project Panel) and is deliberately left to its own phase — see the Known gaps note below.
8. **A suite that drives pickers must install every seam before the command that can reach one.** `saveWorkSpaceAs:`/`openWorkspacePanel` with no handler open a real `NSSavePanel`/`NSOpenPanel`; the suite installs the workspace open/save handlers first and nils them in the restore tail, together with the box, file/folder-picker, relocalizer and Find-dialog seams.

**Verification:**
- Build: **zero errors / zero warnings**.
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 1883 ✅` (**99 new Phase-48 checks**, baseline 1784→1883, in 15 sections + a full state restore): the lazy launch + the `DockedWidgetData` block + the `Project Panel N` title/id + the two-button band + the View submenu check + the second-launch guard; the workspace load (root rename/clean icon/expanded, `<Project>`/`<Folder>`/`<File>` order, the `INDEX_LEAF_INVALID` glyph, the empty folder, the resolved payload); the label edit (cancelled keeps name + clean, rename rewrites the payload tail and re-icons, rename back re-validates, the root refuses); Add New Project / Add Folder / Add Files (cancelled picker adds nothing) / Add Files from Directory (contents walk, hidden dir skipped, the `_selDirOfFilesFromDirDlg` seeding); Move Down/Up with the subtree and the restored selection; the drag gates (`canDragOut`, self/descendant/leaf-target refusals) + the real drop through the outline's two delegate halves; the Remove boxes incl. the No-answered parent-icon tail; Modify File Path through the relocalizer seam (+ the payload-less refusal); Reload/New/Open Workspace with all four box texts and the `not a valid project file` refusal; the second panel's `newWorkSpace` fallback + `Cannot find the file to reload.`; the toggle/Switch-To/`panelShouldClose` hops; `writeWorkSpace`'s error box + Save a Copy As vs Save As vs Save; the FIP tab (box visibility per tab, the enable matrix, the two-set untick, the nil-menu no-op, `createFilelistForProjects` with `*.txt`/empty/`!` filters, the closed-panel contribution, both runners + the Confirm gate); the `saveProjectPanelsParams` Cancel/No pair + the stale-row clear + the `<ProjectPanels>` round trip through `config.xml` and the `workspaceExt` load quirk. Stable over 4 consecutive runs, `config.xml`/`session.xml` byte-identical to the boot values afterwards, the fixture tree deleted.
- Screenshots: `qa/phase48/01-open|02-newproj|03-rootmenu|04-editmenu|05-fip|06-reloc.png` — `open` both panels docked left with the workspace expanded, the open-root/open-folder/file/invalid-file glyphs and `readme.txt` current; `newproj` the dirty (red) root icon, the third project row and the inline label editor with its text selected; `rootmenu` New/Open/Reload ─ Save/Save As…/Save a Copy As… ─ Add New Project ─ Find in Projects… over the root; `editmenu` Move Up `Ctrl+Up` / Move Down `Ctrl+Down` ─ Rename / Add Folder / Add Files… / Add Files from Directory… / Remove `DEL` over a folder; `fip` the Find in Projects tab with Find All live, Project Panel 1 ticked and panels 2/3 disabled; `reloc` the `Change file full path name` modal over the missing file.
- Disk: reference repo `git status --porcelain` clean; all port instances quit after verification.

**Decisions locked:** the panel lives entirely in `Sources/App/NppProjectPanel.{h,mm}` (Phase-45/46/47 precedent) with `FileRelocalizerDlg` as `NppProjectRelocalizerPanel` in the same file; the node object is the item handle *and* the payload (no separate `HTREEITEM`/`lParam` layer); the suite seams are blocks on the panel (`askHandler`, `filesPickerHandler`, `folderPickerHandler`, `relocalizerHandler`, `workspaceOpenHandler`, `workspaceSaveHandler`) and on the Find dialog (`projectPanelCheckedHandler`, `replaceInProjectsConfirmCheck`, `replaceInProjectsRunner`), nil in production; the drag session is driven through the outline view's own two delegate halves (`pasteboardWriterForItem:` = `TVN_BEGINDRAG`, `outlineView:acceptDrop:item:childIndex:` = the `WM_LBUTTONUP` tail) rather than a parallel test API; the `_definedWorkspaceExt` reader is live while its Preferences writer joins the Preferences phase; the `DMN_CLOSE` veto quirk, the `isVisible`-vs-`isClosed` split and the Remove-folder icon tail are kept, not fixed.

**Known gaps (by design):** the panel's keep-state boot restore (a `workSpaceFile` row opens its panel at startup) is not ported — the port restores **no** dockable panel at boot, the documented seam of the earlier panels; `workspaceExt` is read but has no Preferences UI yet; the plugin API surface (`NPPM_GETPROJECTPANEL…`) lands with the plugin phase (59+); the dark-mode icon variants stay placeholders until Phase 55; the panel strings are English — `NativeLangSpeaker` localization is Phase 58; the `DWS_USEOWNDARKMODE` flag is carried in the docking data but the dark rendering is Phase 55. **Follow-up found here (out of this phase's scope, Phase-17 surface):** a docked container's owner-drawn **caption and tab strip never reach the screen** — `NppDockingContainerView`'s `drawRect:` runs (full dirty rect, layer in the window's tree) but only its subviews composite, so docked panels show no "Project Panel 1" caption, no float/close buttons and no tab strip when several panels share a container. Every docked panel of Phases 17/41/46/47/48 is affected identically; the geometry (`onSize`, `kCaptionH`, the `(rcBottom + rcTop) - tabH - gap` tab-strip formula) matches the reference verbatim, so this is a compositing bug, not a layout one. Fixing it means touching the docking manager, so it is left for its own phase rather than folded into Phase 48.

**Reference-document disclosure:** the reference app was not touched during Phase 48; its scratch buffer still carries the 172-chars/12-lines state disclosed in the Phase-46 recap (nothing was ever saved). The port's own `config.xml` on this machine is byte-identical to its pre-phase state (the suite's restore writes the `<ProjectPanels>` chapter back to the boot values).


## Phase 49 — Clipboard History panel ✅ (2026-11-30)

**Goal:** the Edit-menu clipboard history — the single-column list of everything copied since the panel existed, newest first, with the byte-exact duplicate search, the `MAX_PATH - 3` label cut with its surrogate-pair rule, the rotate-to-front update, the double-click paste (text through the buffer's code page, binary as raw bytes, the `Clipboard problem` box), the tracking guard the encoding conversions flip, and the RIGHT-container docking — with the same clipboard semantics and the same look. Windows sources: `WinControls/ClipboardHistory/clipboardHistoryPanel.{h,cpp}` (109 + 396: `getClipboadData` `:43-102`, `CBHListView::init` `:104-127`, `reSizeToWH` `:129-136`, `getClipboardDataIndex` `:140-167`, `getDisplayStr` `:169-222`, `addToClipboadHistory` `:224-252`, `onDoubleClick` `:254-311`, `initPanel`/`WM_INITDIALOG` `:317-326`, `NPPM_INTERNAL_REFRESHDARKMODE` `:328-332`, `WM_CHANGECBCHAIN` `:334-341`, `WM_DRAWCLIPBOARD` `:343-357`, `WM_DESTROY` `:359-364`, `run_dlgProc` `:366-392`, `setBackgroundColor`/`setForegroundColor` `:76-84`, `trackClipboardOps` `:86-90`) + `clipboardHistoryPanel.rc` (`IDD_CLIPBOARDHISTORY_PANEL` 142×324, `FONT 8, "MS Sans Serif"`) + `clipboardHistoryPanel_rc.h` (`:20-21`) + `clipboardFormats.h:23` (`CF_NPPTEXTLEN`) + `WinControls/AnsiCharPanel/ListView.cpp:45`/`:112-113` + `Notepad_plus.cpp:7572-7617` (`launchClipboardHistoryPanel`) + `NppCommands.cpp:1113-1128` (the toggle) + `:3364-3376` (the CONV2 guard pair) + `NppBigSwitch.cpp:2658-2662` + `Notepad_plus.h:305`/`:440` + `Parameters.cpp:242`/`:6957`/`:8134` (the `multiInst clipboardHistory` keep-state pair) + `resource.h:387`/`:411-412`.

**What was built:**
- **The panel (`Sources/App/NppClipboardHistoryPanel.{h,mm}` 221 + 1,087)** — one class for the dialog and its list. `NppClipboardDataInfo` is `ClipboardDataInfo` verbatim, and its `_data` keeps the **Windows byte layout**: text is the `CF_UNICODETEXT` payload (`(wcslen + 1) * sizeof(wchar_t)` bytes, UTF-16 host order plus the NUL), binary is the `CF_TEXT` bytes. The port's `wchar_t` is UTF-32, so the 2-byte units are read as `char16_t` (`kCbhUnitSize`) and joined by `NppCbhWFromUtf16` — the one step the reference never needs, and the reason the `nBytes % sizeof(wchar_t)` test, the surrogate-pair truncation rule and the odd-size `"Cannot display this clipboard data."` branch survive untouched (`:185-213`).
- **The clipboard read (`getClipboadData` `:43-102`, spelling kept)** — `CF_UNICODETEXT` availability first (the port's pasteboard offering a string type), then the `Notepad++ Binary Length` branch: `min(declared, GlobalSize)` raw bytes + `_isBinaryContained`, else the UTF-16 payload. Reproduced, not fixed: Notepad++'s own **Copy/Cut Binary Content never reaches the history on either platform**, because `NppCommands.cpp:570-630` writes `CF_TEXT` + the length format and never `CF_UNICODETEXT`, so the guard at `:46` has already returned — and a `public.data`-only pasteboard offers no string type either (measured against the pasteboard). The branch stays for a clipboard that carries both formats.
- **The viewer chain (`:319`, `:334-341`, `:343-357`, `:359-364`)** — macOS exposes **no** clipboard chain (`NSPasteboardNameDidChange` is private; verified against the installed SDK headers), so the panel polls `changeCount` at 0.5 s (`kCbhPollInterval`): `-pollChangeCount` detects the edge and `-pollClipboard` **is** the `WM_DRAWCLIPBOARD` body, which the suite drives directly. The baseline is taken at `initPanel` — the join moment — so a copy made before the panel existed is unknown, exactly as for a fresh chain member, and the panel is never destroyed (the reference's only teardown is `Notepad_plus.cpp:249`), so the poll keeps recording while the panel is hidden.
- **The list (`CBHListView` `:104-136`) and its item draw** — one column whose width is the list's client width (`reSizeToWH` follows every `WM_SIZE`), no header, single selection, `WS_BORDER` → `NSLineBorder`, the 8 pt dialog font → the port's 11 pt system font on an 18 pt row (the mapping the Function List / Document List / FaW / Project Panel panels make). `LVS_EX_FULLROWSELECT | LVS_EX_BORDERSELECT` is **the row view's own draw**: the `#4F94F3` fill (measured on the reference; `#D9D9D9` while the list is not the focus control — `LVS_SHOWSELALWAYS`), the label in the item rect with `COLOR_HIGHLIGHTTEXT` on the highlight fill and `ListView_SetTextColor` elsewhere, and `DrawFocusRect`'s 1 px dotted frame inset 2/1 px in the **inverse** of the fill.
- **The update (`addToClipboadHistory` `:224-252`)** — a duplicate of row 0 returns before anything changes; otherwise `std::rotate` → `ListView_DeleteItem(idx)` → `ListView_InsertItem(0)`, with the model row *i* being list row *i* for the panel's whole life. `getClipboardDataIndex` (`:140-167`) keeps the reference's `found` flag, including what it leaves behind when both payloads are empty. `getDisplayStr` keeps the binary `string2wstring` branch, the trailing-NUL strip, the `MAX_PATH - 3` cut, the surrogate rule that drops a dangling high surrogate, the odd-size empty label and the `...` that deliberately overruns `maxLen` ("this will be over maxLen, but it is already accounted").
- **The double-click paste (`onDoubleClick` `:254-311`)** — the code page comes from the buffer's explicit encoding else the view's (`:262-271`); the binary row goes in as raw bytes with no conversion at all; a text row loses its trailing NUL and goes through `wstring2string`; an odd-size payload throws and the `@catch` raises the reference's `Cannot process this clipboard data in the history:\nThe data is too large to be treated.` / `Clipboard problem` box **before** `SCI_REPLACESEL`, so the document is left alone.
- **The dispatcher side (`(ClipboardHistory)` category)** — `launchClipboardHistory` is `launchClipboardHistoryPanel` (`:7572-7617`): the lazy create, `initPanel` (which joins the chain *before* the list is built, the reference's own order), `registerDockablePanel:` with the panel's own `DockedWidgetData` answers (`DWS_DF_CONT_RIGHT | DWS_ICONTAB | DWS_USEOWNDARKMODE`, `data.dlgID = IDM_EDIT_CLIPBOARDHISTORY_PANEL`, `CH_PROJECTPANELTITLE`, `notepad++`, `loadPanelIcon`), the editor's default bg/fg pair and `display()`; the toggle reads `isClosed` (not `isVisible`) and maintains the `checkMenuItem` + `_toolBar.setCheck` store (`NppCommands.cpp:1113-1128`); `panelShouldClose` (`DMN_CLOSE` `:376-380`) answers TRUE unconditionally — this panel never vetoes its own close — and posts its own command; `clipboardHistoryRefreshThemeColours` is the `NPPM_INTERNAL_REFRESHDARKMODE` seam; and the CONV2 encoding commands now wrap their COPYRANGE/CLEARALL in `trackClipboardOps(NO)`/restore (`NppCommands.cpp:3366-3376`), which is why the conversion's own clipboard op never enters the history. **No Switch-To command, no context menu and no entry limit exist for this panel** — all three are the reference's state, not porting gaps.
- **Icons** — `tools/convert_clipboard_icons.py` → `Resources/clipboard/clipboard-panel{,-light,-dark}.png` (16×16, the `loadPanelIcon` trio), registered as its own `Resources/clipboard` folder reference.
- **QA hook `NPP_QA_PHASE49=open|selected|long`** — the panel docked right over a document, with the entries put on the **real** pasteboard and read back through the panel's own `WM_DRAWCLIPBOARD` body: three entries newest-first (`open`), the second row selected with the list first responder so the highlight fill and the dotted focus rectangle are up (`selected`), and a 300-unit entry plus a unicode one next to a document to show the label cut (`long`).

**Lessons this phase:**
1. **A symmetric colour pair hides a swapped COLORREF decode completely.** The panel's first `NppCbhColorFrom` read `red = (c >> 16)`, which is *exactly* right for the white/black pair the launch actually feeds — so it looked correct on screen and in the suite. Only the reference's own `0x00BBGGRR` semantics (`NppColors.h`) and an asymmetric test pair (`0x00F0E0D0` → R 0xD0 G 0xE0 B 0xF0) pin the direction. The port's other panels already decode it the right way (`NppDocListPanel.mm:73-80`); matching them is now also asserted.
2. **`NSTableViewSelectionHighlightStyleRegular` cannot be used inside a docked container.** It paints its own blue (`#2A63D9`, not the reference's `#4F94F3`) **and** layer-backs the cell views — and a layer-backed cell view inside the docked container does not composite at all: the row backgrounds and the container's own caption drew, every label vanished, with the view tree, the frames, the string values and the colours all reporting perfectly healthy. Forcing `wantsLayer` on the chain changes nothing.
3. **Removing `viewForTableColumn:` makes it worse, not better.** Without it AppKit switches the table to cell-based mode and wraps each row in an `NSWrapperCellView` that fills its own background *over* the row view's drawing (the highlight fill disappeared too). The working shape is the reference's own model, expressed on AppKit: the table stays view-based with **one empty cell per row**, and the row view paints fill + label + focus rectangle — which is what a Win32 list view does in its single window anyway.
4. **A `dispatch_after` QA hook runs after the boot suite owns the main queue.** The shot script's "wait for the window, sleep 4 s" captured a window whose hook had not fired yet; it now waits for the suite's last self-test line, then sleeps. And because the panel is never destroyed, the hook has to reset what the suite left behind (the history rows and the two test colours) before staging a screenshot — otherwise the shot shows the suite's state, not the launched one.
5. **`saveConfig_xml()` serializes the tree; it does not regenerate a chapter from the model.** The keep-state round trip only worked once the test called `writeMultiInstConfig()` first (the Phase-41 pattern) — the writer mutates the tree, the saver writes it.
6. **A custom pasteboard type is not a UTI, and the two write APIs disagree.** `NSPasteboardItem setData:forType:` refuses `@"Notepad++ Binary Length"` ("not a valid UTI string"), while the pasteboard-level `setData:forType:` accepts it — which is what the port's own binary copy uses. So a multi-format clipboard has to be staged sequentially on the pasteboard, and the binary-branch test must also offer a string type, because the `CF_UNICODETEXT` guard runs first on Windows too.
7. **`Parameters::load()` erases and re-appends the `<History/>` root** (reference `Parameters.cpp:2873-2878`), so any suite that calls `load()` moves that empty chapter to the end of `config.xml`. Verified against an APFS snapshot of the pre-phase file: same 4,946 bytes, `<History />` the only line that moved. The reference does the same on every load — it is a serialization artifact, not state.
8. **A suite that drives the real pasteboard must restore it nil-safely.** The user's clipboard may hold no string type at all, so `[restored isEqualToString:savedPboard ?: @""]` compares a `nil` receiver to `@""` and reports a false failure; the restore compares the two `nil`s as equal.

**Verification:**
- Build: **zero errors / zero warnings**.
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 1940 ✅` (**57 new Phase-49 checks**, baseline 1883→1940, in 10 sections + a full state restore): the lazy launch + the `DockedWidgetData` block (RIGHT container, the `notepad++` module, the `Clipboard History` title, the tab icon, `dlgID`) + the single-view client area + the menu/toolbar check + the empty history at join time; `getClipboadData` (the `abc` → `6100 6200 6300 0000` payload, the astral character's surrogate pair, the no-string-type refusal, the declared-length branch and its `GlobalSize` clamp); `getClipboardDataIndex` (index 0, one differing byte, the binary flag ignored); `getDisplayStr` (the odd-size empty label, the NUL-strip rule, the 256 + `...` cut, the surrogate-drop rule, the binary cut that overruns `maxLen`); `addToClipboadHistory` (newest-first, the row-0 duplicate no-op, rotate/delete/insert for an older entry, one-byte-apart = a new entry, no entry limit); the tracking guard (the previous-state return, the off-state reading nothing, the re-enable, the empty payload never recorded); the double-click paste (text replacing the selection, nothing selected doing nothing, binary as raw bytes, the `Clipboard problem` box + the untouched document); the CONV2 guard (history unchanged, tracking restored); the docking hops (`DMN_CLOSE` answering TRUE, the close branch clearing `isClosed` and the check, the second launch taking only the display path, the history surviving a close/reopen); the colours (the `0x00BBGGRR` decode of both pairs, the label reaching the row view, `LVIS_SELECTED` on one row only, the column following the client width); and the `multiInst clipboardHistory` keep-state round trip. Stable over 4 consecutive runs.
- Screenshots: `qa/phase49/01-open|02-selected|03-long.png` — `open` three entries newest-first in the RIGHT container under the `Clipboard History` caption; `selected` the second row filled `#4F94F3` with its white label and the dotted focus rectangle; `long` the `αβγ — em dash, é, 日本語 …` entry and the 300-unit one clipped at the column edge, exactly as the list view clips without an ellipsis.
- Disk: `session.xml` byte-identical to its boot value; `config.xml` byte-identical across every run of the phase (md5 `ecf9c36d…`) and, against the pre-phase copy recovered from the local APFS snapshot, differing only by the `<History />` reposition that `Parameters::load()` itself performs (see lesson 7); the `clipboardHistory` keep-state attribute restored to its boot value `no`; no fixture left behind; reference repo `git status --porcelain` clean; all port instances quit after verification.

**Decisions locked:** the panel lives entirely in `Sources/App/NppClipboardHistoryPanel.{h,mm}` (the Phase-45/46/47/48 precedent) with the list as a nested `NppCbhTableView` + `NppCbhRowView`; the clipboard payload keeps the **Windows byte layout** rather than being normalised to the port's UTF-32 `std::wstring`, because that is what preserves the `% 2` test, the surrogate rule and the odd-size branch; the changeCount poll is the documented Tier-2 form of the viewer chain and `-pollClipboard` stays the message body so the suite can drive it without a real copy; the row view paints fill + label + focus rectangle (see lesson 2/3) and the table keeps one empty cell per row; `refreshRowColours` carries `ListView_SetTextColor` and the highlight-text switch stays with the draw state; the suite seams are `injectClipboardData:`, `removeAllClipboardData`, `listBackgroundColor`, `labelTextAtIndex:`, `labelTextColorAtIndex:`, `isRowSelectedAtIndex:` and `askHandler`, nil/no-op in production; the `getClipboadData` spelling, the binary-branch unreachability, the `found`-flag residue, the `maxLen` overrun and the panel's never-destroyed lifetime are kept, not fixed.

**Known gaps (by design):** the keep-state boot restore (`multiInst clipboardHistory="yes"` opens the panel at startup) is not ported — the port restores **no** dockable panel at boot, the documented seam of the earlier panels, and its Preferences checkbox is Phase 51+; the reference's own `NppDarkMode` list theming (the hover track, the dark icon variant, `DWS_USEOWNDARKMODE`'s rendering) is Phase 55, and the panel's own `refreshDarkMode` is the seam that phase drives; the panel strings are English — `NativeLangSpeaker`'s `ClipboardHistory/PanelTitle` attribute lookup is Phase 58; the reference has no "clear history" UI at all (`IDD_CLIPBOARDHISTORY_PANEL` is the only dialog in the .rc and the `LISTBOX` line is commented out), so `removeAllClipboardData` exists purely for the suite's restore. **Carried from Phase 48 (Phase-17 surface, unchanged here):** the docked container's caption/tab-strip compositing and its active/inactive caption colour — the reference paints an active panel's caption blue with white text, the port's container draws it grey, which affects every docked panel equally and belongs to the docking manager's own phase.

**Reference-document disclosure:** the reference app was not touched during Phase 49; its scratch buffer still carries the state disclosed in the Phase-46 recap (nothing was ever saved), and the only reference-window captures used this phase were screenshots taken earlier. The port's own `config.xml` gained no state from the phase — the only chapter its new test writes is `<GUIConfig name="multiInst">`, and `clipboardHistory` is restored to the boot value `no`.

## Phase 50 — Document Map + Document Peeker + Ansi Character panel ✅ (2026-11-30)

**Goal:** the three features that share one data structure. The **Document Map** (View ▸ Document Map) is Notepad++'s editor thumbnail: a second Scintilla window pointed at the *current document*, zoomed to −10, with a translucent owner-drawn overlay over it that marks the editor's visible window and is also the map's only input surface. The **Document Peeker** is the same trick as a popup — hover another document's tab and a small no-activate window shows that document scrolled where its own view left it. The **Ansi Character panel** (Edit ▸ Character Panel) is the 256-row × 6-column report list that writes a byte into the editor. All three read or write `MapPosition` — the buffer's remembered view (first/last line, x, width, height, wrap pair) — so they are ported as one phase.

**What was built:**
- **The map (`Sources/App/NppDocumentMapPanel.{h,mm}` 262 + 950)** — `documentMap.{h,cpp}` (160 + 659) in one file, with its three Windows classes as three objects: `NppDmContentView` (the panel's flipped content view), `NppViewZoneView` (`ViewZoneDlg`) and `NppDocumentMapPanel` (`DocumentMap : DockingDlgInterface`). The panel's client area is filled by a **second `NppEditorView`** created and styled down exactly like `documentMap.cpp:370-396` — `SCI_SETZOOM −10`, both scroll bars off, `SCI_SETMODEVENTMASK(MODEVENTMASK_OFF)`, indent guides off, the four margins hidden — and `reloadMap` points it at the current document with `SCI_SETDOCPOINTER` (`:61-62`), which is the whole feature: the map *is* the document, shown twice.
- **The overlay (`NppViewZoneView`)** — the two class colours (`setColour:forIndex:` / `focusColour` / `frostColour`), the 50/256 opacity (`setTransparent`, `:386`) as `kNppViewZoneAlpha`, `viewerHeight`/`currentCenterPosY`, and the two input hops: a press or drag posts the click (`:469-480` — the editor is scrolled by *click − band centre*, then the band is recomputed) and the wheel re-enters the editor's own scroll (`:482-486` + `ScintillaEditView.cpp:556-559`). It is drawn as **two non-overlapping fills** — frost above and below the band, focus inside it — which is the same picture as the reference's two `FillRect`s on one 50/256 window (see lesson 6).
- **The peeker (`Sources/App/NppDocumentPeeker.{h,mm}` 113 + 399)** — `documentSnapshot.{h,cpp}` (49 + 207): `doDialogAt:buf:fromEditView:` (`:57-67`), `syncDisplay:` (the `SCI_SETDOCPOINTER` + zoom −10 + the fold pair), `scrollSnapshotWith:textZoneWidth:` (the `_rc` grow tests `:116-129`, the wrap + wrap-indent pair `:135-136`, the view-padding scale `:141-149`, the `_maxPeekLenInKB = 512` cutoff, `SCI_GOTOLINE` to `_firstLine`), `saveCurrentSnapshot:` (writes the buffer's `MapPosition` on every tab change, `:166-207`) and `goTo:` (`SetWindowPos(HWND_TOP, p.x, p.y + 10, …, SWP_SHOWWINDOW | SWP_NOACTIVATE)` → `orderFrontRegardless:` at the flipped point). The window is a borderless **non-activating `NSPanel`** that refuses the key window and whose content view refuses first-responder status — the `WS_POPUP | WS_BORDER | WS_DISABLED` + `WS_EX_NOACTIVATE` picture.
- **The ASCII panel (`Sources/App/NppAnsiCharPanel.{h,mm}` 202 + 1,179)** — `ansiCharPanel.{h,cpp}` (70 + 242) + `asciiListView.{h,cpp}` (34 + 575) + the shared `ListView.{h,cpp}` base (`WC_LISTVIEW` created in code — the .rc's `LISTBOX` line is commented out): 256 rows (one per byte) × six columns (`Value`, `Hex`, `Character`, `HTML Name`, `HTML Decimal`, `HTML Hexadecimal`) with the `avgWidth * {6,6,10,13,14,17}` widths, `getAscii` (the control names, the printable run, the 128..255 code-page names), `+getHtmlName:` (only 45 → `&minus;` outside the 128..255 block) and `+getHtmlNumber:` (45 → 8722 + 128..255, and only for code page 0/1252), `setValues:`/`resetValues:`/`switchEncoding`, the double-click rule that differs **by column** (`ansiCharPanel.cpp:100-127` — column 2 inserts the *row index as a byte*, every other column inserts the cell's text), `returnKeyPressed` (the byte form unconditionally), and `insertString`'s 9-character cap (the reference's 10-byte buffer including the NUL).
- **The two MISC preferences** — `NppGUI::_isDocPeekOnTab` / `_isDocPeekOnMap` (`Parameters.h:412-413`, both `false` like the reference), read at `Parameters.cpp:1179-1180` and written by `writeMiscConfig` at `:3034-3035` (reference `Parameters.cpp:7026-7027` / `:8159-8160`). They gate the two hover paths: the popup only under `docPeekOnTab`, the map-swap only under `docPeekOnMap`.
- **`NppEditorView` additions** — `swallowsNotifications` (the map's and the popup's dialog procs answer `TRUE` for every notification code, `documentMap.cpp:419-459`, so `Notepad_plus::notify()` never sees one) and `getTextZoneWidth` (`ScintillaEditView.cpp:4667-4679` — the client width minus the margins, which is what `wrapMap` divides by four).
- **The dispatcher side (`(DocumentMap)` + `(AnsiCharPanel)` categories, 16 + 4 methods)** — `launchDocMap` (`Notepad_plus.cpp:7922-7975`: the lazy create, the `DWS_DF_CONT_RIGHT | DWS_ICONTAB | DWS_USEOWNDARKMODE` block, `DM_NOFOCUSWHILECLICKINGCAPTION`, the `IDM_VIEW_DOC_MAP` `dlgID`, the icon, `registerDockablePanel:`, `display`) and the `IDM_VIEW_DOC_MAP` toggle (`NppCommands.cpp:1249-1270`), plus the ~15 `_pDocMap->` hops: fold on a margin click, fold-all, the wrap toggle, the view switch, the language/UDL change, the RTL change, the theme change, `WM_SIZE`, the buffer activation, `SCN_PAINTED`'s `wrapMap` + `scrollMap` pair (`NppNotification.cpp:619-623`), `drawDocumentMapColoursFromStylerArray`, the tab-hover show/hide pair (`:691-728`, `:758-767`), the `TCN_SELCHANGE` snapshot-then-hide pair (`:920-946`) and the panel's `DMN_CLOSE`.
- **Icons** — `tools/convert_docmap_icons.py` (173) → `Resources/docmap/docmap-panel{,-light,-dark}.png` + `Resources/ansichar/ansichar-panel{,-light,-dark}.png` (the two `loadPanelIcon` trios, `IDR_DOCMAP_ICO*` / `IDR_ASCIIPANEL_ICO*`), each registered as its own `project.yml` folder reference.
- **QA hook `NPP_QA_PHASE50=map|wrapped|peek|ansichar`** — `map`: a 161-line document with the editor scrolled so the band covers map rows 80..180; `wrapped`: the same with the editor wrapped (the map's width becomes the editor's text-zone width / 4); `peek`: two documents on the bar, `docPeekOnTab` on, the *inactive* tab hovered; `ansichar`: the panel open over a UTF-8 buffer with row 65 selected.

**Lessons this phase:**
1. **The Document Map is not a list.** Its `.rc` has no controls at all: the whole client area is a second Scintilla window on the same document, and `ViewZoneDlg` is a transparent owner-drawn child on top of it. Modelling it as a table (the shape the neighbouring panels have) would have made the fold, wrap, RTL, syntax-style and colour hops unportable, because those hops all talk to a *Scintilla view*.
2. **A second view of a document never repaints on the Cocoa port.** On Windows `Document::NotifyModified` reaches every `Editor` registered on that document and each answers with its own `InvalidateRect`, so a view that never edits anything still repaints when the document changes — and the reference *deliberately* switches the map's own modification mask off (`:377`). The Cocoa `ScintillaView` invalidates the view that made the change only, so the map kept the pixels of its first paint forever: the suite, the geometry, the scroll positions and the notifications all reported a correct map while the screen showed a blank panel, and the peeker popup rendered as an empty white box. The Tier-2 hop is an explicit `repaintMapView`/`repaintPeekerView` fed by the *editor's* `SCN_MODIFIED`/`SCN_STYLENEEDED`/`SCN_UPDATEUI` notifications, plus a repaint on the four paths where the reference calls `MoveWindow(_, TRUE)` or scrolls the map's own window.
3. **`SCI_POINTYFROMPOSITION` ignores `wParam` in this Scintilla** (`Editor.cxx:6637` reads `lParam` as the position), so the reference's `execute(SCI_POINTYFROMPOSITION, 0, higherPos)` is a *position* query and its return value is view-relative. Re-ordering those arguments because the Win32 call "looks wrong" silently moves the band.
4. **The map's fold pair is double-inverted, and contraction lives in the view.** `ScintillaEditView::isFolded` (`ScintillaEditView.h:623-625`) returns `SCI_GETFOLDEXPANDED != 0` — the name says folded, the value says expanded — and `ScintillaEditView::fold` (`:2654`) then acts `if (isFolded(headerLine) != mode)` (`:2689`), so the second inversion cancels the first and both are load-bearing. The port keeps both, and mirrors folds only through the `SCN_MARGINCLICK`/`SCN_FOLDINGSTATECHANGED` hops that pass `[ev isFolded:]`, because `Editor.cxx:7920` answers the fold state from the *view's* `ContractionState`, not from the shared document.
5. **A pure accessor is a feature.** `documentPeeker` must not create: the reference builds the popup only when a hover needs it (`documentSnapshot.cpp:59-62`), and only under `docPeekOnTab`. A getter that lazily creates gives the user a popup when they hover the **active** tab, which the reference never does — and it makes the "no popup before the first hover" test unfalsifiable.
6. **Two `FillRect`s on a 50 %-transparent window are not two fills at 50 % alpha.** The reference fills the whole client with the frost colour, then fills `[_higherY, _lowerY]` with the focus colour, and the window's own 50/256 opacity is applied once, at composition — so the band ends up *more* opaque than the frost. Reproducing that with two overlapping 50 %-alpha fills compounds the alpha in the band and does not match; the port draws three non-overlapping rects (frost above, focus inside, frost below) at one alpha, which is the same picture.
7. **A 32-bit `long` gate is not a 64-bit `long` gate.** `drawDocumentMapColoursFromStylerArray` returns early on `_fgColor == -1`, and on Windows `long` is 32-bit so the styler array's sentinel trips it. On macOS `long` is 64-bit, the same cast never trips, and the map's colours silently stop following the theme. The port gates on `static_cast<int32_t>(_fgColor) != -1`.
8. **`initValuesForCodepage:` has to empty the rows first.** The reference reaches `AsciiListView::setValues` only from an empty list (`ansiCharPanel.cpp:150-157`), so a port that reuses the model appends a second 256 rows on every encoding change. Same class of bug as the `isTemporarilyShowing` flag: **the reference's state machine is only correct from the state it actually starts in.**
9. **`isTemporarilyShowing` is sticky** — only `TCN_MOUSELEAVING` clears it (`NppNotification.cpp:758-767`), and only while `docPeekOnMap` is on. That is faithful, and it means a QA hook that peeks and then shoots the map gets a map showing the *peeked* document; the hook has to release the peek itself, exactly as the mouse leaving would.
10. **The reference's own Document Map renders blank under Wine** (the thumbnail content and the orange band both collapse — `/tmp/p50/22-map-200.png`), so for this phase the *source* is the only authority for the band's geometry and the map's content; the port's numbers (`zoom = −10`, `higherY = 80`, `lowerY = 180` over a 161-line document, `mapW = textZone / 4` when wrapped) were verified against the source and the port's own screenshots, not against a reference pixel.
11. **`rowViewAtRow:makeIfNecessary:` answers `nil` outside the visible rect**, so a suite seam that reads a row view has to call `tableView:rowViewForRow:` — the new `ownerDrawnRowViewForRow:` seam exists for exactly that.
12. **A QA launch is not an activated launch.** Three Phase-45 checks (the Shortcut Mapper grid's `WM_SETFOCUS` half) need the dialog's window to be *key*, and a window only becomes key while the app is the active application — so when the suite runs inside a `NPP_QA_PHASE50=…` launch that the shell started while Terminal kept focus, `activateIgnoringOtherApps:` is refused, the modal session's window is not key, and those three fail while the other 2092 pass. Four plain launches of the same binary passed all 2095, so this is the harness's focus state, not the port's: the official gate is the plain launch, and a QA run's suite output is only read for the phase's own `p50-qa:` lines.

**Verification:**
- Build: **zero errors / zero warnings**.
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 2095 ✅` (**155 new Phase-50 checks**, baseline 1940→2095, in 15 sections + a full state restore): the lazy launch + the `DockedWidgetData` block + the `DM_NOFOCUSWHILECLICKINGCAPTION` flag; the `WM_INITDIALOG` style-down (zoom −10, no scroll bars, no margins, no indent guides, `MODEVENTMASK_OFF`, the swallowed notifications); the map *is* the document (`SCI_SETDOCPOINTER` — the same text, the same line count, the same style, and an edit in the editor visible in the map); the overlay (the two class colours, the 50/256 alpha, `viewerHeight`, `currentCenterPosY`, the frost/focus split); `scrollMap` (the band at the editor's first/last visible line, the click's click−centre delta scrolling the editor and the band following it, the wheel hop, `scrollMapWithDirection:` for all four modes and its end-of-document guard); `wrapMap`/`initWrapMap` (the text-zone / 4 width, the wrap + wrap-indent mirror, the un-wrapped width); `fold:`/`foldAll:` (the inverted `isFolded` pair, both directions, the fold-state-change hop); the language / UDL / theme / RTL / `WM_SIZE` / buffer-activation / view-switch hops; the `SCN_PAINTED` guard (a map that is not showing the active document is left alone, `needToRecomputeWith:`); the toggle + `DMN_CLOSE` + the second launch taking only the display path; the two-document setup + `saveCurrentSnapshot`'s `MapPosition`; `docPeekOnMap` (the map swapping to the hovered buffer and back, the sticky `isTemporarilyShowing`, the off-state doing nothing); the popup (`docPeekOnTab`, the lazy create on the first hover only, the *active* tab never creating it, `_rc` growing to the remembered geometry, `SCI_GOTOLINE` to `_firstLine`, the 512 KB cutoff, `goTo:` hanging it 10 px below the tab, the non-activating + non-clickable picture, the `TCN_SELCHANGE` snapshot-then-hide pair); the `docPeekOnTab`/`docPeekOnMap` MISC round trip; and the ASCII panel (the lazy launch + docking block, 256 rows, the six titles and the `6/6/10/13/14/17` widths, `getAscii` at 0/32/127 and the 128..255 names, `getHtmlName`/`getHtmlNumber` including the 45 special case and the code-page-0/1252 gate, the per-column double-click rule, the Return key, the 9-character cap, the encoding rebuild, the `0x00BBGGRR` colour pair and the selection's row paint). Stable over four consecutive plain launches of the final binary.
- Screenshots: `qa/phase50/01-map.png` — the map docked right over a 161-line document, the thumbnail readable and the band marking the editor's window at map rows 80..180; `02-map-wrapped.png` — the editor wrapped, the map's width dropped to `textZone / 4` (182 pt) and its content re-wrapped with the document; `03-peek.png` — two tabs, the inactive one hovered, the 165×96 popup hanging 10 pt below the tab bar at the tab's left edge, showing the *other* document's text at zoom −10 (tiny by design: the reference's popup is `SCI_SETZOOM −10` too); `04-ansichar.png` — the six-column list with row 65 = `65 / 41 / A / &#65;` selected in the panel's unfocused grey.
- Disk: `config.xml` md5 `6d6a673f788fd3c90a1fce60304553b0` and `session.xml` md5 `51c0621cf189fb0eba41dc4658938fa9` after the phase, both stable across every run of it. The two new attributes are the only new state: `docPeekOnTab="no" docPeekOnMap="no"` in the root-level MISC line, i.e. the reference's own defaults, and the suite's peek section restores both to `no` (the Phase-49 lesson about `saveConfig_xml()` only serializing applies — the test calls `writeMiscConfig()` first). Reference repo `git status --porcelain` clean; all port instances quit after verification.

**Decisions locked:** the map, the overlay and the map's content view live in one file (`NppDocumentMapPanel.{h,mm}`) because the Windows original is one file with three classes; the map is a **real second Scintilla view of the same document** rather than a rendered thumbnail, because that is what makes the fold, wrap, syntax, RTL and colour hops verbatim instead of re-invented; the overlay is a **subview** of the panel rather than a layered child window, so `doMove` only has to follow the map view's frame and `WM_MOVING` has no equivalent to forward; the two fills are non-overlapping (lesson 6); the peeker is one `NSPanel` + one `NppEditorView`, `documentPeeker` stays pure and the create lives in the hover hop (lesson 5); the ASCII panel reuses the Phase-49 row-paint model (the row view paints fill + label + focus frame, one empty cell per row) because the reference's own list is the same common control; `insertString`'s 9-character cap, the `getHtmlName` table's 45-only exception, the per-column double-click rule, the sticky `isTemporarilyShowing`, the inverted `isFolded` and the Wine-unverifiable band are kept, not fixed.

**Known gaps (by design):** the peeker's and the map's `NppDarkMode` handling (the popup's border, the map's `setBorder`, the dark icon variants, the `DWS_USEOWNDARKMODE` rendering) is Phase 55, and both panels' theme-refresh hops are its seam; the Preferences ▸ Backup/General checkboxes for the two peek attributes are Phase 51+ (the *values* are read, written and honoured now); the panel titles and the `DocumentMap/PanelTitle` + `AsciiInsertion/PanelTitle` localization attributes are Phase 58, as is the RTL text-direction rendering itself (`changeTextDirection:` is wired, the glyph flip is not); the keep-state boot restore of a docked map is not ported — the port restores **no** dockable panel at boot, the documented seam of the earlier panels. **Carried from Phase 48 (Phase-17 surface, unchanged here):** the docked container's caption/tab-strip compositing and its active/inactive caption colour.

**Reference-document disclosure:** the reference app was used for screenshots only (its Document Map and Character Panel were opened and closed, and its Document Map renders blank under Wine — lesson 10); its scratch buffer still carries the state disclosed in the Phase-46 recap and nothing was ever saved. The port's own `config.xml` gained exactly the two new MISC attributes, both at their shipped default `no`, and no other state.

## Phase 51 — Preferences dialog: shell + page machinery + General + Search Engine ✅ (2026-12-01)

**Goal:** the dialog every other phase's checkbox eventually lives in. `IDD_PREFERENCE_BOX` is Notepad++'s largest dialog by page count — a 580×235-DLU shell whose entire client is a 24-entry category **listbox** and one `Close` button, with 24 child `WS_CHILD | DS_CONTROL` dialogs swapped in and out of the same rectangle. This phase lands the shell, the **complete** page machinery (registry, selection → page swap, name/index lookups, the localization rename hook, the deep link, teardown) and the **two pages whose controls are already wired to live port code** — General (menu bar / status bar / right shortcuts / dialog font) and Search Engine (`IDM_EDIT_CHANGESEARCHENGINE`'s target, live since Phase 31). The other 21 page bodies arrive in 52–54; their list entries, page views, selection and deep-link behaviour are live now.

**What was built:**
- **The shell + pages (`Sources/App/NppPreferenceDialog.{h,mm}` 224 + 1,655)** — `preferenceDlg.{h,cpp}` (452 + 7,448) + `preference.rc`'s `IDD_PREFERENCE_BOX` and the two page templates + `preference_rc.h` + `ControlsTab.h`'s `DlgInfo`. Ten objects: `NppPreferenceDialog` (`PreferenceDlg`), `NppPreferencePage` (the `DlgInfo` record — child window + `_name` + `_internalName` — and the shared control factory: `labelAtX:`/`checkAtX:`/`radioAtX:`/`dropDownAtX:`/`editAtX:`, `groupBoxAtX:`, `registerControl:forId:` = `GetDlgItem`), `NppGeneralPreferencePage`, `NppSearchEnginePreferencePage`, `NppPreferenceContentView`, `NppPreferenceListView`, `NppPreferenceListRowView`, `NppGroupBoxView`, `NppFrameOverlayView` and `NppControlInfoTip`.
- **The 24-entry registry** — `kPageEntries[]` (the list's order: General … MISC.) and `kCreationOrder[]` (`cpp:240-312`: General, Toolbar, Tabbar, Editing 1/2, DarkMode, Margins, **Misc**, NewDocument, DefaultDirectory, RecentFilesHistory, FileAssoc, **Print**, **Searching**, Language, Indentation, Highlighting, Backup, AutoCompletion, MultiInstance, Delimiter, Performance, CloudAndLink, SearchEngine). The two orders are **not** the same order and the reference keeps both, so the port has both tables and indexes the pages by id.
- **The page machinery** — `showDialogByIndex:` (`cpp:632-640` — hide all, show one), `showDialogByName:` (`:622-630`), `getIndexFromName:` (`:560-572` — matches the **internal** names, `L"SearchEngine"`, `L"MISC"`, …), `setListSelection:` (`:574-587`, the `LB_GETTEXT` + `LB_SELECTSTRING` dance and its >255-character bail), `renameDialogTitle:newName:` (`:589-620`), `goToSection:ctrlID:` (`:206-232` — select, show, focus the list, focus the control, pop the balloon), `destroy` (`:642-666`, **including its two omissions** — `_cloudAndLinkSubDlg` and `_searchEngineSubDlg` are never torn down), `getListSelectedIndex` (`LB_GETCURSEL`) and `listTitleAtIndex:` (`LB_GETTEXT`, i.e. the *list's* text, which `renameDialogTitle` changes while `DlgInfo::_name` stays put).
- **The category list** — `LBS_NOINTEGRALHEIGHT | WS_VSCROLL | WS_HSCROLL` → a headerless single-column `NSTableView` in a scroll view with the frame always on, one row per page at `(215 × 1.5) / 24 = 13.4375 pt`, the row view painting the `#4F94F3` fill, the white label and the focus hatch, and `keyDown:` forwarding arrows/Page keys so the caret moves like the listbox's.
- **`NppControlInfoTip`** (`MISC/Common/Common.cpp:2380-2450` `ControlInfoTip`) — the one-balloon-at-a-time tracked tooltip: `TTS_BALLOON` + `TTF_TRACK` + `TTM_TRACKPOSITION` → a borderless, mouse-transparent, non-activating `NSWindow` at the control's **centre-x** (the tip's own top-left corner, so it hangs to the right), `25 / kDLU` pt above the control's top; `TTM_SETMAXTIPWIDTH 200` → `kTipMaxWidth = 200 / 1.5` pt; `IDT_HIDE_TOOLTIP` 2000 ms → a generation-guarded auto-hide; the palette of `COLOR_INFOBK` `#FFFFE1` / `COLOR_INFOTEXT` / `COLOR_WINDOWFRAME` with square corners (`Common.cpp` sets no `TTM_SETTIPBKCOLOR`).
- **The General page** (`rc:37-56`, `cpp:766-987`) — the four `BS_CENTER` group boxes (Localization / Menu / Status Bar / Dialog Font) at their rc coordinates, the three checks (`IDC_CHECK_HIDEMENUBAR` 6122, `IDC_CHECK_HIDERIGHTSHORTCUTSOFMENUBAR` 6132, `IDC_CHECK_HIDESTATUSBAR` 6134 — the second title keeping the full-width `＋ ▼ ✕` glyphs), the localization combo (English only — the port has no `localization.xml` until 58, which is exactly the list the reference shows with no pack installed), the eleven dialog-font sizes, and the font-family combo fed from `NppParameters::getFontList()`.
- **The Search Engine page** (`rc:599-611`, `cpp:7131-7236`) — the four radios (`se_duckduckgo`/`se_google`/`se_yahoo`/`se_stackoverflow`) + `se_custom` + the edit, the `Enable` gate on the edit, and the `NppGUI::_searchEngineChoice`/`_searchEngineCustom` writes; `IDM_EDIT_CHANGESEARCHENGINE` (`NppCommands.cpp:888-893`) now shows the dialog and selects this page.
- **The main-window seams (`AppDelegate.mm`)** — `setMenuBarShown:` and `setMenuRightShortcutsHidden:` (NPPM_HIDEMENU `NppBigSwitch.cpp:3511-3527`, NPPM_INTERNAL_HIDEMENURIGHTSHORTCUTS `:4447-4470`) and the existing `statusBarHideHandler` (NPPM_HIDESTATUSBAR `:3533-3548`), all three reading `_menuBarShow` / `_hideMenuRightShortcuts` / `_statusBarShow` at boot; `NppMenuBarView -setRightShortcutsHidden:` + `rightShortcutsHidden` (the `＋ ▼ ✕` cells) and the `relayoutBars` hop the menu bar's visibility needs; the `Need2Restart2ShowMenuShortcuts` `NSAlert` (`preferenceDlg.cpp:899-906`) with the function-static `isFirstShow` that flips only in the unchecked branch.
- **Persistence (`NppCore`)** — the four `NppGUI` fields the pages own (`_menuBarShow`, `_hideMenuRightShortcuts`, `_fontDlgSize` = 8, `_fontDlgName` = `DEFAULT_DLG_FONT`, `NppBaseTypes.h`/`Parameters.h`), `DEFAULT_DLG_FONT` kept verbatim as `L"MS Shell Dlg"`; the three chapter readers (`Parameters.cpp:1168-1190` — `StatusBar`, `MenuBar`, `DialogFont`) and the three writers (`:3086-3200`), plus `writeMiscConfig()`'s `hideMenuRightShortcuts` — all four driven from `quitSessionTail`, because the reference writes them in `writeGUIParams` **only at exit** (`Parameters.cpp:8037-8060`, `:8165`).
- **The dispatcher** — the lazy `preferenceDialog` accessor (`Notepad_plus.h:364` member, `Notepad_plus.cpp:366` init: the object exists at startup, its *window* is created on the first `doDialog`), `IDM_SETTING_PREFERENCE` (`NppCommands.cpp:3514-3524`) and `IDM_EDIT_CHANGESEARCHENGINE` live, and the Style Configurator's `IDC_GLOBAL_GOTOSETTINGS_LINK` deep link now reaching `goToSection:ctrlID:` (`WordStyleDlg.cpp:329-336` → `NppBigSwitch.cpp:3711-3719`).
- **QA hook `NPP_QA_PHASE51=general|searchengine|balloon|chrome`** — `general` opens the dialog on page 0; `searchengine` runs `IDM_EDIT_CHANGESEARCHENGINE`, clicks the custom radio and types a URL (the state the reference's own Search-on-Internet flow produces); `balloon` runs `goToSection(General, IDC_CHECK_HIDESTATUSBAR)` twice, the second time just before the capture so the shot lands inside the 2000 ms lifetime; `chrome` clicks both Menu checks.

**Lessons this phase:**
1. **`CB_ERR` is `-1`, `NSNotFound` is `NSIntegerMax`, and they are not the same sentinel.** The Phase-51 check compared `-indexOfSelectedItem` (a real `CB_ERR` −1) with `NSNotFound`, never matched, and then asked for `itemTitleAtIndex:-1` — which raises. The exception unwound out of `applicationDidFinishLaunching`, so the app sat **idle in `-[NSApplication run]`** with no summary line and no exception text in the log. Symptom to remember: a suite that stays alive but silent is an exception during launch, and the way to find it is bisecting `NSLog` probes, not `sample`.
2. **The reference's two selection paths behave differently on purpose.** `LBN_SELCHANGE` (`cpp:523`, compared against `CBN_SELCHANGE` — both are 1) runs the page swap *from the notification*, while `LB_SETCURSEL` (`goToSection`) and `LB_SELECTSTRING` (`setListSelection:`) send **no** notification and call `showDialogByIndex` explicitly. `NSTableView`'s selection delegate fires for *both*, so the programmatic paths carry a guard and call the swap themselves; `selectListRowFromClick:` is the click-only seam.
3. **The page creation order is not the list order.** MISC is created 8th and listed last; Print and Searching are created 12th/13th and listed 15th/16th. One table for the list, one for `cpp:240-312`, both verbatim — collapsing them breaks the deep link's index math and the "`General` is the page displayed at creation" rule (`cpp:242`).
4. **`renameDialogTitle` renames the list's string, not the record's.** `LB_DELETESTRING` + `LB_INSERTSTRING` leave `DlgInfo::_name` and `_internalName` untouched, so afterwards `getIndexFromName:@"SearchEngine"` still matches while the list shows the localized text. In AppKit the data source owns the strings, so the repaint is `reloadDataForRowIndexes:columnIndexes:`; `removeRowsInIndexSet:`/`insertRowsInIndexSet:` desynchronize the row count from the data source and abort the whole suite.
5. **`CB_FINDSTRING`'s `wParam` is `1`, not `-1`, in both calls** (`:829`, `:834`). The scan therefore starts at index 2 and wraps (`2, 3, …, n-1, 0, 1`), so a stored family that has a longer sibling in the `CBS_SORT` list — `Arial` next to `Arial Narrow` — resolves to the **sibling**. The port walks `(step + 2) % n` case-insensitively, and `CB_SETCURSEL, CB_ERR` is `selectItem:nil`.
6. **`DEFAULT_DLG_FONT` is a Windows *logical* font.** `L"MS Shell Dlg"` is in no macOS family list, so the reference's own `CB_ERR` branch leaves the Name combo **unselected** here, while the reference's screenshot shows the text — because Wine enumerates the alias as a real family. Same code, different font list: the empty combo is the faithful result, and the constant stays verbatim.
7. **AppKit overrides the *stroke* colour inside `drawSelectionInRect:`** (fills are honoured). A dashed `NSBezierPath` there is drawn in the selection colour itself and disappears into the highlight, so the focus hatch is painted as one-device-pixel `NSRectFill`s.
8. **The focus rectangle's colour is not a constant either.** It reads `#C26F29` over the `#4F94F3` highlight — the hatch brush Wine composes from the frame colour and the selection colour — 2 device px on / 2 off, one device px thick, on the row's own rect, inset one device pixel because the port's 1-px list frame owns the row's outermost pixel.
9. **`LBS_NOINTEGRALHEIGHT` decides the row pitch, not the font:** the client height divided by the item count, `215 × 1.5 / 24 = 13.4375 pt` (13.44 pt measured on the reference). Deriving it from the font would have made the 24 rows overflow the box.
10. **The reference's dialog units are not square.** Its capture measures 1.5 pt per DLU horizontally and 1.621 vertically (at its 150 % scale). The port keeps its single 1.5 pt/DLU mapping on both axes — the convention since Phase 22 — which is the one systematic geometric delta of this phase (the page panel's x 172.5 → 862 pt and the list's x 15 → 165 pt are identical, the vertical deltas grow with y). Documented, not fudged.
11. **A tooltip sizes its own window from the control's text metrics.** `sizeWithAttributes:` came back ~4 pt narrow for the Go-to-Settings string and clipped the last word against the window's edge; the label's `fittingSize` (with `setWraps:` + `preferredMaxLayoutWidth` at the 200/1.5 pt cap) is what the window is sized from.
12. **Colours stay `colorWithSRGBRed:` port-wide, and captures of them are P3-shifted.** A declared `#4F94F3` reads `(96,146,236)` in a screenshot where the reference's raw GDI reads `(79,148,243)`. That is one colour-space conversion at composition, not a wrong constant, and it is recorded in `PLATFORM_MAPPING.md` rather than patched per file.

**Verification:**
- Build: **zero errors / zero warnings**.
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 2164 ✅` (**69 new Phase-51 checks**, baseline 2095→2164, in 10 sections + a full state restore): the member object vs the window that waits for it; the 24-entry `_wVector` (titles, internal names, creation order, the eleven empty page views, the two populated ones); the two selection paths behaving differently (a click swaps and runs the notification, `setListSelection:` and `goToSection` swap without it); `renameDialogTitle` (the list's text changes, `DlgInfo::_name` and `getIndexFromName` do not, an unknown internal name fails); `goToSection` (select + show + focus, `ctrlID == -1` skipping the focus/balloon block, a control id from another page failing); the General page (the three checks' initial states read from `_statusBarShow`/`_menuBarShow`/`_hideMenuRightShortcuts`, the three handlers firing, the `isFirstShow` box's once-per-process rule, the localization combo's single English entry, the eleven sizes, the CB_ERR-beyond-the-eleven case, the font list, the `wParam 1` search order and its sibling-match quirk, the `DEFAULT_DLG_FONT` fallback, `CB_SETCURSEL, CB_ERR` clearing the selection); the Search Engine page (the four radios + custom + the edit's enable gate, the choice/custom round trip through `NppGUI`, `IDM_EDIT_CHANGESEARCHENGINE` selecting the page); close-hides-never-destroys; the four chapters the exit writes (`<GUIConfig name="StatusBar">hide</GUIConfig>`, `<GUIConfig name="MenuBar">hide</GUIConfig>`, `<GUIConfig name="DialogFont" size="14" fontName="Courier New"/>` with the raw size and no clamp, `hideMenuRightShortcuts="yes"` in MISC) and their read-back; and `destroy()` leaving exactly the two pages the reference leaves. Stable over two consecutive plain launches of the final binary.
- Screenshots: `qa/phase51/01-general.png` — the shell at 870×385 pt with the 24 categories, row 0 highlighted `#4F94F3` with its white label and the `#C26F29` focus hatch, the four `BS_CENTER` group boxes with their titles breaking the top line, and the Name combo empty (lesson 6); `02-searchengine.png` — the page `IDM_EDIT_CHANGESEARCHENGINE` selects, with the custom radio on and its edit holding the typed URL (the reference's own state after Search-on-Internet ▸ Set your search engine); `03-goto-tip.png` — `goToSection`'s balloon over the Hide check, `#FFFFE1`, one line, hanging right of the control's centre-x; `04-menu-checks.png` — both Menu checks on, the menu bar hidden and the `＋ ▼ ✕` cells gone. Compared against the reference's own `p51-general.png` and `page-21.png` at 2 px/pt: the page panel, the list, the row pitch, the group-box lines and the selection all land on the same device pixels; the deltas are lesson 10's vertical scale and AppKit's own control glyphs.
- Disk: `config.xml` md5 `69fbf0d3…` and `session.xml` md5 `51c0621cf189fb0eba41dc4658938fa9` (unchanged since Phase 50) after the phase, both stable across every run of it. The only new state is the reference's own MISC attribute, `hideMenuRightShortcuts="no"`; the three new chapters are written **only at exit** (like the reference's `writeGUIParams`) and every run of this phase ends in `pkill -9`, so they are absent from the file — the round trip is proven in the suite, which redirects `_userPath` to a temporary directory and calls `nppParam.load()` before writing (a writer without that load writes into the real `config.xml`: it happened once this phase and the file was restored, the polluted copy kept at `/tmp/p51/config.polluted.xml`). Reference repo `git status --porcelain` clean; all port instances quit after verification.

**Decisions locked:** the shell, the ten view classes and both pages live in `Sources/App/NppPreferenceDialog.{h,mm}` because the Windows original is one `.cpp` with all 24 pages in it; `_statusBarShow` **stays in `NppAppDefaults`** (the Phase-16 seam every status-bar hop already reads) rather than moving to `NppGUI`, and the three new fields go to `NppGUI` where the reference has them; persistence mirrors the reference's **exit-only** `writeGUIParams` — the pages write the fields and post their messages immediately, the file is written on quit; the close box **hides, never destroys** (verified on the reference); the list is a `NSTableView` whose row view paints fill + label + focus hatch (the Phase-49/50 model), with the frame as a sibling overlay so it is never clipped by the clip view; `NppControlInfoTip` is one shared window, not a per-control tooltip attached to the control, because the reference's `_gotoTip` is one member that is re-shown; the 21 empty page views are real `NppPreferencePage` objects, so 52–54 fill in `loadSettings` + `initWithDisplayName:` without touching the shell; `DEFAULT_DLG_FONT`, the `wParam 1` search order, `renameDialogTitle`'s untouched `DlgInfo::_name`, the `isFirstShow` box, the >255-character bail in `setListSelection:` and `destroy`'s two omissions are kept, not fixed.

**Known gaps (by design):** the 21 remaining page bodies are Phases 52–54 (their entries, views, selection, deep links and `destroy` behaviour are live now, so those phases add controls only); `NppDarkMode`'s handling of this dialog (`autoSubclassAndThemeChildControls` `cpp:341`, the `CTLCOLOR` handlers `:369-378`, `WM_PRINTCLIENT` `:380-387`, `NPPM_INTERNAL_REFRESHDARKMODE` `:389-447`) is Phase 55, and the palette helpers (`ShellBackground`, `PageBackground`, `ControlFrame`, `ListSelectionFill`, `ListSelectionFocus`) are its seam; the Localization combo's installed-pack list and the `changePreferenceDlgLang` / per-page `renameDialogTitle` i18n feed are Phase 58 (`renameDialogTitle` is ported and stands ready); `DPIManagerV2`'s `PER_MONITOR_AWARE_V2` dance around `create` and the `WM_DPICHANGED` re-scale of the 22 pages (`cpp:488-517`) is Tier-2 (AppKit's backing-scale handling + the port's fixed 1.5 pt/DLU); `IDM_SETTING_EDITCONTEXTMENU` (the `contextMenu.xml` editor) stays a no-op until its page exists; the dialog-font combo's *effect* on the port's own dialogs is nothing yet — the reference itself needs a restart, and the port's dialog font is the single `DialogFont()` helper.

**Reference-document disclosure:** the reference app was not run during this phase — the two page captures it supplied (`p51-general.png`, `page-21.png`) were taken earlier and are the pixels this phase was measured against; its `config.xml` (md5 `d5b5d7c8…`) and `session.xml` (`e856dc13…`) are byte-identical to their pre-phase values. The port's own `config.xml` gained exactly one attribute, at its shipped default.

## Phase 52 — Preferences ▸ Margins/Border/Edge + New Document ✅ (2026-12-01)

**Goal:** the two pages that talk straight to the editor. **Margins/Border/Edge** (`preference.rc:211-253` — 6 `BS_CENTER` group boxes, 7 radios, 6 checkboxes, 4 trackbars, one `ES_MULTILINE` column-position edit and an `SS_NOTIFY` `(?)` help tip) is the reference's `MarginsBorderEdgeSubDlg` (`initScintParam` `preferenceDlg.cpp:3008-3072`, `run_dlgProc` `:3074-3662`): every control writes a `ScintillaViewParams` field and posts a main-window message that re-styles the live views. **New Document** (`rc:257-281` — 19 controls) is `NewDocumentSubDlg` (`:3664-3953`): the EOL-format trio, the encoding sextet + a 10×10 other-codepage radio + the codepage combo, the `CBS_SORT` Default Language combo and two document-behaviour checks — all write `NppGUI::_newDocDefaultSettings` and post nothing. Both pages' state lives in two config chapters: `<GUIConfig name="ScintillaPrimaryView">` (reader `feedScintillaParam` `Parameters.cpp:7151-7357`, writer `:7490-7627`) and `<GUIConfig name="NewDocDefaultSettings">` (reader `:6517-6580`, writer `:7917-7930`). The remaining 20 page bodies are re-grouped into **Phase 53** (Toolbar, Tab Bar, Editing 1, Editing 2, Dark Mode, Default Directory, Recent Files History, File Association, Language, Indentation, Highlighting) and **Phase 54** (Print, Searching, Backup, Auto-Completion, Multi-Instance & Date, Delimiter, Performance, Cloud & Link, MISC).

**What was built:**
- **The state home (`NppCore/include/NppScintillaViewParams.h`, 91 lines)** — the reference's `Parameters.h:902-930` `ScintillaViewParams` struct verbatim, default `_folderStyle = FOLDER_STYLE_BOX` (`:912`) included, and `NewDocDefaultSettings` (in `NppAppDefaults.h:73` since Phase 8) completed with the `_udl`/`_addNewDocumentOnStartup`/`_useContentAsTabName` fields the chapter round-trips. **One** `ScintillaViewParams _svp` inside `NppParameters` (`getSVP()`/`svp()`), and `nppSharedSvp()` (`NppEditorView.mm:51`) is that object — the reference's `NppParameters::getInstance().getSVP()` — so page, config reader, writer and every runtime seam share one state.
- **The readers (`Parameters.cpp`)** — the `ScintillaPrimaryView` branch (`:1193`) + `feedScintillaParam` (`:1412`): the retro `yes`/`no` parse, the `folderMarkStyle` string→enum (`simple|arrow|circle|box|none|default`), the `_borderWidth`/`_paddingLeft`/`_paddingRight`/`_distractionFreeDivPart` clamps, and `edgeMultiColumnPos` through the verbatim `str2numberVector` (empty → no edge, garbage → the old vector stays, columns capped at `MAX_PATH`); the `NewDocDefaultSettings` branch (`:1203`): `encoding="0"` → forced `uniUTF8` with `_openAnsiAsUtf8` AND-false on a UTF-8 system, `format="7"` → `osdefault`, the quoted `codepage`, the `lang`/`udl` resolution.
- **The writers** — `writeScintillaParams()` (`:3495`) and `writeNewDocDefaultSettings()` (`:3646`), both wired into `quitSessionTail`; **Tier-2 deviation (documented):** the port's writer family upserts the `<GUIConfig>` as a direct child of `<NotepadPlus>` — the reference nests it under `<GUIConfigs>`, and the port's reader reads both shapes.
- **The runtime seams** — `NppEditorView`: `hasMarginShown:` (`:1127`, `ScintillaEditView.h:385-387` verbatim), `applyEdgeMultiSetSize` (`:1136` — the `NPPM_INTERNAL_EDGEMULTISETSIZE` body: one column → `SCI_SETEDGECOLUMN` + `EDGE_LINE`/`EDGE_BACKGROUND` by `_isEdgeBgMode`, N columns → `EDGE_MULTILINE`, zero → `EDGE_NONE`), `updateTextZonePadding` (`:1195` — `SCI_SETMARGINLEFT/RIGHT`), `applyChangeHistoryState` (`:1206` — the four `changeHistoryState` enum values → `SCI_SETCHANGEHISTORY` flags) and `setBorderEdge:` (`:1342` — `WS_EX_CLIENTEDGE` → `scrollView.borderType` `NSBezelBorder`/`NSNoBorder`); `NppViewManager relayoutPanes` (`:232`, inset math `:249-257` — the editor inset by `2 × _borderWidth` on every side, the `TAB_HIDE` no-inset quirk verbatim); `NppCommandDispatcher`: `toggleMarginShown:` (`:1672`), `setFoldSymbolStyle:` (`:1690`), `applyChangeHistoryEnabled` (`:1703` — `NppBigSwitch.cpp:3632-3669` verbatim, function-static `stopActionUntilNextSession` and the once-per-process `ChangeHistoryEnabledWarning` `NSAlert` included), `setEditorBorderEdge:` (`:1724`), `relayoutDocumentArea` (`:1747`), `nameStrForCommand:`/`commandIdForLangType:` (`:2104`/`:2111` — the menu-name table behind the Default Language combo) and the three Change-History ids in `validateMenuItem:` (`:9758`, answered from the two `_svp` flags).
- **The startup seam (`AppDelegate.mm:797`)** — `[dispatcher applyChangeHistoryEnabled]` after the two `applyScintillaViewParams`: the reference's window-creation `NPPM_INTERNAL_ENABLECHANGEHISTORY` (`Notepad_plus_Window.cpp:343`). Neither side's `configView` applies the CH state, and this seam was simply missing until now — the Change History margin (width 3) shows at startup by default, as on Windows.
- **The Margins page (`NppMarginsPreferencePage`, `NppPreferenceDialog.mm:1365-1899`)** — every control at its rc coordinates; `initScintParam` reflected verbatim (fold radio from `_folderStyle`, the Line Number pair gated by `_lineNumberMarginShow`, the four sliders from `_borderWidth`/`_paddingLeft`/`_paddingRight`/`_distractionFreeDivPart` with their value labels, the column edit from `edgeMultiColumnPosAsString`, Background mode enabled only for a single-column edge, the CH checks from the two flags, and the `EditNumSpaceProc` subclass of `:3071`); `WM_HSCROLL` (each slider → field → value label → live seam); `WM_COMMAND` (the LN check gates its radios, the five fold radios write + post, No edge → `_showBorderEdge` + `NPPM_SETEDITORBORDEREDGE`, Background mode → `_isEdgeBgMode` + `EDGEMULTISETSIZE`, the CH pair with the reference's `disable`/`margin`/`indicator`/`marginIndicator` enum computation and its alert branch); `EN_CHANGE` on the column edit → `str2numberVector` → the Background-mode re-gate → `EDGEMULTISETSIZE` (`:3308-3334`).
- **The New Document page (`NppNewDocumentPreferencePage`, `:1918-2330`)** — `WM_INITDIALOG` (`:3682-3810`): the format + encoding radios from `_newDocDefaultSettings`, the ANSI radio + "Apply to opened ANSI files" disabled on a UTF-8 system (`makeOpenAnsiAsUtf8` `:3664-3670`), the other-codepage radio + codepage combo (46 entries; blank + disabled when `_codepage == -1` — the reference never `CB_SETCURSEL`s it, and `selectItemAtIndex:-1` reproduces that unselected read-back, so `CB_GETITEMDATA(CB_GETCURSEL)` answers `-1`), and the Default Language combo: the lexer titles via `nameStrForCommand` (skipping `L_TEXT`/`L_USER`/`L_JS_EMBEDDED`), the UDL names appended (Phase 39's boot state = 0 UDLs), `CBS_SORT` ordering the *added* items, then `CB_INSERTSTRING, 0` for "None (Normal Text)"; the selection is a `CB_GETITEMDATA` scan with the `L_USER` UDL-name special case. `WM_COMMAND` (`:3841-3917`) writes fields and posts nothing — the settings are read when the next document is created; the two bottom checks write `addNewDocumentOnStartup`/`useContentAsTabName`.
- **Three shared helpers + one filter** — `sliderAtX:…interval:` (`:721`/`:895`: `TBM_SETPAGESIZE` → `altIncrementValue`; the rc's `TBS_AUTOTICKS | TBS_NOTICKS` pair means tickless, and the SDK has no `tickMarksHidden`, so the helper simply adds no tick marks); `NppHelpTipStatic` (`:513` — the `(?)` `SS_NOTIFY` + `createToolTip` port: `COLOR_HOTLIGHT` `#0066CC` while enabled, `COLOR_GRAYTEXT` when not (`WM_CTLCOLORSTATIC` `:3129-3136` → `onCtlColorDlgLinkText`), the balloon on 200 ms hover and on click through `NppControlInfoTip`'s new `lifeSeconds:` API — the tracked go-to tip keeps its 2 s, the help tip gets `INT16_MAX − 1` ms); `multiLineEditAtX:` (`:730` — `ES_MULTILINE` → `maximumNumberOfLines`); the digits/spaces filter `textView:shouldChangeTextInRange:replacementString:` — `EditNumSpaceProc` (`:1865-1943`) + `hasOnlyNumSpaceInClipboard` (`:1827-1862`): while a field edits, AppKit installs the control's delegate (the page) on the shared field editor, so the `WM_CHAR` subclass maps to this hook, and a paste arrives as one insertion — the reference's clipboard pre-clear is covered by the same test.
- **AppKit radio groups** — AppKit groups radios by **superview + action**, while the rc separates them with `WS_GROUP`, so the two split groups got their own forwarding actions: `lineNumberRadioChanged:` (the Line Number pair) and `eolRadioChanged:` (the EOL trio); the fold five and the encoding sextet keep `radioChanged:`.
- **QA hook `NPP_QA_PHASE52=margins|edge|newdoc|border|idle`** — the first three drive the dialog through `selectListRowFromClick:` (the `LBN_SELCHANGE` path; `showDialogByIndex:` alone is the reference's programmatic path and does not move the list caret); `border` sets `_borderWidth` 0 + No edge on the main window; `idle` captures the untouched default window.

**Lessons this phase:**
1. **AppKit's radio group is "same superview + same action", not `WS_GROUP`.** The first build shared `radioChanged:` between the fold five and the Line Number pair, so AppKit merged the rc's two groups into one: `initScintParam` checked the radio the enum maps to and the auto-grouping immediately cleared the other page group. The `WS_GROUP` split must be re-expressed as separate (forwarding) actions — same rule for the EOL trio vs the encoding sextet.
2. **`NSNotFound` vs `CB_ERR` again — from the other side.** The Default Language selection scans `CB_GETITEMDATA` for the stored `LangType` and compares against `-1` (`CB_ERR`), never `NSNotFound`; and the *blank* other-CP combo is `selectItemAtIndex:-1` — AppKit's own no-selection — which is what makes `CB_GETITEMDATA(CB_GETCURSEL)` read back `-1`, the state the reference leaves it in when `_codepage == -1`.
3. **`showDialogByIndex:` does not move the list caret — and that is faithful.** The first QA shots showed `page=0`: the page swapped while the list still highlighted row 0, because the reference's programmatic selection never repaints the list either. QA, like a user, goes through `selectListRowFromClick:`.
4. **The test can be the bug.** The `CBS_SORT` check flagged `ActionScript | Ada` — a *correctly sorted* pair — because the comparison direction was reversed. Making the check self-diagnosing (report the first bad pair) is what exposed the test; the port's list was in order all along.
5. **The language combo sorts the added items but not the first.** `CB_INSERTSTRING, 0` runs *after* the `CBS_SORT` insertions (`:3790`), so row 0 is "None (Normal Text)" by construction and the sort invariant starts at row 1.
6. **`stopActionUntilNextSession` is a function-static** (`NppBigSwitch.cpp:3632-3669`): after a full Change-History disable, every later `NPPM_INTERNAL_ENABLECHANGEHISTORY` in the process is a no-op — the restart quirk, ported verbatim. Suite consequence: the final restore asserts the `_svp` fields, the menu answers, border, fold, padding and insets — not the live CH margin.
7. **The once-per-process `ChangeHistoryEnabledWarning` `NSAlert` is app-modal**, so the suite never enters the branch that raises it — the same rule as Phase 51's `Need2Restart2ShowMenuShortcuts`: only the alert-free else branches of the CH state machine are exercised.
8. **Both sides' startup CH seam was missing until this phase.** `configView` applies no CH state on either side; the reference sends `NPPM_INTERNAL_ENABLECHANGEHISTORY` at window creation (`Notepad_plus_Window.cpp:343`). Without it the port showed no CH margin at startup even with the default settings; with it the default state matches Windows (`qa/phase52/05-default-inset2.png` — margin 3, width 3).
9. **There is no "Haskell quirk" in `nppLangTypeToCommandID`.** A misread of concatenated `sed` output suggested `L_CPP` mapped to Haskell's menu id; the port matches the reference verbatim. Read case labels out of the file, not out of a piped grep.
10. **The pane views are not flipped, and the border inset is real.** `_borderWidth 2` — the *default* — lays the editor at `y = 2 × inset`, `width − 3 × inset`, `height − barH − 3 × inset`, and `_borderWidth 0` lays it flush; the `TAB_HIDE` no-inset quirk is verbatim — with the tab bar hidden the editor ignores `_borderWidth` entirely. QA shots from earlier phases predate both behaviours.
11. **The rc's 70-DLU EOL radios fit Windows' 8-pt dialog font but truncate `Windows (CR LF)` in the port's font** — widened to 100 DLU, still inside the group box; the documented font-metric deviation, same family as Phase 51's.
12. **Distraction-free mode is unported**, so the padding seam's distraction-free branch is unreachable (documented Tier-3) — the slider still runs 3..9 and writes `_distractionFreeDivPart`, and the chapter round-trips it.

**Verification:**
- Build: **zero errors / zero warnings** (`/tmp/p52/build14.log`).
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 2250 ✅` (**86 new Phase-52 checks**, baseline 2164→2250, stable over two consecutive runs): `str2numberVector`'s rules (empty / digits+spaces / garbage keeps the old vector / the cap); `nppSharedSvp()` being the `NppParameters` object itself (one state home); the live seams — `hasMarginShown:` for all five margins, fold `NONE` hiding the fold margin and `BOX` showing 14 px, `setEditorBorderEdge:` → bezel/none, the border-width inset (default 2 insets the editor, 0 lays it flush), `applyEdgeMultiSetSize` 0/1/N columns + background mode, padding → `SCI_GETMARGINLEFT/RIGHT`; the Margins page — `initScintParam` reflecting every control from `_svp`, the fold radios + the gated LN pair, No edge → field + bezel, the Background-mode single-column rule, the column-edit `EN_CHANGE` re-gate, the digits/spaces filter (`12 30` and the empty insertion accepted, `1a` and `1;2` rejected), the slider → field → label hop, the CH pair → the four enum values + margin visibility + the `validateMenuItem:` answers; the New Document page — the radios from `_newDoc`, ANSI + other-CP disabled on a UTF-8 system, the codepage combo's 46 entries blank + disabled (`_codepage == -1` read-back), the language combo (row 0 `None (Normal Text)`, sorted from row 1, the `Python` selection, the `CB_GETITEMDATA` round trip, zero UDLs at the Phase-39 boot state), the two bottom checks; the config round trip — `ScintillaPrimaryView` (retro `yes`, the clamps, the `edgeMultiColumnPos` string, the `folderMarkStyle` names) and `NewDocDefaultSettings` (`encoding="0"` forcing UTF-8, `openAnsiAsUTF8` AND-false, `format="7"` → `osdefault`, the quoted `codepage`) written + re-read; and the full restore.
- Screenshots: `qa/phase52/01-margins.png` — the page at its defaults (Box tree checked — the reference's own `_folderStyle` default, `Parameters.h:912`); `02-edge.png` — the edge driven to multi-column + Background mode + border width 6 (Background mode greyed with more than one column, exactly the `canBeBg` rule); `03-newdoc.png` — ANSI + "Apply to opened ANSI files" greyed on a UTF-8 system, the codepage combo blank + disabled; `04-border-inset0.png` — the main window with `_borderWidth 0` + No edge: the editor flush inside its pane; `05-default-inset2.png` — the untouched window: the 2-pt inset, the bezel, and the Change History margin at startup.
- Disk: `config.xml` md5 `69fbf0d3…` and `session.xml` md5 `51c0621cf189fb0eba41dc4658938fa9` — unchanged after the phase. The live file's stale plural `<GUIConfigs>` block is invisible to the reader, and the two new chapters are written **only at exit** (like the reference's `writeGUIParams`) while every run of this phase ends in `pkill -9` — so they stay out of the file, and the round trip is proven in the suite, which redirects `_userPath` to a temporary directory and calls `nppParam.load()` before writing. Reference repo `git status --porcelain` clean; the reference's `config.xml`/`session.xml` mtimes (05:58) predate every run of this session and its running instance (started 08:07) was not launched by this phase; all port instances quit after verification.

**Decisions locked:** the single `ScintillaViewParams _svp` in `NppParameters` + `nppSharedSvp()` — one state home, no parallel copies; the two chapters upserted as direct children of `<NotepadPlus>` — the documented Tier-2 placement deviation (the reader reads both shapes); `setBorderEdge` → `scrollView.borderType` — Tier-3 (AppKit's bezel *is* the client edge); `NppHelpTipStatic` is the `(?)` `SS_NOTIFY` + `createToolTip` port and `NppControlInfoTip`'s `lifeSeconds:` extends the tracker to non-tracked lifetimes (2 s go-to tip, `INT16_MAX − 1` ms help tip); `multiLineEditAtX:` is the `ES_MULTILINE` port; the digits/spaces filter lives on the page as the field editor's delegate — the `WM_CHAR` subclass mapping; the other-CP combo stays unselected (`selectItemAtIndex:-1`) when `_codepage == -1`, mirroring the reference's never-`CB_SETCURSEL`'d combo; `stopActionUntilNextSession`, the `TAB_HIDE` no-inset, the sort-excludes-row-0 and the CH enum computation kept verbatim; the startup `applyChangeHistoryEnabled` seam kept; the 20 remaining pages re-grouped into Phases 53 (Toolbar, Tab Bar, Editing 1, Editing 2, Dark Mode, Default Directory, Recent Files History, File Association, Language, Indentation, Highlighting) and 54 (Print, Searching, Backup, Auto-Completion, Multi-Instance & Date, Delimiter, Performance, Cloud & Link, MISC) — Toolbar and Tab Bar deliberately not in this phase: the icon-set switch, the colourisation, the colour picker and the vertical tabs land with their own page.

**Known gaps (by design):** the 20 remaining page bodies — Phases 53-54 (their entries, views, selection and deep links have been live since Phase 51); the distraction-free padding branch — unreachable until distraction-free mode lands; the two pages' `NppDarkMode` handling (`WM_CTLCOLOR*` `:3119-3175`, `WM_PRINTCLIENT`) — Phase 55, with `NppHelpTipStatic`'s `COLOR_HOTLIGHT` following the palette seam; `addNewDocumentOnStartup` and `useContentAsTabName` are written, read and reflected but their *effect* at startup / on tab naming arrives with those behaviours' phases; the Default Language combo lists UDLs only once `userDefineLang.xml`/`udl/` provides them (Phase 39's boot state = 0); the page strings and the `ChangeHistoryEnabledWarning` localization attributes — Phase 58.

---

## Phase 53 — Preferences ▸ Toolbar + Tab Bar ✅ (2026-12-02)

**Goal:** the two chrome pages — **Toolbar** (`preference.rc:58-86` — `Hide`, five icon-set radios, `GROUPBOX "Colorization"` Complete/Partial, `GROUPBOX "Color choice"` 7+3 radios, the `SS_NOTIFY "(?)"` accent tip, the invisible 1×8 picker anchor) and **Tab Bar** (`:88-113` — `Hide`, `GROUPBOX "Behavior"`, `GROUPBOX "Look && feel"`) — plus everything they drive: the five toolbar icon sets, the Fluent **colourisation** engine, the tab bar's **vertical** and **multi-line** geometry, and the `ToolBar`/`TabBar` `config.xml` chapters (`ToolbarSubDlg` `preferenceDlg.cpp:991-1382`, `TabbarSubDlg` `:1385-1773`).

**What was built:**
- **The state (`NppCore`)** — `NppConstants.h` `toolBarStatusType`/`FluentColor`/`NB_MAX_TAB_COMPACT_LABEL_LEN` + `NppAppDefaults.h` `_toolbarShow`/`_tbIconInfo`/`_tabCompactLabelLen`; the `ToolBar` reader (`Parameters.cpp:6064-6102`) keeps the reference's two quirks verbatim: the icon set is the chapter's **text node** and the unknown-text else-branch falls to `TB_STANDARD` without comparing `"standard"`, and `fluentColor` is a plain 0..custom range default. The `TabBar` reader (`:6116-6172`) rebuilds `_tabStatus` from zero attribute by attribute and **ONE bad value discards the whole rebuild** (oldValue restored, fail-atomic) while `tabCompactLabelLen` (clamped 0..257) still updates; `TAB_ALTICONS` is NOT among the 13 attributes — it persists only through the DarkMode chapter (Phase 55).
- **The writers** — `writeToolBarConfig()`/`writeTabBarConfig()`, both exit-only from `quitSessionTail` behind the `toolbarExitSync` block that mirrors `saveGUIParams` (`Notepad_plus.cpp:985-986`: `_toolbarShow` ← band visibility, `_tbIconSet` ← `ToolBar::getState()`); the writer's hide quirk `(_tabStatus & TAB_HIDE) && !_forceTabbarVisible` kept verbatim.
- **The colourisation engine (`NppToolbarView.mm`)** — `tbPerceivedLightness`/`tbAccentLightColour`/`tbFluentMapping`/`tbColourisedCopy` (`ImageListSet.cpp:119-207`/`:227-317`), hooked into `imageForUnit:disabled:`. The tint replaces the `#0078D4` neighbourhood (per-channel tolerance 3) only in **normal** icon lists (`IconList::addIcon:94-96`) — the `TB_SETBITMAPSIZE` standard path is never tinted; Complete (mono) repaints every non-transparent pixel `#212121`; the accent choice runs `getAccentColor`'s HLS lightening (`l − 50, s + 20` when perceived lightness ≥ 47) on `NSColor.controlAccentColor` (Tier-3 substitute). Exposed to the suite via `rebuildIcons` + `iconImageForCommand:` CGImage sampling.
- **The main-window seams (`AppDelegate.mm`)** — `setToolbarShown:` (`NPPM_HIDETOOLBAR` — does NOT write `_toolbarShow`, the exit sync does), `applyToolbarIconSet:force:` (the five `NPPM_INTERNAL_TOOLBARSET*` messages, `state != target || wParam` semantics, and `TOOLBARSTANDARD` ignoring `wParam` kept: a force while Standard is active is a no-op), `syncToolbarStateForExit`, `applyTabBarGeometryChange`/`applyTabBarButtonsChange`/`applyTabBarRedraw`/`applyTabBarCompactLabelChange`/`unpinAllTabBuffers`, the boot block (`Notepad_plus.cpp:783-799`).
- **The tab bar line model (`NppTabBarView.mm/.h`)** — horizontal rows and vertical columns unified as "lines" (`TbLine`): single line = one line + shrink-to-fit + arrows behind the min-width floor; multi-line = greedy wrap at the natural lengths + per-line stretch to fill (`TabBar::reSizeTo:219-233` — 3 pt taller from line 3 on, arrows never). Axis-aware `tabRectAtIndex:`/`drawRect:`/hit-testing; the vertical drawItem: orange bar at the strip's LEFT edge, close/pin hugging the tab top, status icon bottom-centre, +90° bottom-up rotated label (`_hVerticalFont` escapement 900). `relayoutPanes` is axis-aware: vertical docks the bar as a pane-LEFT strip of `totalCrossSize` and starts the editor at strip + inset — **no mirror deduction on the right** (the source's `rc2Adjust.right −= tabsHight` does not reach the screen in the running reference — Tier-3).
- **The Toolbar page (`NppToolbarPreferencePage`, `NppPreferenceDialog.mm:1917-2211`)** — immediate-apply like the reference; the ten colour radios + Complete/Partial + `CPN_COLOURPICKED` write `_tbIconInfo` then force-re-apply the CURRENT set; Standard checked greys the whole colorization group + the tip + the picker (picker off = swatch `COLOR_3DFACE` + `windowEnabled` off — the `WM_ENABLE` port); the picker sits where `move2CtrlLeft` puts it.
- **The Tab Bar page (`NppTabbarPreferencePage`, `:2222-2582`)** — the page writes `_tabStatus` itself, verbatim: the INVERTED Lock box (checked = `!TAB_DRAGNDROP`), the close/pin pair's two gating rules (both off → clears `TAB_INACTIVETABSHOWBUTTON` + greys the box; pin off → greys "only pinned" + `unPinnedForAllBuffers`), Hide → 13 siblings gated + `_forceTabbarVisible = false`; the compact-label edit keeps the 4-wchar buffer's 3-character cap, empty → 0, the `stoi` and the `> 257` clamp.
- **Layout convergence** — the wrap (and therefore the bar's cross size) depends on the main-axis length, which only the frame assignment establishes: `relayoutPanes` lays out → re-measures → re-assigns once (fixed point in two passes), and a `NppDocTabModelDidChange` observer re-stacks the panes when a tab add/remove changes the wrap (the reference re-sizes inside every `doOpen`/`doClose`).
- **QA hook `NPP_QA_PHASE53=toolbar|colors|standard|tabbar|tabhide|vertical|multiline|vmultiline|fluentred|toolhidden`**.

**Lessons this phase:**
1. **The ColourPicker has two enable axes and the reference uses the OTHER one.** `enableIconColorPicker` is `WM_ENABLE` → the port's `windowEnabled` (grayed swatch), not `isEnabled` (interactive). Four suite failures before the first re-read of `ColourPicker.cpp:196-199` made it obvious.
2. **COLORREF byte order bites the pixel test first.** `0x00FF7F` is RGB(0x7F,0xFF,0x00); the custom-colour pixel pass needs `0x7FFF00` to find `#00FF7F` in the raster. The engine was right, the test wrong.
3. **The screenshot is the third reviewer — suite-green + blank shot is still broken.** The vertical strip rendered as an empty grey column: `tabRectAtIndex:`'s vertical branch computed the main-axis Y from `bounds.width` (the CROSS size) instead of `bounds.height`, so every tab rect sat at negative y and drew off-screen. The suite asserted the rects' width/X but not the Y origin — the pixel scan caught what 2332 checks missed. One-line fix (the rects feed draw, hit-test and tests from one place).
4. **A new assertion fails twice before it earns its keep.** The first version demanded "last tab's bottom ≥ 0" — wrong in the suite's own 15-tab state, where the column legitimately reaches the min-width floor and SCROLLS (a fit invariant is not an axis invariant). The second paired the stacking edges backwards — in the unflipped view tabs run DOWNWARD, so the adjacency is `NSMaxY(r_i) == NSMinY(r_{i-1})`. The final assertion states exactly the bug: first tab's top = the bar's HEIGHT, and each tab's bottom hugs the next one's top.
5. **`doOpen` does not activate — in either codebase.** The QA hook's raw `doOpen`×3 left the selection on tab 0 (the model's `append` selects only the FIRST item — the Win32 `TCM_INSERTITEM` quirk the port documented in Phase 9); the reference activates in the `fileOpen` → `gotoBuffer` layer, and the port mirrors that. Chasing "why is tab 0 active in the shot" against the reference source was the proof that the shot was right.
6. **Cross size and main-axis length are circular in multi-line mode.** The wrap depends on the main-axis length; the frame assignment gives it. Two-pass convergence in `relayoutPanes` + the model-change observer (a new tab can change the wrap) reproduce what the reference sees inside one `WM_SIZE`.
7. **The bar view is unflipped** — Win32 top = Cocoa maxY. Horizontal rows stack downwards from the top; vertical tabs run DOWN from `bounds.height`. Both directions translate in exactly one place (`tabRectAtIndex:`), which is what made the bug single-line.
8. **`CGBitmapInfo` composition warns** — `kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big` needs `static_cast<CGBitmapInfo>(...)` on both sides (test raster helper + `NppToolbarView.mm`).
9. **An `@protocol` cannot live inside `@implementation`** — the page-driving `NppP53EditCommit` protocol goes at file scope just before it.
10. **AppleScript number → `screencapture -R` needs `as text`** — list coercion silently produced `429, ,, 189, ...` and every shot failed with "requires a valid rect".
11. **Reference quirks kept verbatim:** unknown icon-set text → `TB_STANDARD` without comparing `"standard"`; the TabBar reader's fail-atomic rebuild; the hide-writer `!_forceTabbarVisible` condition; `TAB_ALTICONS` NOT in the TabBar chapter; `NPPM_INTERNAL_TOOLBARSTANDARD` ignoring `wParam`.

**Verification:**
- Build: **zero errors / zero warnings**.
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 2333 ✅` (**83 new Phase-53 checks**, baseline 2250→2333, suite re-run stable across runs).
- Screenshots: `qa/phase53/01-toolbar.png`…`10-toolhidden.png` — the two pages at defaults/colored/Standard-greyed/Hide-gated, the vertical strip (24 pt, orange bar at the left edge, rotated labels), the multi-line row, vertical+multi-line two-column strip (48 pt), Fluent-red colourised toolbar, toolbar-hidden band removal. Numeric pixel verification (region maps: strip widths, band heights, orange/red pixel counts, greyed-page diffs).
- Disk: `config.xml` md5 `69fbf0d3…` and `session.xml` md5 `51c0621cf189fb0eba41dc4658938fa9` — unchanged after the phase (exit-only writers + `pkill -9` keep the new chapters out of the live files). Reference repo: `git status --porcelain` clean.

**Decisions locked:** the line model (rows = columns, one `TbLine` machinery) instead of two parallel layouts; vertical geometry follows the OBSERVED reference pixels (no right-side mirror deduction) with the source delta documented in PLATFORM_MAPPING; the colourisation is a CGImage pixel pass at image-production time (`imageForUnit:`), not a Core Image filter — pixel-exact and testable; `_tbIconInfo` lives in `nppAppDefaults()` — one shared state home for page, engine, readers and writers.

**Known gaps (by design):** AltIcons (`TAB_ALTICONS` page box is live, the icon-set swap + all `NppDarkMode` toolbar/tab-bar mirrors = Phase 55); `TAB_QUITONEMPTY` behaviour + the MISC page that edits it (Phase 58); page-string localization (Phase 58); the toolbar band chevron and dropdown plumbing landed in Phase 14 and are untouched here.

## Phase 54 — Preferences ▸ Editing 1 + Editing 2 ✅ (2026-12-02)

**Goal:** the two editing pages — **Editing 1** (`preference.rc:116-150` — `GROUPBOX "Current Line Indicator"` with the None/Highlight/Frame trio + the `RTEXT "Width:"`/trackbar/`LTEXT "1"` trio, `GROUPBOX "Caret Settings"` with the six-item width combo + the blink-rate trackbar between the `"F"`/`"S"` captions, `GROUPBOX "Line Wrap"` and the 9-check right column at x 173) and **Editing 2** (`:152-177` — `GROUPBOX "Multi-Editing"`, `GROUPBOX "EOL (CRLF)"`, `GROUPBOX "Non-Printing Characters"` wrapping the nested `Appearance` box + the two 281-wide checks) — plus everything they drive: the caret width/blink machinery, the current-line indicator, the virtual-space/scroll-beyond/drag-drop/wrap-method pushes, the selection-foreground and EOL/NPC appearance repaints, the two live-read event filters, and the `Caret` + MISC-`enableFoldCmdToggable` persistence (`EditingSubDlg` `preferenceDlg.cpp:1946-2146`, `Editing2SubDlg` `:2147-2448`).

**What was built:**
- **The state (`NppCore`)** — the three fields go into `struct NppGUI` (`Parameters.h:325-333`, right after `_muteSounds`), NOT into `NppAppDefaults`, because the reference keeps them as `_nppGUI` members while the other 14 page flags are `_svp`: `_enableFoldCmdToggable = false`, `_caretBlinkRate = 600`, `_caretWidth = 1`. Every reader, writer, page and dispatcher reaches them through `NppParameters::getInstance().getNppGUI()`.
- **The persistence** — the `Caret` reader (`Parameters.cpp:1307-1312`) keeps both attribute forms verbatim: `width`/`blinkRate` use the **3-arg** `intAttribute`, so a chapter missing `blinkRate` keeps the current value, while MISC's `enableFoldCmdToggable` (`:1385`) is the **2-arg** `getBoolAttribute` — a missing attribute is plain "no", not keep-the-current. `writeCaretConfig()` (`:3710-3742`) is an unconditional upsert of `name`/`width`/`blinkRate` in the reference's order, and the MISC writer gained the attribute at `:3454`. Both run from `quitSessionTail` (`NppCommandDispatcher.mm:13583`), exit-only like the reference's `writeGUIParams` slice.
- **The 18 seams (`NppCommandDispatcher.h:219-286`/`.mm:1733-1940`)** — one method per `NppBigSwitch.cpp` handler, both views in the reference's order: `applySmoothFont` (`:2005-2011`), `applyCaretBlinkRate` (`:2127-2133`), `applyCaretWidth` (`:1977-2003`), `applyCaretLineFrameWidth:` (`:2013-2018`), `applyHiliteCurrentLine` (`:4151-4172`), `applyVirtualSpace` (`:2028-2040`), `applyScrollBeyondLastLine` (`:2042-2048`), `applyLineCopyCutWithoutSelection` (`:2744-2761`), `applyDisableSelectedTextDragDrop` (`:2763-2769`), `applySelectedTextForeground` (`:2050-2083`), `applyLineWrapMethod` (`:4196-4205`), `applyMultiSelection` (`:2119-2125`), `applyCrlfFormChanged`/`applyNpcFormChanged` (`:3611-3629`), `applySetNpcFromIncludeCcCtrl:` (`:2097-2117`), `applyRightClickKeepsSelection`/`applyNpcNoInputC0` (`ScintillaEditView.cpp:844`/`:684`) and `openStyleConfigSection:` (`:3687-3709`).
- **The editor side (`NppEditorView.mm/.h`)** — `applyCaretWidthStyle:` (`:1300`) ports the three-way branch (0-3 → LINE + `SCI_SETCARETWIDTH` n, 4 → Block, 5 → Block After); `showNpc:`/`showCcUniEol:` gained the Windows `isSearchResult` parameter so the `!isSearchResult && _eolMode != roundedRectangleText` setCRLF condition is 1:1 (`:4476`/`:4519`); `noInputC0`/`rightClickKeepsSelection` became view properties pushed by the dispatcher; and `NppEditorContentView rightMouseDown:` (`:318-332`) re-implements the Windows selection-collapse the unchecked (factory) case performs, because Cocoa right-click never moves the caret. `NppSearchResultWindow setFinderStyleForNpc:` + `NppFindDialog updateFinderScintillaForNpc:` (behind a `volatileFindersProvider` block) give the Finder side of `NPPM_INTERNAL_NPCFORMCHANGED` its two live targets.
- **The startup tail (`AppDelegate.mm:875-888`)** — `Notepad_plus_Window.cpp:339-347`'s five sends (`applyCrlfFormChanged`, `applyNpcFormChanged`, `applyChangeHistoryEnabled`, `applyLineCopyCutWithoutSelection`, `applyDisableSelectedTextDragDrop`) plus the caret period/width and font-quality pushes, so the boot state matches the page state before the dialog is ever opened.
- **The Editing 1 page (`NppEditingPreferencePage`, `NppPreferenceDialog.mm:2626-2989`)** — the three left-column boxes + the 9-check column at 1.5 pt/DLU; the blink trackbar's POSITION *is* the rate in ms (50..2500 step 50) with the top stop mapping back to `0` = never blink and the `0 → BLINKRATE_SLOWEST` inverse on the read side; the frame trackbar is 1..6 step 1 with its `LTEXT` mirror and is gated by the CLM radio; the caret combo's six items index the raw `_caretWidth` int.
- **The Editing 2 page (`NppEditing2PreferencePage`, `:2990-3286`)** — Multi-Editing off clears AND disables the column box (`:2280-2288`), back on re-enables it with the state still off; the EOL mode is a **joint** derivation of the radio pair + the colour check, so each handler re-derives from the CURRENT state of the other control (all four `crlfMode` values, and Default stays checked for `roundedRectangleTextCustomColor`); the NPC Appearance duo is Abbreviation/Codepoint radios, the include-CC check posts `NPPM_INTERNAL_SETNPC` with the control id as `wParam`, and the `...`/`?` buttons route through `openStyleConfigSection:`.
- **QA hook `NPP_QA_PHASE54=edit1|caret|frame|edit2|eol|npc`**.

**Lessons this phase:**
1. **Check which struct the reference actually stores the field in.** The first implementation put the caret pair + fold toggle in `NppAppDefaults` because that is where the Phase-51/52/53 preferences live. They are `_nppGUI` members on Windows, and every reader/writer/page/dispatcher had to be re-pointed at `getNppGUI()`. A full revert-and-redo that two minutes of `grep "_caretWidth" Parameters.h` would have avoided.
2. **A stale "the vendored library ignores X" note is a trap.** The Phase-7 log claimed the Cocoa Scintilla frontend ignores `SCI_SETCARETPERIOD` and `SCI_SETFONTQUALITY`. It does not — `Editor.cxx:1491` `CaretSetPeriod` restarts the caret `FineTicker` and period 0 stops it, which is exactly the blink slider's slowest stop. Re-verifying one old sentence against the vendored source replaced a planned Tier-3 substitute with two native `SCI_` calls.
3. **A toggle-based test against factory state is a lie until the state is pinned.** Three of the four first-run failures were the test, not the port: `_multiSelection`/`_columnSel2MultiEdit`/`_npcNoInputC0` all start ON, so the first click turns them OFF and the assertion "after one click it is on" cannot hold. The fix is the same in all three places: drive the group to a known state with conditional clicks, then assert each click changes exactly one thing.
4. **`performClick:` on a disabled control is a silent no-op.** The column-selection box is disabled by Multi-Editing-off, so the click that was supposed to enable it did nothing at all and the field never changed. AppKit gives no diagnostic; the assertion just reads false.
5. **The `.rc` is the source of truth, not the summary.** Re-reading `rc:116-177` found three errors already written into the docs draft: the caret combo has SIX items (`0`/`1`/`2`/`3`/`Block`/`Block After`, not five), Editing 1 has THREE left-column boxes (`Line Wrap` is easy to lose below the fold), and Editing 2's NPC appearance is a radio PAIR, not a combo — and there is no "Others" group at all (the right-click check lives on Editing 1's right column).
6. **A trackbar whose position IS the value.** The blink slider is not a 4-stop index table: `TBM_SETRANGEMIN 50`/`MAX 2500`/`PAGESIZE 50` and `TBM_GETPOS` is the blink rate in ms, with one inverse mapping at each end. Modelling it as an index would have produced a plausible-looking, wrong `_caretBlinkRate`.
7. **Grep for a reader before calling a flag a no-op.** `disableAdvancedScrolling` looked write-only, but `ScintillaEditView.cpp:573` reads it inside `WM_MOUSEWHEEL` to re-target the wheel message away from the `SynTrackCursorWindowClass` Synaptics overlay. It is still a documented macOS no-op — there is no such overlay window here — but the documentation now states the real mechanism instead of a guessed one.
8. **The CrossOver reference's in-window Win32 menu bar exposes no AX children**, so AppleScript cannot click `Settings ▸ Preferences…`. The path in is a real CGEvent click at the measured label position (`wclick.py`, `ctypes` + `CGEventCreateMouseEvent`/`CGEventPost`), with the label positions found by an ink-column scan of the menu band. `CGEventSetIntegerValue` is not exported on this dylib path — plain down/up pairs are enough.
9. **A config-md5 baseline can move legitimately.** The live `config.xml` changed because the MISC chapter grew by `enableFoldCmdToggable="no"` — the attribute the reference's own MISC line carries. Diffing the content before treating it as drift is what turned an alarm into a parity proof.
10. **Prove an exit-only writer by actually exiting.** The suite proves `writeCaretConfig()` against a redirected document; the real proof that it lands in the reference's document ORDER was one normal `Quit Notepad++` (Cmd-Q was swallowed by the port's own key handling, the app-menu item was not) against a backed-up config: the port emitted `<GUIConfig name="Caret" width="1" blinkRate="600" />` at line 52, immediately after `DialogFont` — the reference's line 53 in its own file. The backups were restored afterwards.
11. **Reference quirks kept verbatim:** the 3-arg vs 2-arg attribute asymmetry; the blink slider's top stop = 0; Multi-Editing-off clearing AND disabling the column box; the EOL group's re-derivation from the other control's current state; `NPPM_INTERNAL_SETNPC`'s `wParam == IDC_CHECK_NPC_INCLUDECCUNIEOL` branch that only re-runs `showCcUniEol`; `applyHiliteCurrentLine`'s `frameWidth = (mode == FRAME) ? width : 0` (`:4155`).

**Verification:**
- Build: **zero errors / zero warnings**.
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 2414 ✅` (**81 new Phase-54 checks**, baseline 2333→2414, suite re-run stable across two runs). The new checks cover the `Caret`/MISC reader asymmetry, the writer round trip and upsert, all 18 seams (each asserted through a Scintilla getter: `SCI_GETCARETWIDTH`/`SCI_GETCARETSTYLE`/`SCI_GETCARETPERIOD`/`SCI_GETCARETLINEVISIBLE`/`SCI_GETCARETLINEFRAME`/`SCI_GETVIRTUALSPACEOPTIONS`/`SCI_GETENDATLASTLINE`/`SCI_GETWRAPINDENTMODE`/`SCI_GETMULTIPLESELECTION`/`SCI_GETDRAGDROPENABLED`/`SCI_GETFONTQUALITY`), the four `_eolMode` values via `SCI_GETREPRESENTATIONAPPEARANCE` on `"\x0d"`, the element colours via `SCI_GETELEMENTISSET`, and both pages' controls.
- Screenshots: `qa/phase54/01-edit1.png`…`06-npc.png` (port) + `qa/phase54/ref-editing1.png`/`ref-editing2.png` (the running reference, opened through a CGEvent click on its own Win32 menu bar). `verify.py` proves the mode pairs move only inside the groups they drive (caret diff 152×58 px, frame diff 346×108 px, the EOL diff starts at x 1296 against the group's 1278, the NPC diff spans 506×442 px) and that the selected list row highlights one row lower on page 2 than on page 1. `parity.py` measures the port against the reference: the left-column box's vertical lines land at 378/827 px vs the reference's 380/828, the EOL group's at 1278/1691 vs 1280/1692, and the right column has **9 text rows on both sides** — pitch 45.19 px here (15 DLU at the port's uniform 1.5 pt/DLU) against 48.75 px there (15 DLU at the reference's own 1.621 vertical slope), the documented DPI difference, not a layout difference.
- Disk: `config.xml` md5 moved `69fbf0d3…` → **`7f00b09b99b47435c0339c07a8a1f22d`** — the MISC chapter now carries `enableFoldCmdToggable="no"`, the same attribute the reference's MISC line carries; no other byte changed and no new chapter leaked (the QA instances are SIGKILLed, so the exit-only `Caret` writer never runs). `session.xml` md5 `51c0621cf189fb0eba41dc4658938fa9` — unchanged. Reference repo: `git status --porcelain` clean; the reference's own `config.xml` md5 `e44740434aef12488139a1e5795e0b74` unchanged and its Preferences dialog closed again after the capture.

**Decisions locked:** the caret pair + fold toggle live in `struct NppGUI` (the reference's own split), not in `NppAppDefaults`; `writeCaretConfig()` is an unconditional upsert so the chapter is always present after a normal exit, at the reference's document position; `SCI_SETCARETPERIOD`/`SCI_SETFONTQUALITY` are native on this Scintilla and the Phase-7 note is corrected; `disableAdvancedScrolling` is a documented macOS no-op rather than an invented behaviour; the two live-read Win32 event filters become dispatcher-pushed view properties (documented Tier-2 adaptation); the unchecked right-click case is a genuine re-implementation in `NppEditorContentView rightMouseDown:`.

**Known gaps (by design):** all `NppDarkMode` mirroring of the two pages (group boxes, the trackbars, the `...`/`?` buttons, the combo) = Phase 55; the pages' display names stay English until the page-string localization pass (Phase 58); `EditNumSpaceProc` is the Tabbar page's `WM_CHAR` filter and was already ported in Phase 53, not here; the `?` note button's balloon text follows the reference's own string, whose localization likewise lands in Phase 58; `_disableAdvancedScrolling` drives nothing (documented).

## Phase 55 — Preferences ▸ Dark Mode + the `NppDarkMode` engine ✅ (2026-12-03)

**Reference files ported:** `PowerEditor/src/NppDarkMode.cpp` (4600+ lines — the palette, the tones, the enable state machine, the AdvOptions resolution, the colour maths, the control-class themers), `NppDarkMode.h`, `NppConstants.h` (`ColorTone`, `DarkModeColors`, `DarkModeAdvOptions`), `WinControls/Preference/preference.rc:179-206` (`IDD_PREFERENCE_SUB_DARKMODE`), `WinControls/Preference/preferenceDlg.cpp` (`DarkModeSubDlg::enableCustomizedColorCtrls` `2396-2428`, `move2CtrlLeft` `2430-2447`, `run_dlgProc` `2449-3000` — `WM_INITDIALOG`, `WM_COMMAND`'s twelve `IDD_CUSTOMIZED_COLOR*` cases + the `changed`/`forceRefresh`/`doEnableCustomizedColorCtrls` epilogue `2975-2995`, the `WM_CTLCOLOR*` trio `3000-3140`), `Parameters.cpp:7040-7147` (the `DarkMode` reader) + `:8221-8290` (its writer), `WinControls/ColourPicker/ColourPicker.cpp` (`WM_ENABLE` `194-202`, `WM_RBUTTONDOWN`, `drawForeground`), `NppBigSwitch.cpp:273` (`autoSubclassWindowMenuBar` at `WM_CREATE`), `:379-383` + `:2706-2721` (`NPPM_INTERNAL_SETTING_CHANGE`), `:331-393` (`WM_SETTINGCHANGE`), `Notepad_plus.cpp:8717-8901` (`refreshDarkMode`'s fan-out), `NppDarkMode.cpp:3219-3276` (the toolbar custom draw) + `:3991-4231` (the UAH menu bar), `installer/themes/DarkModeDefault.xml`.

**Goal:** the whole dark-mode subsystem — the palette engine, the seven tones + Customized, the config chapter, the Preferences page, and the fan-out that re-skins every owner-drawn surface the port already has.

**What was built:**

- **The engine (`NppCore/src/NppDarkMode.cpp` 893 lines + `include/NppDarkMode.h` 313)** — the seven tone palettes verbatim (`darkColors` `:32-46`, then the six derived from it by an additive `COLORREF` offset: red `0x100000`, green `0x001000`, blue `0x000020`, purple `0x100020`, cyan `0x001020`, olive `0x101000` — the reference's own arithmetic, not a hand-copied table of 84 constants), the `Theme` struct with its brush/pen cache, `getTheme()`'s tone switch, the twelve palette getters/setters plus `getEdgeColor`/`getHotEdgeColor`/`getDisabledEdgeColor` and their pen/brush forms, `adjustClrLightness` + `calculatePerceivedLightness` (`:265-320`, the HLS maths the toolbar colourizer and the tree-view style both call), `initAccentColor`/`setAccentColorSource`/`resetAccentColorSource`, the enable state machine (`initDarkMode` `:364`, `refreshDarkMode(forceRefresh)` `:398-427` with the reference's `supportedChanged` gate, `setDarkMode`, `handleSettingChange` `:449`), the `AdvOptions` resolution, the theme-name pair (`setThemeName`/`getThemeName` — now its only home; the Phase-38-era `NppGUI::setThemeName` was deleted), `getToolbarIconInfo(useDark)` with its `_tbCustomColor == 0` → theme-accent sentinel, `getTabIconSet`, `getConfiguredDarkThemeColours` for the Style Configurator, the tree-view style latch, and the four `GetSysColor` stand-ins (`COLOR_3DFACE`, `COLOR_WINDOWTEXT`, `COLOR_GRAYTEXT`, `COLOR_HOTLIGHT #0066CC`).
- **The macOS seam (`Sources/App/NppDarkModeSupport.h/.mm`)** — `nppDarkModeFeedSystemState()` maps the four Windows environment reads: `isDarkModeReg()` → `NSUserDefaults["AppleInterfaceStyle"]` (the *default*, not `NSApp.effectiveAppearance`, because the port can PIN its appearance while follow-the-system must still report what the system says), `IsHighContrast()` → `NSWorkspace.accessibilityDisplayShouldIncreaseContrast`, `DwmGetColorizationColor` → `NSColor.controlAccentColor` through `setAccentColorSource`, and the `GetSysColor` values. `nppDarkModeApplyAppearance()` is the Tier-1 core: `[NSApp setAppearance:]` with `nil` = follow the system, `NSAppearanceNameAqua` = Light, `NSAppearanceNameDarkAqua` = Dark. Then `nppDarkModeBoot()`, `nppDarkModeRefresh()` (engine refresh + the `NppDarkModeDidChange` notification the fan-out observes), `nppDarkModeNSColor()`, `nppTreeViewImageSuffix()` and `nppPanelToolbarArt()` (the light/dark icon-art selectors).
- **The `DarkMode` chapter (`Parameters.cpp:1423-1512` reader, `writeDarkModeConfig()` `4097-4179`)** — `name` + the 28 data attributes in the reference's exact order, and the reader's asymmetry kept verbatim: `darkTabUseTheme` is the **2-arg** `getBoolAttribute` (a missing attribute is "no", `:1482`) while `lightTabUseTheme` is the **3-arg** form (a missing attribute keeps the current value, `:1495`). Exit-only, like the reference's slice of `writeGUIParams`.
- **The Dark Mode page (`NppDarkModePreferencePage`, `NppPreferenceDialog.mm:3549-3940`)** — the three top radios, the `Tones` group box with its 7-radio column + `Customized`, the twelve `NppColourPicker` swatches at the rc's exact column/row layout, `enableCustomizedColorCtrls:` (cpp:2396-2428), the `move2CtrlLeft` placement, the `WM_COMMAND` epilogue (cpp:2975-2995) and the `WM_CTLCOLOR*` trio (`onCtlColorDlg`/`onCtlColorDlgStaticText`/`onCtlColorListbox`) as the page's own face/text/row colours.
- **The main-window fan-out (`AppDelegate.mm refreshDarkModeChrome:`)** — `Notepad_plus.cpp:8717-8901` message for message: the editor border edge, the autocomplete pair, the tab icon set (including the `-1` → General-page-`isCheckedOrNot()`-always-false quirk), the toolbar icon info re-feed, the Search Results panel, the docking panels, the theme resolution (`getThemeName()` → `reloadStylers` + `WM_UPDATESCINTILLAS`, or the Style Configurator's combo when it is *created* — not merely existent), the dock captions, the Preferences page, and the owner-drawn band/strip repaints. `systemAppearanceChanged:` is the port's `WM_SETTINGCHANGE` (`NppBigSwitch.cpp:331-393`), driven by KVO on `AppleInterfaceStyle` + `NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification`.
- **The consumers that read the palette live** — the docking captions, the status bar, the editor border, the Document Map, the Shortcut Mapper, the Ansi Character panel, the Clipboard History, the Document List, the two panel lists, the autocomplete list, the toolbar icons, the About/Debug Info lines, the group boxes, and (this segment) the **menu strip + dropdowns** and the **toolbar band**.
- **The owner-drawn chrome follows the palette too** — `NppMenuPopupController`'s eleven colour accessors now answer the live mode, which repaints the strip (`NppMenuBarView`) and every dropdown through that one seam, and `NppToolbarView`'s `metric` palette gained a dark column. Both are the reference's own mappings: the menu bar through the UAH subclass installed at `WM_CREATE` (bar = `getDlgBackgroundBrush()`, MBI_HOT = `getHotBackgroundBrush()`, MBI_PUSHED = `getCtrlBackgroundBrush()`, label = `getTextColor()`/`getDisabledTextColor()` — NppDarkMode.cpp:3991-4117) and the toolbar through the `TBSTYLE_CUSTOMERASE` custom draw it adds in dark mode (band = `getDlgBackgroundBrush()`, hot item = `getHotBackgroundBrush()` + `getHotEdgePen()`, checked = `getCtrlBackgroundBrush()` + `getEdgePen()`, item lines = `getEdgeBrush()` — NppDarkMode.cpp:3219-3276). Without this the dark window kept two white bands.
- **QA hook `NPP_QA_PHASE55=light|dark|custom|follow|chromelight|chromedark`** + `qa/phase55/{shoot.sh,parity.py}`.

**Lessons this phase:**

1. **`-[NSTableView reloadData]` posts a selection notification from inside itself.** The Dark Mode page's `refreshDarkMode` reloaded the Preferences list, which dropped the selection and re-selected row 0 — synchronously firing `tableViewSelectionDidChange:` → `showDialogByIndex:0`. Clicking the *Dark mode* radio therefore hid the Dark Mode page and showed the General page, and the "wrong pixels" in the captures were a stale composite of both pages. The fix is the port's existing latch: capture `currentSel`, wrap `reloadData` + the re-select in `_settingSelection = YES`/`NO`. Diagnosed with a temporary env-gated view-tree dump plus a `callStackSymbols` trace in `showDialogByIndex:` — both probes removed afterwards.
2. **A dynamic `NSColor` read outside a drawing context follows the *system* appearance, not the view's.** The light-mode disabled swatch was going dark because `NSColor.windowBackgroundColor` was read to build a fill while the app was pinned Aqua on a machine whose system appearance is Dark. A plain `static constexpr COLORREF` is the honest port of `GetSysColor(COLOR_3DFACE)`.
3. **`COLOR_3DFACE` and `COLOR_BTNFACE` are the same table entry (index 1),** which is *why* the reference's disabled swatch always vanishes into whatever surface it sits on. The port therefore paints the disabled picker with its own page surface (#F5F5F5, measured on the reference's capture) rather than the literal Windows #F0F0F0, and `+[NppColourPicker disabledColourForDarkMode:]` is the single answer that the `WM_ENABLE` handler, the Toolbar page's `enableIconColorPicker` and the Dark Mode epilogue all share — while the engine's `GetSysColor` stand-in keeps the Windows value for the chrome that really does sit on the button face.
4. **The reference's two group-box renderers disagree by 1 pt, and 1:1 means reproducing the disagreement.** Light mode gets uxtheme's `DrawThemeBackground(BP_GROUPBOX)`; dark mode gets `NppDarkMode::paintGroupbox`, which does `rcBackground.top += textSize.cy / 2` before `paintRoundFrameRect` (NppDarkMode.cpp:1473-1502). The reference's own two captures of this page show the Tones box's top line 2 image px apart and its bottom line identical. `NppGroupBoxView` now adds that `1 / 1.621`-DLU inset when dark.
5. **A device-pixel `_dpiManager.scale(N)` maps to N pt here, not N × 1.5.** The picker is 25 pt and the `move2CtrlLeft` gap is 5 pt; scaling them again produced a swatch that measured 37 pt and a picker that drifted off its label.
6. **Pick one anchor per side when measuring text rows.** The reference's 1.621 pt/DLU vertical slope makes a 15-DLU pitch alternate 14.81/15.42, and a label's ascenders ("Black") and descenders ("Cyan") make band tops and band centres wobble. The **baseline** (last row still carrying 60 % of the band's peak ink) is the stable anchor: it gives the port exactly 15.00 on all six gaps and explains the reference's own alternation instead of fighting it.
7. **`HEXRGB()` already swaps R and B.** Feeding an already-`COLORREF` value through a `COLORREF` → `NSColor` helper double-swaps. Every grey in the menu palette passed the suite and only the blue selection band failed — a colour-pair bug that a grey-only test would have shipped.
8. **The engine's latch and the config field are different values, and the reference reads one or the other at specific sites.** `NppDarkMode::isEnabled()` answers `WM_ENABLE` (ColourPicker.cpp:198); `nppGUI._darkmode._isEnabled` answers the Dark Mode page's epilogue (preferenceDlg.cpp:2979), which runs *before* the refresh, so the two can disagree. The Debug Info line and the page's disabled-picker colour likewise read the field.
9. **A UI gate the reference resolves through `isEnabled()` must do the same here.** Gating a repaint on the config field instead of the latch silently no-ops the fan-out whenever the two differ. Same class: dialog-existence gates use `preferenceDialogIsCreated`/`styleConfigDialogIsCreated`, never the lazily-creating accessors — the reference's gate is `isCreated()`, and the port's accessor would otherwise create the dialog it is only asking about.
10. **The reference's own capture can contradict its source, and the source wins.** Wine renders this page's disabled *static* labels as #000000 because it drops `onCtlColorDlgStaticText`'s FALSE-branch `SetTextColor` (NppDarkMode.cpp:4536-4542); the source says `COLOR_GRAYTEXT` #808080, which is what the port paints. Disabled *radio* labels do read #BDBDBD on both sides. Recorded as a documented reference-environment deviation, not a port bug.
11. **Driving the live reference needs a verification capture after every click.** Two clicks that looked like "Settings ▸ Preferences…" had in fact landed on a dialog that was already closed; the menu-band label positions had to be re-measured by an ink-column scan of the menu bar, and CrossOver's own title bar sits directly above the Win32 menu bar (one mis-measured y and the click is swallowed). The reference's `config.xml` carries no `DarkMode` chapter at all, so switching it to Dark also materializes `themes/DarkModeDefault.xml` — both backed up and restored.
12. **Reference quirks kept verbatim:** the 2-arg vs 3-arg `*TabUseTheme` asymmetry; `getTabIconSet`'s `-1` → the General page's non-existent checkbox → always false; `getToolbarIconInfo`'s 0 → accent sentinel; the epilogue that paints all twelve swatches with the *surface* colour when the pickers stayed disabled; `AdvOptions` living twice (engine `g_advOptions` ↔ `NppGUI._darkmode._advOptions`) because the reference keeps both copies.

**Verification:**

- Build: **zero errors / zero warnings**.
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 2527 ✅` (**113 new Phase-55 checks**, baseline 2414→2527, stable across re-runs). The 11 sections cover the seven tone palettes, the live palette + the twelve setters, the tone maths, the tree-view style latch, the AdvOptions resolution, the enable state machine, the AppKit layer, the `DarkMode` chapter through a real `config.xml`, the page driven by clicks, the main-window fan-out in both directions, and the restore — plus the menu-palette pair (dark = palette, light = factory `#FFFFFF`/`#000000`/`#4F94F3`).
- Screenshots: `qa/phase55/01-p55-light.png`…`05-p55-chromedark.png` + `qa/phase55/ref/p55-light.png`/`ref/p55-dark.png` (the live reference driven to the same state). `parity.py`: **57 checks, all green** — the dialog is 870 pt wide on both sides; the `Tones` box's four borders land within 2.5 px of the reference's; 3 + 7 text rows with a worst pitch delta of 0.42 DLU and a worst offset delta of 1.65 DLU; five swatch boxes per column with matching widths; the swatch measures 25.0 × 25.0 pt on both sides; the light swatch equals the page surface #F5F5F5 with a black frame, the dark swatch equals #202020 with the theme's edge-pen frame #646464; the list column is the palette's `ctrlBackground` #383838; Customized paints the palette (checked at three of the twelve slots); and the five main-window bands (menu strip, toolbar band, tab strip, editor, status bar) each follow the mode — light #FFFFFF/#F0F0F0, dark the palette's `getDlgBackgroundColor` #202020 with the editor on the theme's own Default Style #3F3F3F.
- Disk: the port's `config.xml` md5 stays **`7f00b09b99b47435c0339c07a8a1f22d`** and `session.xml` stays `51c0621cf189fb0eba41dc4658938fa9` — the `DarkMode` chapter is exit-only and every QA instance is SIGKILLed, so no new chapter leaked. Reference repo: `git status --porcelain` **clean**; the reference's own `config.xml` md5 `1e99f208f15967157e904ffaff263026` and `session.xml` `7c14c3b2236b0ab27bce229cdfc4412c` unchanged, its `themes/` directory absent again, and its Preferences dialog closed on Light mode.

**Decisions locked:** the appearance switch is `NSApp.appearance` (`nil`/Aqua/DarkAqua) while the palette data, tone arithmetic, HLS maths, config chapter and page logic are ported verbatim; the theme-name pair lives **only** in the engine (`NppDarkMode::setThemeName/getThemeName`); `AdvOptions` stays two-copy because the reference keeps two copies, and a test that writes the `NppGUI` copy must `initAdvancedOptions()` + latch with `refreshDarkMode(false)`; the accent comes from `NSColor.controlAccentColor` through `setAccentColorSource`; the runtime follow-the-system trigger is KVO + the accessibility notification, not a message pump; a picker's disabled colour is one shared class method that takes the flag the reference reads at that site; the owner-drawn menu and toolbar chrome answer the palette at draw time (so a popup open across a mode change repaints, like the reference's per-item `isEnabled()` read); and the dark dropdowns take the palette's bar entries, because the reference themes them through `VSCLASS_MENU`, whose surface is not part of the Notepad++ palette.

**Known gaps (by design):** the Win32 theming machinery has no ported counterpart — `setDarkTitleBar`, the `SWP_FRAMECHANGED` re-frame, `autoThemeChildControls`, `setDarkScrollBar`/`setDarkListView`/`setDarkTooltips`/`setDarkAutoCompletion` and the `SP_GRIPPER` `DrawThemeBackground` are Tier-1 drops (AppKit draws those), recorded in PLATFORM_MAPPING; the page's display name and all of its strings stay English until the page-string localization pass (Phase 58); the remaining Preferences pages are Phases 56-58; `getSystemUISurfaceColor()` keeps the Windows #F0F0F0 for chrome that sits on the button face while the dialog pages measure #F5F5F5 (5 levels, inside the capture tolerance, documented).

## Phase 56 — Preferences ▸ Default Directory + Recent Files History + File Association + Language + Indentation + Highlighting ✅ (2026-12-03)

**Reference files ported:** `WinControls/Preference/preference.rc:282-295` (`IDD_PREFERENCE_SUB_DEFAULTDIRECTORY`), `:296-315` (`_RECENTFILESHISTORY`), `:316-330` (`_LANGUAGE`), `:331-351` (`_INDENTATION`), `:352-375` (`_HIGHLIGHTING`); `MISC/RegExt/regExtDlg.rc:22-35` (`IDD_REGEXT_BOX`) + `regExtDlg.{h,cpp}` (the whole HKCR layer); `preferenceDlg.cpp` — `DefaultDirectorySubDlg` `3955-4070`, `RecentFilesHistorySubDlg` `4072-4321` (`setCustomLen` `4072-4076`, the `WM_CTLCOLORSTATIC` note rule `4128-4140`, `IDC_RADIO_*` `4278-4313`), `IndentationSubDlg` `4323-4699` (the list fill `4340-4357`, `LBN_SELCHANGE` `4434-4470`, `IDC_CHECK_DEFAULTTABVALUE` `4634-4680`), `LanguageSubDlg` `4702-5047` (the two lists, the movers' enable matrix `4786-4793`, the menu surgery `5030-5036`), `HighlightingSubDlg` `5049-5229` (the four `EnableWindow` gates `5130-5133`, the dark-only box title `5135-5139`); `Parameters.cpp` — the readers `6579-6717` (`langsExcluded` gr0…gr12), `6884` (`ExpandEnvironmentStrings` of `_defaultDir`), `7018`/`7025` (the two `MISC` attributes), `7769-7776` (`TabSetting`), `7860-7935`, `8071-8078` (`openSaveDir`), `8212-8219` (`SmartHighLight`), `8461-8490` (the `langsExcluded` writer), `8950-8987` (`insertTabInfo`); `Parameters.h:767-781`/`:812`/`:849-853`/`:1921`/`:1949`; `NppBigSwitch.cpp` — the nine `NPPM_*` handlers (`3572-3589`, `3885-3889`, `3951-3961`, `4094-4101`, `4472-4502`); `Notepad_plus.cpp:222-236` (the elevation probe); `NppCommands.cpp`/`Common.cpp:2507` (the environment-expander call sites).

**Goal:** the six pages that sit between the Dark Mode page and the Print page in the Preferences list, including the one page of the whole dialog that writes outside `config.xml` — File Association, which the reference drives through the registry.

**What was built:**

- **The six pages (`NppPreferenceDialog.mm:4781-6630`)** — `NppDefaultDirectoryPreferencePage` (`4781-4977`), `NppRecentFilesHistoryPreferencePage` (`4978-5265`), `NppLanguagePreferencePage` (`5266-5516`), `NppIndentationPreferencePage` (`5517-5934`), `NppHighlightingPreferencePage` (`5935-6215`) and `NppFileAssociationPreferencePage` (`6341-6630`). Each page is its child dialog: `loadSettings` is `WM_INITDIALOG`, the control actions are the `WM_COMMAND` cases, and the gated ink is `WM_CTLCOLORSTATIC`. Like the reference's children they load once, with no refresh/apply contract.
- **`NppPageListBox` (`432-708`) + `NppPageListBoxDelegate`** — the reusable `LB_*` surface the Language and Indentation pages need: `getCount`/`getItem`/`getCurSel`/`setCurSel`/`setCurSelVisible`/`addString`/`deleteString`/`resetContent`/`findStringExact:fromIndex:`, `LBS_NOINTEGRALHEIGHT` and `LBS_HASSTRINGS` semantics, `LBN_SELCHANGE` through the delegate, and a `_suppressNotification` latch around every mutation because `-[NSTableView reloadData]` posts a selection notification from inside itself (the Phase-55 lesson, now structural).
- **`NppFileAssociationStore` (`6216-6340`)** — the Tier-2 replacement for the reference's HKCR layer. Reads go through `-[NSWorkspace URLForApplicationToOpenContentType:]` on the UTI the extension maps to; writes through `-[NSWorkspace setDefaultApplicationAtURL:toOpenContentType:completionHandler:]`, behind a `dispatch_semaphore` because the reference's `RegSetValueExW` is synchronous and its callers read the result immediately. `Notepad++_backup` becomes `_previousHandlers`, so Restore keeps its meaning. Unregistering a type with nothing recorded is a documented no-op that returns YES (Windows deletes a value; Launch Services has no "unset"). The store is injectable (`writesDisabled`, `applicationBundleId`) so the page is testable without touching the machine's real defaults.
- **`NppEditLengthFormatter` (`709-…`)** — the `EN_UPDATE` character limiter that caps the extension edit at `extNameMax`, as an `NSFormatter` (the reference's `EN_UPDATE` truncation fires *before* the control repaints, which is why a formatter and not a `controlTextDidChange:` is the faithful shape).
- **The seven `GUIConfig` chapters (`Parameters.h:1522-1535`, `Parameters.cpp:4400-…`)** — `writeCheckHistoryFilesConfig`, `writeMaintainIndentConfig`, `writeTagsMatchHighLightConfig`, `writeSmartHighLightConfig`, `writeLangsExcludedConfig`, `writeTabSettingConfig`, `writeOpenSaveDirConfig`, each upserted in place with the reference's attribute order, all exit-only through the dispatcher's `quitSessionTail` (`NppCommandDispatcher.mm:13960`), plus the two `MISC` attributes (`backSlashIsEscapeCharacterForSql`, `isFolderDroppedOpenFiles`) written in the reference's own order (`Parameters.cpp:8145-8166`). `writeExcludedLangList`'s thirteen gr-accumulators fold into array arithmetic with byte-identical output.
- **`insertTabInfo` (`Parameters.cpp:4725-…`)** — the one page write that is *not* exit-only: Preferences ▸ Indentation persists a language's `tabSettings`/`backspaceUnindent` into the user `langs.xml` on every change, exactly as `Parameters.cpp:8950-8987` does. The reference's second loop over the external-lexer documents is unreachable here (its external-lexer loader yields no entries) and is documented rather than invented.
- **The nine dispatcher seams (`NppCommandDispatcher.h:321-…`, `.mm:2354-…`)** — `refreshWorkingDir` (`NPPM_INTERNAL_REFRESHWORKDIR`, `NppBigSwitch.cpp:4094-4101` → `Notepad_plus::setWorkingDir`'s policy `:7351-7364`), `applyRecentFileHistorySize`, `updateRecentFileListMenu`, `applyTabSettingsToActiveView`, the three indicator clears, `applySqlBackslashEscapeToOpenFiles`, and `invalidateLanguageMenu` — the port's answer to `NPPM_INTERNAL_GETMENU` + `DeleteMenu`/`InsertMenu` + `DrawMenuBar`, because the Language menu is built on demand from the model. Two menu builders now exist (`_buildLanguageMenuFlat` for the compact variant, the ordinary one otherwise), chosen from the launch-time snapshot the reference's `DeleteMenu` loop implicitly carries, with `setLangMenuCompactAtLaunchSnapshot:` as the test seam.
- **`nppExpandEnvironmentStringsW` (`NppCommon.cpp:417-…`, header `:218-231`)** — the Tier-3 shape of `ExpandEnvironmentStringsW` for `_defaultDir` → `_defaultDirExp` (`Parameters.cpp:6884`): a leading `~` for the home directory and `$NAME`/`${NAME}` references, with unknown names left verbatim exactly like the Windows API leaves `%MISSING%`. `%NAME%` stays literal — there is no Windows environment syntax on macOS, and the rule is stated in the header rather than hidden in the code.
- **The `Admin` gate done as a two-way set** — the reference's `RegExtDlg::onInitDialog` only ever *hides* the notice and *enables* the three lists when elevated, because its dialog is created fresh on every open. The port builds its pages once, so the same `loadSettings` re-run must land in the same place either way: the page now sets `_adminMsgLabel.hidden` **and** all three `listBoxEnabled` from `isAdmin()`, never from the previous state. `isAdmin()` itself is derived at boot (`Parameters.cpp:232-234`, `geteuid() == 0` — the macOS answer to the `CheckTokenMembership` probe of `Notepad_plus.cpp:222-236`).
- **Two test seams that make message boxes and the recent-file cap observable** — `messageBoxOkNoticeHandler` (the Language page's `LanguageMenuCompactWarning` `MB_OK` box is recorded instead of run, so the suite can prove the branch fires without a modal sheet) and `recentFileListUserMax` (the page's Max-number edit answers `LastRecentFileList::_userMax`, not a parallel copy).
- **The ten `prefDlg.*Handler` blocks (`AppDelegate.mm:911-…`)** — the page-level effects the App layer owns: the folder browser, the working-directory refresh, the recent-file menu rebuild, the language-menu invalidation, the indicator clears, the SQL-backslash sweep, the tab-settings apply to the active view, and the association store's read/write pair.
- **QA hook `NPP_QA_PHASE56=dir|history|display|assoc|lang|langoff|indent|indentlang|hilite|hilitedis`** + `qa/phase56/{shoot.sh,shootref.sh,parity.py,wclick56.py,wkey.py}`.

**Lessons this phase:**

1. **A page that must match a fresh Win32 child dialog has to re-derive every gated control, not just the ones that turn on.** The File Association page's admin branch in the reference is one-directional (`ShowWindow` the notice off, `EnableWindow` the lists on) because the dialog never outlives the OK click. Reusing the port's page made that asymmetry a bug: after one admin-mode run the lists stayed live forever. Two-way set, derived from `isAdmin()` on every `loadSettings`. Same class, same phase: the Language page's `loadSettings` now starts with an explicit `resetContent` on both lists.
2. **Name a QA mode after the state the capture *shows*, and read the reference's own capture before writing the assertion.** Two of my ten modes were named for a guess about the defaults: `hiliteon` implied the factory had Smart Highlighting off, but `NppGUI::_enableSmartHilite = true` (`Parameters.h:769`), so the click *disables* — the mode is now `hilitedis`. My guesses about three more defaults (`_checkHistoryFiles`, `backSlashIsEscapeCharacterForSql`, `_backspaceUnindent`) were wrong in the same direction, and the port was right in all three cases. The reference's pixels are the ground truth; hardcoding "expected" values into a parity script only measures the author's memory.
3. **Vertical border lines are the parity feature; text rows are not.** No row detector can align these two renderers: Wine and AppKit antialias and space differently, a group box's caption breaks its top border by a different amount on each side, a long `LTEXT` passes any row-ink threshold, and the reference's disabled statics are black. A continuous vertical run ≥ 60 px has no analogue in running text, and each one yields its `x` plus its top and bottom — i.e. the rc template's box rectangle, which is exactly what has to match. `parity.py` measures those and gets 1-2 px on every box edge of all six pages.
4. **A checkbox glyph is not at the same place in both renderers, so the state test samples two offsets.** Wine draws its 7×6 DLU box about 2 DLU *above* the control's rc top; AppKit centres its box in the rect. One rc-derived sample window reads "unchecked" for every control on the reference's side. The per-side offsets are documented in the script, and the checked signal differs too: black ink on Wine, the accent-blue fill on macOS.
5. **A Win32 group box is not its siblings' parent, and the port's `NppGroupBoxView` must keep that.** `IndentationSubDlg` hides `IDC_GR_TABVALUE_STATIC` on `[Default]` (`preferenceDlg.cpp:4356`) yet its "children" — the Indent-size row, the two radios, the backspace checkbox — stay drawn, because they are siblings in the dialog. The reference's own capture proves it (thousands of dark ink pixels inside the hidden box's rectangle), and the port matches because its page controls are siblings of the box view too. A `NSBox` with a content view would have hidden them and looked *more* correct while being wrong.
6. **`PIL`'s `PixelAccess` does not keep its `Image` alive.** `Image.open(p).load()` with no reference to the image lets the buffer be recycled, and two different captures then compare byte-identical — which is how three "state changed" checks passed against a region that had not changed and one failed against a region that had. Every reader in the script now goes through a cache that holds the `Image`.
7. **`performClick:` on a disabled `NSButton` is a no-op, so a gate can only be exercised through the control that owns it.** Driving the Highlighting page's second state by clicking a gated child after disabling it silently did nothing; the only way to reach the state is the Enable checkbox itself. That is also exactly the reference's behaviour (`EnableWindow`'d controls do not answer `BM_CLICK`), so the port needed no change — the QA hook did.
8. **Objective-C++ details that bite when a self-test reaches into a page:** a `@protocol` cannot be declared inside a method body (the local `NppP56EditCommit` protocol is file-scope); a block captures a local by value, so a page variable assigned after the block is built must be `__block` or the block sees `nil`; `NSIndexSet` answers `containsIndex:`, not `isIndex:`; and an enum-typed field (`_openSaveDir`, `_maintainIndent`) needs `auto` in a save/restore pair or the save silently narrows.
9. **`-[NSTableView reloadData]` re-posting its selection notification** (Phase 55's lesson) is structural here, not a one-off: `NppPageListBox` wraps every mutation in `_suppressNotification` and re-selects, which is why the Indentation page can fill 40+ rows without the page thinking the user picked one.
10. **Reference quirks kept verbatim:** the `MaitainIndent` element-name typo (the reader accepts the misspelling and the writer emits it); the `Don't check at launch time` checkbox's inverted `!nppGUI._checkHistoryFiles`; the 3-char and 4-char `GetDlgItemText` buffers on the two number edits (which is why a 4-digit entry clamps differently in the two fields); `setCustomLen(0)` from the Only-File-Name and Full-Path radios, which greys the length edit *and* leaves the note's ink to `WM_CTLCOLORSTATIC`; the `grN` bit map where bit *b* of `grN` is `LangType` `N*8+b` and the reader pushes `gr0` first so `L_HTML` precedes `L_ADA`; the Language page's `MB_OK` warning that promises a restart it does not force; the Highlighting page's `Matching` box title that only greys in dark mode (`preferenceDlg.cpp:5135-5139`).
11. **The reference's own environment still lies in two places, both documented, both followed by the source:** disabled *static* labels render `#000000` under Wine (the port paints the source's `COLOR_GRAYTEXT` `#808080`), and the rc's `EDITTEXT` carries a sunken frame that is a crisp line pair while the port's `NSTextField` bezel is a 1 px light stroke — so `parity.py` allows exactly three reference-only border lines on the Default Directory page (the edit's two frame lines and its `...` button's) and labels them as a rendering delta rather than a layout one.

**Verification:**

- Build: **zero errors / zero warnings**.
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 2644 ✅` (**117 new Phase-56 checks**, baseline 2527→2644, stable across re-runs). The sections cover environment expansion, the `setWorkingDir` policy, all six pages' controls/state/handlers/quirks (both `GetDlgItemText` buffer sizes, the inverted Don't-check, the radio cross-clears, the toggle-not-read branches, the gate-disabled controls, `LB_ADDSTRING` append order), both Language-menu variants plus the excluded filter, a real `langs.xml` write through a redirected `_userPath`, the seven chapter writers against an empty tree, the `grN` bit map decoded back to `LangType`s, the MISC yes/no pair, the `MaitainIndent` typo alias, and the full state restore.
- Screenshots: `qa/phase56/01..10-*.png` (the port) + `qa/phase56/ref/1..6-*.png` (the live reference, driven to the same six pages). `parity.py`: **56 checks, all green** — the page fill `#F5F5F5` on both sides of all six pages; every vertical border of the reference present in the port at the same x (worst 2 px) with the same DLU top (worst 1.23) and the same height (worst 0.60); the outermost box the same width on all six; **26 of 26 checkbox and radio states identical to the reference's own capture**; and the four gated states proven as ink — the Customize radio moves the length edit and its note from grey to black, a current Language row moves the `->` mover to live ink, a language row shows the Use-default-value checkbox and greys the four value controls, and Enable off greys the four Smart Highlighting children.
- Disk: the port's `session.xml` stays **`51c0621cf189fb0eba41dc4658938fa9`** and its `langs.xml` still carries only the model's own two `tabSettings` attributes (python, yaml) — every QA instance is SIGKILLed, so no chapter leaked. Reference repo: `git status --porcelain` **clean**; the reference's `session.xml` md5 `7c14c3b2236b0ab27bce229cdfc4412c` unchanged, its `config.xml` untouched since before this session, and its Preferences dialog closed with its document unmodified.

**Decisions locked:** the File Association page's registry is a **Tier-2 Launch Services store behind an injectable object**, never a direct `NSWorkspace` call from the page — the page's logic (the language→extension-group matrix `kRegExtGroups[10][18]`, the select-all/restore/unregister flows, the `extNameMax` cap) is ported verbatim and the machine's real defaults are only touched through the seam; `HKCR\…\Notepad++_backup` maps to an in-memory `_previousHandlers` rather than a persisted key; the elevation answer is one derived flag that both the About dialog and this page read; the Language menu's "next launch" semantics are kept as a launch-time snapshot instead of live menu surgery, so the reference's own "restart to see the change" behaviour survives without an `HMENU`; the seven chapters are exit-only and `insertTabInfo` is live, because that is what the reference does; and the QA corpus stays light-mode (the `_qa34Prepare` Aqua pin) so Phase 51-56 captures remain comparable.

**Known gaps (by design):** Launch Services cannot express everything HKCR does — the reference's per-extension icon, DDE and shell-verb keys are Tier-1 drops (there is no macOS equivalent of writing a `shell\open\command` value), and "unregister" with no recorded previous handler is a no-op rather than a deletion; the page's language→extension matrix follows the reference's `defExtArray`, so extensions the reference does not list are not offered; the page's strings stay English until the page-string localization pass (Phase 58); and the reference's `AssocChangeKey`/`AssocQueryKey` error-code reporting (`RegExtDlg` shows the registry's own message) has no counterpart — the store's completion handler's `NSError` is surfaced as a plain failure notice.

## Phase 57 — Preferences ▸ Print + Backup + Auto-Completion + Delimiter ✅ (2026-12-04)

**Reference files ported:** `WinControls/Preference/preference.rc:376-430` (`IDD_PREFERENCE_SUB_PRINT`), `:455-480` (`_BACKUP`), `:482-523` (`_AUTOCOMPLETION`), `:557-577` (`_DELIMITER`); `preferenceDlg.cpp` — `PrintSubDlg` `5231-5597` (the two font combos `5275-5290`, the variable list `5311-5327`, `EN_SETFOCUS` `5434-5462`, the six edit→field map `5400-5425`, the four radio + `^=` style cases `5527-5556`, `IDC_BUTTON_ADDVAR` `5558-5591`), `BackupSubDlg` `5600-5861` (`updateBackupSessionGUI` `5818-5836`, `updateBackupOnSaveGUI` `5840-5854`, `customDirCheckChanged` `5801-5806`, the timing edit's EN_CHANGE/EN_KILLFOCUS `5706-5744`, `folderBrowser(IDC_BACKUPDIR_EDIT)` `5811`), `AutoCompletionSubDlg` `5864-6229` (`setAutoCompletionControlsEnabled` `5998-6018`, `WM_HSCROLL` `6023-6033`, the six-edit pair rebuild `6041-6067`, `enableCheckChanged` `6078-6107`, the three radios `6124-6141`, the five title swaps `6180-6221`), `DelimiterSubDlg` `6386-6712` (`getWarningText`/`detectSpace` `6399-6497`, `setCtrlsPos` `6516-6527`, the two radios `6689-6700`); `NppNotification.cpp:229-380` (`SCN_DOUBLECLICK` — the whole delimiter-selection scan); `Notepad_plus.cpp:8985-9005` (the snapshot backup thread); `Parameters.cpp` — the readers `6721-6749` (`Print`, incl. the `getRangeDefaultAttribute` clamp), `6755-6763` (`Backup`), `6225-6232` (`RememberLastSession`/`KeepSessionAbsentFileEntries`), `6787-6812` (`auto-completion`/`auto-insert`), `6904-6919` (`wordCharList`/`delimiterSelection`, the 1..255 gate), and the `writeGUIParams` halves `7897-7904`, `7947-7957`, `7998-8024`, `8095-8110`, `8432-8459`; `Parameters.h:528-562` (`PrintSettings`) + `:682-684` (the three delimiter fields); `english.xml:1760-1769` (the word-character warning's four pieces).

**Goal:** the four pages that own the print *settings* (not the printing engine — `IDM_FILEPRINT` stays the documented Phase-59 stub), the session-snapshot half of the model, the auto-completion/auto-insert control surface, and the Delimiter page whose `Ctrl + double click` gesture is a live editor feature today.

**What was built:**

- **The four pages (`NppPreferenceDialog.mm:6380-8053`)** — `NppPrintHFRow` (the Header/Footer row: font-name + font-size combos + Bold/Italic checks, built twice from one template like the rc's two identical row blocks), `NppPrintPreferencePage` (`6403-6942`), `NppBackupPreferencePage` (`6967-7286`), `NppAutoCompletionPreferencePage` (`7310-7746`) and `NppDelimiterPreferencePage` (`7772-8053`), routed at list rows 14/16/17/19 with the reference's display names, and ~130 control ids registered under the reference's `preference_rc.h` values so a page reads its own controls back the way `GetDlgItem` does.
- **`PrintSettings` + the eight config chapters** — `Parameters.h:259-290` (verbatim, with `NppDockRect` standing in for the Win32 `RECT` so the `_marge.left/top/right/bottom` reads stay character-identical) and `NppGUI._leftmostDelimiter/_rightmostDelimiter/_delimiterSelectionOnEntireDocument` (`Parameters.h:682-684`). Eight targeted find-or-create writers (`writePrintConfig` `Parameters.cpp:4892`, `writeBackupConfig` `:4954`, `writeWordCharListConfig` `:4994`, `writeDelimiterSelectionConfig` `:5033`, `writeRememberLastSessionConfig` `:4810`, `writeKeepSessionAbsentFileEntriesConfig` `:4850`, plus the Phase-40 `writeAutoCompleteConfig`/`writeAutoInsertConfig` now fed by the live page) all run from `quitSessionTail` (`NppCommandDispatcher.mm:13997-14004`) — exit-only, like the reference's `writeGUIParams` halves.
- **The live `Ctrl + double click` delimiter selection (`AppDelegate.mm:17772-17945`)** — `NppNotification.cpp:229-380` verbatim in the `SCN_DOUBLECLICK` branch: same-delimiter closest-pair walk with the escaped-quote skip, the stack-pair scan that keeps the innermost enclosing pair, the single-line buffer with the line-relative click offset, the entire-document mode, and the `anchor = left + 1` / `current = right` selection that picks the *content* between the delimiters. The gesture itself is **Cmd + double click** (Tier-2: the Cocoa frontend maps Command → `KeyMod::Ctrl`, Control → `KeyMod::Meta`, and AppKit spends Ctrl-click on right-clicks — `ScintillaCocoa.mm:2269-2276`); the `modifiers == SCMOD_CTRL` test stays the reference's own.
- **The snapshot backup timer (`AppDelegate.mm:18046-18105`)** — the port's GCD answer to `Notepad_plus.cpp:8985-9005`'s worker thread: a `dispatch_source` timer on a private serial queue at `max(1000, _snapshotBackupTiming)` ms posting the save-backup on the main queue, started/stopped by `NPPM_INTERNAL_ENABLESNAPSHOT`'s equivalent through the `snapshotBackupHandler` seam, and — like the reference's loop — *re-testing* `isSnapshotMode()` on every tick, so unchecking the box stops the writes without a restart.
- **The word-character sync seam** — `prefDlg.wordCharsHandler` → `applyWordCharsToBothViews` (`AppDelegate.mm:974`): the Delimiter page's `SCI_WORDCHARS` update on both views, the reference's `NPPM_INTERNAL_SETWORDCHARS` fan-out.
- **`NppGroupBoxView` now draws an untitled box's frame** (`title:@""` no longer early-returns) — the Backup page's `GROUPBOX "",167,6,305,54` is invisible in the rc *listing* but drawn on screen, and the parity harness caught the port omitting it.
- **QA hook `NPP_QA_PHASE57=print|printadd|backup|backupoff|backupsimple|backupdir|autoc|aucoff|autocpair|delim|delimcustom|delimmulti`** + `qa/phase57/{shoot.sh,shootref.sh,wclick57.py,wkey.py,parity.py}` — twelve captures, four reference pages re-driven live (the category list needs x=950, row n at y = 199.25 + 13n).

**Lessons this phase:**

1. **A page whose `loadSettings` runs on every page switch must clear every combo before repopulating.** The reference's `WM_INITDIALOG` runs once per dialog creation; the port's page re-runs `readValues` whenever the category list moves, so the four Print combos and the variable list grew a second set of seven on the second visit. `removeAllItems` first — and the self-test now re-runs `loadSettings` and asserts the count, not just the first fill.
2. **`SetDlgItemText` fires `EN_CHANGE`; `stringValue =` does not.** The Add-variable button's preview-panel fill is *indirect* — the splice writes the edit and the resulting `EN_CHANGE` stores the pattern and mirrors the panel. The port's button calls the page's own `textChanged:` after setting the field, and the suite proves the whole chain including the reference's quirk that a *margin* field can be the Add target (because `_focusedEditCtrl` is recorded before the `EN_SETFOCUS` mapping switch, cpp:5438) and the ES_NUMBER edit then reads the macro back as 0.
3. **The reference's clamps are part of the behaviour**: the `printOption` reader's `getRangeDefaultAttribute` range `[SC_PRINT_NORMAL..SC_PRINT_COLOURONWHITE]` silently drops a written `printOption="4"` (`SC_PRINT_COLOURONWHITEDEFAULTBG` — which the UI itself can store!), the delimiter-code reader gate keeps any code outside 1..255 at the field's *previous* character, and the backup-dir edit is `WM_GETTEXT MAX_PATH`-capped at 259 characters. All three are verbatim in the port and all three are asserted, because none of them is guessable from the attribute names.
4. **The selection a delimiter scan makes is the *content*, not the delimiters** — `SCI_SETANCHOR(left + 1)` + `SCI_SETCURRENTPOS(right)`. Three test expectations were wrong before one was right, and each wrong guess taught the same lesson: *index the actual string, not the intended one* (`f(g(h)i)j` has `)` at 5, not at 6). `SCI_SETCURRENTPOS` also does not move the anchor, so a test that wants "no selection left behind" must `SCI_SETSEL` explicitly.
5. **In a flipped page view, "down" is `origin.y` increasing.** The Delimiter page's `setCtrlsPos` moves the Close pair to the double-length caption's right edge — down *and* right — and the assertion had to be written in the page's own coordinate space, which is the flipped one (`isFlipped YES` since Phase 51).
6. **Three gated states are invisible on macOS and are asserted by the suite instead of by pixels**, documented in `parity.py` and PLATFORM_MAPPING: the reference's disabled `EDITTEXT` keeps a sunken frame that the port's borderless bezel cannot show (Backup dir edit, Delimiter word-char edit), and the disabled `msctls_trackbar32` draws a grey trough the port's `NSSlider` does not reproduce. The pixel harness asserts the *enabled* frames and the `changed()` delta; the suite asserts `isEnabled`.
7. **The reference's two-level gate is genuinely two-level**: leaving *None* wakes only `IDC_BACKUPDIR_CHECK` — the edit, the `...` button and the `IDD_BACKUPDIR_STATIC` caption's ink all sit behind the *checkbox*, not the radio group. Proving that needed three captures (`backup`, `backupsimple`, `backupdir`) because two states cannot distinguish "radio gates everything" from "radio gates the checkbox, checkbox gates the rest".
8. **Reference quirks kept verbatim:** the Bold/Italic checks `^=` their style bit instead of reading the box; `customDirCheckChanged` writes `!_useDir`; turning *Remember current session* off *calls* the snapshot checkbox's handler, so `_isSnapshotMode` follows; the timing edit's 0 → 1000 ms + rewrite-with-1, empty-field no-op, and `EN_KILLFOCUS` writing the stored seconds back; auto-completion off clears all three radios *plus* brief and ignore-numbers; the on-branch picks *both* and clears ignore-numbers; the function radio clears brief too; the five Auto-Insert labels swap `" ("` ↔ `" (  )"` two ways; the default word-char radio *clears* the warning even though the list still holds spaces; `getWarningText`'s `"  in your character list"` double space from the resource pieces; `setCtrlsPos` only *shows/hides* the second-line caption — the single-line "bla bla" stays visible in both states; the delimiter edits store the first character only (`EM_LIMITTEXT 1`).

**Verification:**

- Build: **zero errors / zero warnings**.
- Console: `NppCore self-test: ALL 73 ✅` · `NppBuffer 159 ✅` · `NppEditorView ALL 2737 ✅` (**93 new Phase-57 checks**, baseline 2644→2737, stable across re-runs). The sections cover the `PrintSettings` defaults/radios/`^=`/margin writes, the `EN_SETFOCUS`+`EN_CHANGE` preview pair and the Add-variable splice (including the margin-field target), the Backup page's two-level gate + timing quirks + MAX_PATH cap, the GCD timer's start/stop/guard, the auto-completion enable gate with its three clears and the five title swaps, the three-pair rebuild with the half-pair drop, `getWarningText`'s counts, the delimiter scan on the live view (same-delimiter, escaped quote, innermost stack pair, unbalanced opener, single-line vs entire-document, the `SCMOD_CTRL` test), and all eight chapters through a real `config.xml` round trip including the `printOption` clamp and the 1..255 gate.
- Screenshots: `qa/phase57/01..12-*.png` (the port) + `qa/phase57/ref/1..4-*.png` (the live reference, driven to the same four pages). `parity.py`: **95 checks, all green** — the page fill on both sides of all four pages; every vertical border of the reference present in the port at the same x (exact ±3 px @2x) with the same DLU top (Backup page 5.0 DLU top slack, documented: the reference's opaque Win32 checkbox background erases the untitled group box's corner the port's transparent `NSButton` leaves drawn) and the same bottom (±1.5 DLU); **35 checkbox + radio glyph states identical to the reference's own capture**; and the eight gated states proven as ink/diff — backupoff/backupsimple/backupdir's two-level gate, aucoff's nine-control grey-out, autocpair's title swap, printadd's caption rename + panel mirror + spliced text, delimmulti's moved Close pair + the two captions' show/hide, delimcustom's warning ink + the radio marks.
- Disk: the port's `session.xml` stays **`51c0621cf189fb0eba41dc4658938fa9`** — every QA instance is SIGKILLed, so no chapter leaked. Reference repo: `git status --porcelain` **clean**; the running Windows reference stayed document-clean (its Preferences dialog closed on the MISC page, no edit left behind).

**Decisions locked:** the *printing engine* (`Printer.cpp`, `IDM_FILEPRINT`, `NPPM_PRINTFILE`) is **Phase 59** — this phase ports the Print page as the settings UI it is on a machine without the engine, and the dispatcher's print command stays the documented no-op stub; the `Ctrl + double click` gesture maps to **Cmd + double click** (Tier-2, `ScintillaCocoa.mm`'s own modifier translation), not to a re-mapped Control; the snapshot thread is a **GCD timer that re-tests `isSnapshotMode()` per tick** rather than a start/stop-per-toggle thread, because the reference's own loop re-tests; the folder browser is `NSOpenPanel` behind the page's browse button; the three pixel-invisible gated states are suite-asserted and documented rather than faked with custom drawing; and the page strings stay English until the Phase-58 localization pass.

**Known gaps (by design):** the actual printing (`Printer.cpp`'s `printCompareProc`/header-footer painting/`IDM_FILEPRINT` — Phase 59; the page's four combos, the live preview panel and the `^=` style bits are all live and feed `PrintSettings` today); the Auto-Completion page's slider is AppKit's `NSSlider` (the tick marks and the `msctls_trackbar32` disabled grey are Tier-1 drops); `IDD_BACKUPDIR_RESTORESESSION_PATH_EDIT` is a read-only `NSTextField` — the reference's `ES_READONLY` edit's sunken frame is the documented frame delta; the Delimiter page's URL-hotspot half of `SCN_DOUBLECLICK` (no-modifier) stays with its own chapter; and the five word-character warning strings + all page captions arrive with Phase 58's localization pass.

## Phase 58 — Preferences ▸ Searching + Multi-Instance & Date + Performance + Cloud & Link + MISC ✅ (2026-12-04)

> **Renumber note (the 2026-12-01 re-grouping, restated here because this entry is where it bites):** what earlier entries call "the Phase-58 localization pass" is **Phase 61**. This phase is the five pages + the clickable-link engine only; the page captions stay built-in English, and the General page's localization combo keeps its English-only pack list until Phase 61 ports `localization.xml`/`english.xml`. The page *titles* ("Searching", "Multi-Instance & Date", …) are already the reference's English display names and do not wait for it.

**Reference files ported:** `WinControls/Preference/preference.rc:432-453` (`IDD_PREFERENCE_SUB_SEARCHING`), `:525-551` (`_MULTIINSTANCE`), `:579-596` (`_CLOUD_LINK`), `:613-630` (`_PERFORMANCE`), `:632-668` (`_MISC`); `preferenceDlg.cpp` — `SearchingPreferenceDlg` `7238-7455` (the two edits' clamp ladders `7325-7391`, the fill-check gate `7396-7415`, the six plain checkboxes `7417-7445`, the two `(?)` tips' link/gray ink `7305-7320`), `MultiInstanceSubDlg` `6232-6360` (the three radios, the eight `*KeepState` boxes, the format edit's EN_CHANGE → BTTF preview `6291-6303`), `CloudAndLinkSubDlg` `6713-6920` (the `withCloud` init pair, the `Invalid path`/`Invalid path.` two-spelling pair, the `setCloudChoice`/`removeCloudChoice`/`isCloudPathChanged` trio, the link gate `6838-6866`, the 2048-char schemes read), `PerformanceSubDlg` `6924-7090` (the enable gate's six `EnableWindow`s + the two captions' ink pair, the `archType`-gated suppress-2GB row, the 2047 cap), `MiscSubDlg` `3336-3661` (the File-Auto-Detection combo + the cd-bit recomputation, the systray/rendering/auto-updater rows, the nine checkboxes, the two extension edits); `Notepad_plus.cpp` — `isUrlSchemeSupported` `3401-3416`, `scanToUrlStart`/`scanToUrlEnd`/`removeUnwantedTrailingCharFromUrl` `3418-3690`, `addHotSpot` `3696-3782`, `getVisibleStartAndEndPosition` (`ScintillaEditView.cpp:2802-2814`), `getIndicatorRange` (`:4091-4105`), the `SCN_DOUBLECLICK` URL branch (`NppNotification.cpp`), the `WM_LBUTTONUP`/`_linkTriggered` re-scan pair, `setTitle` (`Notepad_plus.cpp:4362-4397`), the `IDC_PREV/NEXT_DOC` tails, `IDM_EDIT_COPY_LINK` (`NppCommands.cpp`), `deactivateWordWrap` (`Buffer.cpp:992-1000` caller); `Parameters.cpp` — the readers `6173-6202` (`Auto-detection`, the `cd*` bit algebra), `6204` (`TrayIcon`), `6235-6238`/`6240-6243` (`DetectEncoding`/`SaveAllConfirm`), `6305` (`TaskList`), `6310` (`MRU`), `6315` (`URL`, the catch pair), `6342` (`uriCustomizedSchemes`), `6827`/`6838` (`sessionExt`/`workspaceExt`), `6849` (`noUpdate` + the `Date` value type `9275-9337`), `6894` (`titleBar`), `6925` (`largeFileRestriction`), `6949` (`multiInst`), `6976-7001` (`Searching`), the `MISC` chapter's `writeTechnologyEngine` attribute, `7020-7023` (the rendering-mode combo — the chapter's other attributes already rode their own phases), the cloud trio `4485-4520` + `writeSettingsFilesOnCloudForThe1stTime`, and the `writeGUIParams` halves; `Parameters.h` (`Date`, `AutoUpdateOptions`, `MultiInstSetting`, `urlMode`, `writeTechnologyEngine`, `_uriSchemes`, `_cloudPath`, the eight `*KeepState`, the Searching fields, `LargeFileRestriction`).

**Goal:** the five pages that close the Preferences span (51-58), and with them the **clickable-link engine** — the URL scanner, `addHotSpot`'s indicator painting, the double-click-to-open hop, the `_linkTriggered` repaint machinery, and the title-bar builder the MISC page's "Show only filename" checkbox feeds. The reference's own `URL=2` config value is the factory `urlUnderLineFg`, so every one of these pages' states is a *factory* state — the port's empty config tree needs no nudging for the parity captures.

**What was built:**

- **The model layer (`NppCore`)** — `NppConstants.h`: `MultiInstSetting`, `urlMode`, `writeTechnologyEngine`, the `sta_*` tray actions, the `cd*` auto-detect bits, `FINDREPLACE_MAXLENGTH`, `FILL_FINDWHAT_THRESHOLD_DEFAULT`, `FINDREPLACE_INSELECTION_THRESHOLD_DEFAULT`, `NPP_STYLING_FILESIZE_LIMIT_DEFAULT`; `Parameters.h`: the `Date` value type, `AutoUpdateOptions`, and the ~35 `NppGUI`/`NppAppDefaults` fields the five pages own; `Parameters.cpp`: the fifteen chapter readers above (+ the `MISC` render-engine attribute) (the `URL` chapter's `invalid_argument`/`out_of_range` catch pair, the `Searching` chapter's `getRangeDefaultAttribute` clamp + the legacy `optStopFillingFindField` coupling, the `noUpdate` child-text/autoUpdateMode double read), the `Date` parser kept verbatim **including its missing `stoi` catch** (an 8-character non-numeric `nextUpdateDate` aborts the reference too — documented, unreachable from the UI, and the suite avoids it), the cloud trio (`setCloudChoice`/`removeCloudChoice`/`isCloudPathChanged` over `<settings>/cloud/choice`) + the boot "Detection cloud settings" hop + the cloud exit hook, and the fifteen exit-only writers (`writeNoUpdateConfig`, `writeAutoDetectionConfig`, `writeTrayIconConfig`, `writeDetectEncodingConfig`, `writeSaveAllConfirmConfig`, `writeTaskListConfig`, `writeMRUConfig`, `writeURLConfig`, `writeUriCustomizedSchemesConfig`, `writeSessionExtConfig`, `writeWorkspaceExtConfig`, `writeTitleBarConfig`, `writeLargeFileRestrictionConfig`, `writeMultiInstConfig`, `writeSearchingConfig`) all run from `quitSessionTail` (`NppCommandDispatcher.mm:14121-14135`), plus the render-engine attribute grown into `writeMiscConfig`.
- **The URL scanner (`NppUrlScanner.{h,cpp}`, 80 + 425 lines)** — `scanToUrlStart`/`scanToUrlEnd`/`removeUnwantedTrailingCharFromUrl`/`isUrlSchemeSupported`/`nppIsUrl` verbatim, including the reference's dead `if (i == 0) return false;` guard (the trailing space-skip loop makes it unreachable — the suite proves a scheme behind a double space still matches) and the bracket-balance block transcribed against `Notepad_plus.cpp:3599-3621`. `InternetCrackUrl` becomes `nppInternetCrackUrlApprox` (Tier-2, the decision table documented in the header): scheme `:`, optional `//`, non-empty host, digits-only optional port.
- **The clickable-link engine** — `NppViewManager addHotSpot:` (`Notepad_plus.cpp:3696-3782` verbatim; the port's documents are always `SC_CP_UTF8`, so the reference's codepage `MultiByteToWideChar`/`WideCharToMultiByte` hops become the UTF-8 ↔ UTF-32 pair over the explicit byte span), `linkTriggered` + `attemptingCloseOnQuit` flags, the `SCN_PAINTED` seam (a link-triggered paint re-runs `addHotSpot` with a nil view), `getVisibleStartAndEndPosition` (`self.bounds` — Tier-2) + `getIndicatorRange` on `NppEditorView`, `+notifyLinkTriggeredForView:` (the reference's `VK_PRIOR`/`VK_NEXT` keyUp and GoToLine `WM_LBUTTONUP` synthetic paints, keyCode 116/121), the `SCN_UPDATEUI` `V_SCROLL` + `SCN_MODIFIED` hooks, the `SCN_DOUBLECLICK` URL branch (NSWorkspace `openURL` — Tier-2; the `WM_LBUTTONUP` post + `isUncFileUrl`/`serverWhiteList` gate are Tier-4 drops), `IDM_EDIT_COPY_LINK`, the `IDC_PREV/NEXT_DOC` `_linkTriggered` tails, the theme-change re-scan, the quit-tail `attemptingCloseOnQuit` guard pair, and the dispatcher seams `updateClickableLinks:`/`cleanBraceMatch`/`cleanSmartHiliting`/`docModifiedByReplaceAllForBuffer:` (`NppCommandDispatcher.mm:1996-2043`).
- **`setTitle` verbatim (`AppDelegate.mm`)** — the `*` dirty prefix, `_shortTitlebar`'s filename-vs-path switch, `" - Notepad++"`, the `tbAdd`/`[Administrator]` tails inert-but-present (Tier-4: no CLI parser until Phase 69, no elevation concept), wired through the `titleBarUpdateHandler` seam on the Preferences dialog (the reference's `NPPM_INTERNAL_UPDATETITLEBAR`).
- **The `deactivateWordWrap` seam** — `NppNotepadPlusHost::deactivateWordWrap()` default no-op + the App override dispatching `IDM_VIEW_WRAP` (the reference's toggle semantics), called from `Buffer::loadFile` for the large-file case — the Performance page's "Deactivate Word Wrap globally" flag is now live for the first time.
- **The five pages (`NppPreferenceDialog.mm:8068-9543`)** — `NppSearchingPreferencePage` (`8071-8339`: the two ES_NUMBER edits' clamp ladders with the rewrite-re-enters-EN_CHANGE behavior, the fill-check gate's four controls + the caret box's *unchecked* fall-through clearing both control and model, the two `(?)` tips' hotlight/gray ink), `NppMultiInstancePreferencePage` (`8357-8584`: the three radios, the eight `*KeepState` boxes, the format edit → BTTF preview pair — the `_BTTF_time` SYSTEMTIME is the static `NppBttfDate()` 1985-10-26 16:24:42, the restart note), `NppCloudAndLinkPreferencePage` (`8601-8857`: the `withCloud` radio pair + path edit + `...` browser + the two warning spellings kept distinct ("Invalid path" at init, "Invalid path." on EN_CHANGE), the `setCloudChoice`/`removeCloudChoice` writes, the Enable gate's three dependents + the caption's ink, the 2048-char schemes read), `NppPerformancePreferencePage` (`8872-9106`: the enable gate's six dependents + two captions' ink pair, the 2047 cap, the `EN_KILLFOCUS` default rewrite, the always-shown suppress-2GB box — `archType()` is arm64), `NppMiscPreferencePage` (`9121-9543`: the File-Auto-Detection combo + the cd-bit recomputation shared by the checkbox and combo branches, the systray/rendering/auto-updater rows, the nine checkboxes, the two extension edits with the `GetDlgItemText`-capped reads, the hidden updater row behind `_doesExistUpdater`), routed at list rows 15/18/20/21/23; `NppPrefCtrlFillFindFieldGroup` joined the id table.
- **QA hook `NPP_QA_PHASE58=searching|searchfill|multiinst|multiinstfmt|cloud|linkoff|perf|perfoff|misc|miscmru|linkscan`** + `qa/phase58/{shoot.sh,shootref.sh,wclick58.py,parity.py}` — eleven port captures; the last mode drives the *engine* on the live view (seed `read https://www.example.com/now and svn://host/trunk too`, run `addHotSpot`, read `SCI_INDICATORALLONFOR` back: bit 8 set at the https and custom-scheme spans, clear at the plain span, clear under `urlDisable`, set again after restoring).

**Lessons this phase:**

1. **`SCI_INDICATORALLONFOR` consults the *start* position** — a whole-document probe that starts inside a cleared span reports 0 even when the document is full of hotspots. The QA mode probes from inside each span it asks about; the first version's `all=0` looked like a broken engine for exactly this reason.
2. **The reference's `Date(const char*)` has no `stoi` catch** (`Parameters.cpp:9275-9305`): an 8-character non-numeric `nextUpdateDate` throws out of the ctor and terminates the process — on Windows too. The port keeps it verbatim (the reader only ever feeds it attribute text, and the UI never writes a bad date), and the suite tests the *length* and *range* fall-throughs instead of the throw.
3. **`isUrlSchemeSupported`'s `i == 0` guard is dead code** — the `while (*p == ' ') p++;` tail already consumed every space before the next round, so an empty token can never be observed. A scheme listed behind a double space still matches. The first suite expectation encoded the intuitive (wrong) reading; the reference's own token walk was the tie-breaker.
4. **Two spellings of the same warning are a real distinction.** The Cloud page's init writes `Invalid path` (no period) and its EN_CHANGE writes `Invalid path.` (with one). The port keeps both strings exactly — normalizing them would be a visible difference.
5. **The reference's config values *are* the factory defaults for all five pages** (`URL=2` = `urlUnderLineFg`, `multiInst setting=0` = `monoInst`, `autoUpdateMode=1` = `autoupdate_on_startup`), so the parity captures needed no model nudging — unlike Phases 56/57 where the reference's live config had drifted from factory.
6. **The Preferences category-row formula in the Phase-57 log was written off by two rows.** The true geometry (measured from the captures themselves): row *n*'s centre is at screen y = **173.25 + 13n** with the dialog at 858,121. The p57 shootref calls passed correct values; the log's formula did not. `qa/phase58/shootref.sh` now documents the corrected formula *and* the menu trick: under CrossOver a click-release on the in-window menu bar leaves **no sticky menu**, so opening Preferences needs press-and-drag — DOWN on Settings (1141,72), MOVE to Preferences… (1181,92), UP there.
7. **Driving the reference can dirty its document, and the phase-end invariant catches it.** Two stray key events landed in the editor during menu attempts; `wclick58.py undo` (Ctrl+Z ×10) restored `new 1` to the clean state, and the title check is now part of the reference-driving ritual.
8. **Reference quirks kept verbatim:** the caret checkbox's *unchecked* fall-through (the box clears both the control and the model when the fill check goes off); the Searching edits' ladder where empty → default *rewrites the edit* (re-entering EN_CHANGE), `fillFindWhat` clamps `>= 16384` to 16383 and 0 to 1 *in that order*; the BTTF preview re-formats on every keystroke (EN_CHANGE, not EN_KILLFOCUS); the `Invalid path` two-spelling pair; the cloud path edit's MAX_PATH read and the schemes edit's 2048 read; the Performance size edit's 2047 cap + EN_KILLFOCUS writing the stored value back; the suppress-2GB box riding only `archType` (never the enable gate); the MISC auto-detect cd-bit recomputation (`cdEnabled4AllFiles | cdAutoUpdate | cdGo2end` arithmetic shared by the checkbox and combo branches); the `*KeepState` eight boxes off at factory.

**Verification:**

- Build: **zero errors / zero warnings**.
- Console: `NppCore self-test: ALL 100 ✅` (**27 new Phase-58 checks**, baseline 73→100 — the scanner's segment walks (plain URL, trailing `.`/`!`, hostless `mailto:`, custom schemes, quoted query values, apostrophe enclosure), the `nppInternetCrackUrlApprox` decision table (empty host, `//:80`, colon-without-digits, numeric/non-numeric port, userinfo), the scheme-list token walk (the dead-guard proof), and the `Date` round-trips (YYYYMMDD, short string → `now()`, month-13 → `now()`, ordering, equality)) · `NppBuffer 159 ✅` · `NppEditorView ALL 2737 ✅` — stable across re-runs.
- Engine smoke (the `linkscan` mode, live view): `url=256 skip=0 svn=256 off=0 back=256` — URL_INDIC (bit 8) painted on the https and factory-custom `svn://` spans, absent on the plain span, cleared by `urlDisable`, restored after.
- Screenshots: `qa/phase58/01..11-*.png` (the port) + `qa/phase58/ref/1..5-*.png` (the live reference, driven to the same five pages). `parity.py`: **100 checks, all green** — the page fill on both sides of all five pages; every vertical border of the reference present in the port at the same x (±3 px @2x) with the same DLU top/bottom (±1.5); **40 checkbox + radio glyph states identical to the reference's own capture**; the uriSchemes edit's sunken frame proven as the documented reference-only Tier-2 case (its two edges asserted at the edit's rc x); the gated states proven as ink/diff on the port's own captures — searchfill's four-control gate + tip ink + caret clear, multiinstfmt's EN_CHANGE preview rewrite (176 → 46 inked columns) with the example pair untouched, linkoff's three dependents + caption ink, perfoff's six dependents + two captions + the suppress-2GB box *staying* live + the tip *keeping* the link colour, miscmru's single glyph; and the MISC updater row asserted in both directions (the reference draws the caption, the port hides the row — Tier-4).
- Disk: the port's `session.xml` stays **`51c0621cf189fb0eba41dc4658938fa9`** — every QA instance is SIGKILLed, so no chapter leaked. Reference repo: `git status --porcelain` **clean**; the running Windows reference stayed document-clean (two stray keystrokes were undone; its Preferences closed via its Close button).

**Decisions locked:** NO localization lands in this phase — the page captions + the General page's pack list are **Phase 61** (the renumber note at the top of this entry); the `InternetCrackUrl` gate becomes the hand-rolled `nppInternetCrackUrlApprox` **accepting unknown custom schemes** (that is what makes `uriCustomizedSchemes` work at all — the real API would reject them); the double-click hop is **NSWorkspace `openURL`** with the UNC/server-white-list gate Tier-4-dropped; the cloud path edit's `ExpandEnvironmentStrings` is a **pass-through** (no `%VAR%` convention on macOS — the existing `nppExpandEnvironmentStringsW` stays reserved for the Default-Directory field, whose Windows semantics it already mirrors); the systray combo, the rendering-mode combo and the auto-updater row are **Tier-4 inert/hidden** (they round-trip config.xml; only the updater row is hidden, via `_doesExistUpdater = false`); the TaskList/MRU fields + chapters port **now** while the `Ctrl+Tab` switcher *dialog* itself stays a later phase (its `_linkTriggered = true` tail is already in place); the Performance page's `deactivateWordWrap` rides the new `NppNotepadPlusHost` virtual with a default no-op so the buffer self-test's recording host stays untouched; and the `tbAdd`/`[Administrator]` title tails stay inert until the CLI phase (69).

**Known gaps (by design):** the `Ctrl+Tab` switcher dialog (the fields, chapters and the MRU flag are live today — the window lands with the multi-instance/switcher phase); the cloud *settings folder* behaviour (the choice file + the restart warnings are live; moving the settings tree itself is a Tier-4 macOS drop — the port keeps its settings folder fixed); the systray/rendering/auto-updater *effects* (Tier-4 — the values round-trip config.xml); the URL double-click's UNC/server-white-list gate (Tier-4); the page captions' localization (Phase 61); and the uriSchemes edit's sunken Win32 frame + classic scrollbar (Tier-2 — the port's `NSScrollView` bezel, asserted by the parity harness as the reference-only-lines case).

## Phase 59 — Print engine (`Printer.cpp` → `NSPrintOperation`) + `filePrint:` + the `$(VAR)` expansion engine ✅ (2026-12-04)

> **Scope note (the old slot vs. the current reference):** the Phase-59 slot was sketched as "Print + Export (PDF/HTML/RTF/SDC)". The live reference (v8.9.9.1+18) has **no export commands at all** — the Export family was removed in NPP 8.x (verified against the running reference's File menu during this phase's recon). This phase therefore ports the *print engine* 1:1, and "PDF" on macOS is the print panel's native PDF popup (Tier-1 AppKit, job title = the document path). Nothing was invented for the removed commands.

**Reference files ported:** `ScintillaComponent/Printer.h` (the `Printer` class + `NPP_RangeToFormat`) + `Printer.cpp:1-523` (`replaceStr` `24-30`, `init` `32-67`, `doPrint` `69-521`: the `PrintSettings` read `:73`, the dpi/phys-margin/user-margin block `:83-123`, the `DPtoLP` page rect `:125-129`, the header/footer `CreateFont` + `GetTextMetrics` pair `:133-170`, `printMarge` `:173-175`, `StartDoc`/`lpszDocName` + the `PrintError` box `:177-193`, the selection clamp `:196-217`, the `NPP_RangeToFormat` fill `:220-234`, the date variables + `expandNppEnvironmentStrs` band pipeline `:236-323` into the 256-wide `headerL/M/R` buffers, the margin hide `:326-328`, `SCI_SETPRINTCOLOURMODE` once `:333`, the page loop `:334-505` (the `$(CURRENT_PRINTING_PAGE)` `wsprintf` `:342-343`, the header band `:349-409` — `rcw`/`TA_BOTTOM`/`ETO_OPAQUE`+`ETO_CLIPPED`/the `rc.top − hl/4` rule, the `chrg` fill + FF scan + `SCI_FORMATRANGE` `:412-430`, the FF jump `:432-435`, the footer band `:439-496` — `TA_TOP`, the `rc.bottom + fl/4` rule, the `PD_PAGENUMS` break `:503-504`), the margin restore + `SCI_FORMATRANGE, FALSE, 0` reset `:507-511`, the `DeleteObject`/`EndDoc`/`DeleteDC` tail `:513-518`, the `pageNum - 1` return `:520`); `Notepad_plus.cpp:2576-2585` (`filePrint(bool showDialog)` — the current signature, the `SCI_GETSELECTIONSTART/END` pair, the `_nativeLangSpeaker.isRTL()` argument); `NppCommands.cpp:465-470` (the `IDM_FILE_PRINT`/`IDM_FILE_PRINTNOW` pair); `RunDlg.cpp:99-122` (`whichVar`) + `:124-190` (`expandNppEnvironmentStrs`) + `RunDlg.h:24-38` (the eleven names + `CURRENTWORD_MAXLENGTH`); the `RUNCOMMAND_USER` handlers `NppBigSwitch.cpp:1071-1240` (the `Path*` family + the `wParam != 0` too-small-buffer gate, `CURRENT_WORD`/`CURRENT_LINESTR` over the 2048 buffer, the `CURRENT_LINE`/`CURRENT_COLUMN` numeric returns, the `GetModuleFileName` pair); `localization.cpp:1493-1521` (the `messageBox` empty-title → `"Error"` fallback the `PrintError` box rides).

**Goal:** File ▸ Print… (⌘P — the accelerator the port already carries) and the dialog-less `IDM_FILE_PRINTNOW` (`VK_NULL` in the current reference — command-only, no accelerator) print the document with the reference's exact page geometry: the mm margins, the header/footer bands with their variable pipeline, the form-feed page breaks, the selection print, the page-range cut, and the `pageNum - 1` answer. **Hard printer-safety rule for the whole phase:** the user's default printer is a real Brother device, so *nothing* — on the port or on the reference — may trigger a silent print; all QA renders into `CGBitmapContext`/`CGPDFContext`.

**What was built:**

- **The `$(INTERNAL_VAR)` engine (`NppCore/include/NppInternalVars.h` + `src/NppInternalVars.cpp`, 93 + 147 lines)** — `whichVar` (the eleven names, `lstrcmp` → `wcscmp`, both case-sensitive) and `expandNppEnvironmentStrs` verbatim including the passthrough quirks: an unrecognized name or an unclosed `$(` rewinds `i` to the `$` and copies that one character, so the outer `++i` rescans the token literally and `$(FOO)` survives unchanged; the MAX_PATH-259 name window; the destination cap at `strDestLen - 1`. The `HWND` becomes the `npp::NppVarProvider` seam (`valueFor` = the `wParam = lParam = 0` messages, `stringFor` = the buffer-filling ones, too-small buffer leaves the destination untouched exactly like the handlers' FALSE branch). The engine lives in `NppCore` because its two users — the print bands today, the Run dialog in Phase 60 — are both App-side.
- **The print engine (`Sources/App/NppPrinter.{h,mm}`, 150 + ~800 lines)** — the `PD_*` flag model with the reference's verbatim `wingdlgs.h` values; `init` verbatim (the `PD_USEDEVMODECOPIES|PD_ALLPAGES|PD_RETURNDC` base, `nMaxPage = 0xffff`, the `PD_SELECTION`/`PD_NOSELECTION` pick from the selection, the `PD_RETURNDEFAULT` shortcut); `NppComputePrintFrame` — the pure `:75-234` arithmetic at the Tier-2 device model (dpi 72, `DPtoLP` identity, phys margins 0, `MulDiv(mm*100,72,2540)` mm→pt, the reference's own `rc.right = pageW − margins.right − physMargins.left` formula kept verbatim, `printMarge` = the **footer** pitch + pitch/2, the band insets of `:262`/`:295`); the two-pass `doPrint` — pass 1 is the reference's dead `doPrint(false)` branch made real (`SCI_FORMATRANGEFULL` draw = 0 into a scratch 1×1 context, recording every page's `chrg`), pass 2 renders through `NSPrintOperation` + a flipped `NppPrintPageView` (`knowsPageRange:` = the PrintDlg-result seam + the measurement loop, `drawRect:` = the `StartPage`..`EndPage` body); the band renderer (the `replaceStr` **first-occurrence** quirk, the per-page `$(CURRENT_PRINTING_PAGE)`, `ETO_OPAQUE` = white-fill `rcw` then unclipped ink, `ETO_CLIPPED` = clip, `TA_BOTTOM` baseline = y − descent, `TA_TOP` = y + ascent, the 1 pt rule at `y + 0.5`); the FF page break verbatim (`cpMax = ff − 1`, `ff == 0 → cpMax = 0`, the `lengthPrinted <= ff → ff + 1` jump); the `PD_PAGENUMS` break after `++pageNum`; the selection clamp swap + `PD_RETURNDEFAULT` gate; the margin hide/restore pair; `SCI_SETPRINTCOLOURMODE` once; the `SCI_FORMATRANGEFULL, 0, 0` reset; the `pageNum - 1` return; the `StartDoc`-failure box through `messageBoxOk:title:` with the speaker's `"Error"` title; and the `NppEditorVarProvider` (the `RUNCOMMAND_USER` handlers over the live view — the `Path*` family on `/` paths, the bundle executable for the `NPP_DIRECTORY` pair, `getSelectedTextToNSString:`, `getLine:`, the too-small-buffer FALSE semantics).
- **The `PrintDlg` seam (Tier-4)** — `NSPrintOperation` drives the `NSPrintPanel` (fresh panel = the Copies field + page-range radio, the `PD_USEDEVMODECOPIES`/`PD_PAGENUMS` carriers); the reference's Selection radio becomes a panel **accessory checkbox** (`NSPrintPanelAccessorizing`, enabled only when `PD_SELECTION` was set — the `:59`/`:202` pair); `PD_RETURNDEFAULT` = `showsPrintPanel = NO` + the shared `NSPrintInfo`; a cancelled panel answers 0 exactly like `PrintDlg` returning 0; `jobTitle` = `lpszDocName` (the full path, empty for unsaved — quirk verbatim); the page number rides `NSPrintOperation.currentPage`.
- **`filePrint:` (`NppCommandDispatcher.mm`)** — `Notepad_plus.cpp:2576-2585` verbatim (the selection pair, `init`, `doPrint`), wired to `IDM_FILE_PRINT` (dialog) and `IDM_FILE_PRINTNOW` (no dialog — and since the default printer here is a real device, the *suite and QA never invoke it*: the engine was exercised through the measurement/QA seams only); `isRTL = NO` with the Phase-61 Tier-4 comment.
- **QA-only offscreen renderers** — `renderPDFToPath:pageSize:` (one `CGPDFContextBeginPage` per measured page) and `renderPNGsToDir:pageSize:` (`page-NNN.png` via ImageIO), plus `measurePagesInto:` — the same layout, bands and `FORMATRANGE` calls as the real render pass, into caller-owned contexts. **They never build an `NSPrintOperation`.** Hook `NPP_QA_PHASE59=bands|ff|sel` + `NPP_QA_PHASE59_OUT=<dir>`; scripts `qa/phase59/{shoot.sh,parity.py,README.md,wref.py}` (the README documents the reference-capture Tier-skip: no Ghostscript to rasterize the reference's PostScript, and driving the wine print path is exactly the spool-job hazard the phase forbids — the geometry is pinned numerically instead).

**Lessons this phase:**

1. **`FORMATRANGE` is line-based.** A form feed in the *middle* of a document line never splits a page — `linePrintStart`/`linePrintMax` are computed from whole lines, so the line containing the FF is formatted past it and the loop never sees a stop. The reference behaves identically; the FF break only fires when the FF starts a line (the documented Windows usage). The first fixture encoded the intuitive (wrong) reading; the vendored `EditView.cxx:2777-2780` was the tie-breaker.
2. **A zero page size silently produces zero pages.** `measurePagesInto:`/the QA seam skip the print operation, so there is no `NSPrintInfo` to learn the paper from — `NSSizeZero` gives `rc.right < rc.left` and `rc.bottom < rc.top`, and `FORMATRANGE` formats nothing and answers `cpMin`, which looks like a broken engine. `NppPrinter -init` now defaults to US Letter (the real flows overwrite it from `NSPrintInfo`/`pageSize:`).
3. **`CGBitmapContext` user space is y-up** — a probe (band at user y∈[0,50) → PNG bottom rows) proved the flip the QA renderers apply (`translate(0,h)` + `scale(1,−1)`) is required, while the flipped `NppPrintPageView` gives the GDI top-down space natively. The band renderer runs in that same y-down space with the text matrix (1,−1) — the vendored `SurfaceImpl` convention.
4. **The SDK surface of `NSPrintOperation` is smaller than the docs suggest** — this SDK has no `runModalForWindow:`, no `canSpawnViews`, no `accessoryViewController`, no `NSPageInfo`: the real calls are `runOperation`, `printPanel` + `addAccessoryController:` (with `NSPrintPanelAccessorizing` on the accessory), and `currentPage`. The vendored `Sci_RangeToFormatFull` also has **no** `scintillaID` field (that is newer Scintilla), so the `hdc`/`hdcTarget` = `CGContextRef` pair goes straight through `Editor::CreateDrawingSurface` → `SurfaceImpl::Init(SurfaceID)`.
5. **Recon on the live reference is only safe behind a frontmost guard.** An early blind click landed in the user's browser; `qa/phase59/wref.py` now wraps every interaction in `guard()` (frontmost verification), and the recon session's stray spool job (`Brother_MFC-L2740DW_series-9`) was cancelled and `lpstat` verified empty before the phase's work began. The reference stayed document-clean.

**Verification:**

- Build: **zero errors / zero warnings**.
- Console: `NppCore self-test: ALL 113 ✅` (**13 new Phase-59 checks**, baseline 100→113 — `whichVar` case-sensitivity + the id table, the numeric pair through `valueFor`, the untouched-buffer → empty expansion, the `$(FOO)`/`$(BAR` passthroughs, the MAX_PATH name window, the destination cap) · `NppBuffer 159 ✅` · `NppEditorView ALL 2759 ✅` (**22 new** — the `replaceStr` first-occurrence pair, the Arial→Helvetica metric pair + bold/size growth, the frame arithmetic (28 pt from 10 mm, `printMarge`, the band insets, `rcPage` = page − 1), the FF two-page split with `cpMax = ff − 1`/resume at `ff + 1`, the `startPos > endPos` swap, the `PD_RETURNDEFAULT` whole-document gate, the empty document = 0 pages, and the `CGPDFContext` round trip re-opened with `CGPDFDocument` (page count + media box)) — stable across re-runs.
- QA (`qa/phase59`, all offscreen): `bands` — measure/pdf/png agree at 4 pages, the header rule found on the pixels at y = 52.2 (= `rc.top − hl/4`), the footer rule at 740.8 (= `rc.bottom + fl/4`), the three header fields + the footer-right page number carry ink, the margin strips stay white, and the page number **differs** between pages 1 and 2; `ff` — 2 pages, `p1 = [0,10]`, `p2 = [12,25]` (FF at 11); `sel` — `startPos 20 > endPos 5` → range `[5,20]`. `parity.py`: all green on all three modes.
- Disk: the port's `session.xml` stays **`51c0621cf189fb0eba41dc4658938fa9`** — every QA instance is SIGKILLed. Reference repo: `git status --porcelain` **clean**; **no job was ever sent to the printer from either application** (the hard safety rule; `lpstat -o` empty at phase end).

**Decisions locked:** the Export family is **out of scope forever** (it does not exist in the current reference — inventing it would break 1:1); PDF is the print panel's native PDF popup (Tier-1) with the document path as job title; the Selection radio becomes a **panel accessory checkbox** (Tier-4 — the native panel has no such radio, the same seam Word/Pages use); Arial → **Helvetica** (Tier-2 metric twin, the empty-name default kept); the device model is the fixed **72 dpi / DPtoLP-identity / zero-phys-margin** mapping (Tier-2 — CUPS clips); RTL printing is inert until **Phase 61** (the port's speaker always answers false, like the reference's English speaker); the QA renderers are the **only** print path the suite may run (the real `NSPrintOperation` path is verified by construction + the shared engine seams, never against the device, per the safety rule); and the reference "Print to file" pixel comparison is a **documented Tier-skip** (no Ghostscript; spool hazard) — `qa/phase59/README.md` carries the rationale.

**Known gaps (by design):** the RTL print mirroring (Phase 61); the `isRTL` band mirroring stays inert; the `PD_USEDEVMODECOPIES` copies field rides the native panel's own Copies control (behaviour-equivalent, chrome Tier-1); the physical unprintable margins are 0 on the port (CUPS clips — a device that cannot print to the very edge simply clips, the reference's phys-margin shrink is Tier-2-dropped); and the removed Export commands (nothing to port).

## Phase 60 — Run dialog (`RunDlg` → `NppRunDialog`) + `Command::run`/`extractArgs` + the Run menu's dynamic region ✅ (2026-12-05)

**Reference files ported:** `WinControls/StaticDialog/RunDlg/RunDlg.h` (the `Command` class + `RunDlg`, the eleven `$(VAR)` names + `CURRENTWORD_MAXLENGTH` — the names/`whichVar`/`expandNppEnvironmentStrs` engine itself landed with Phase 59 as `NppInternalVars`); `RunDlg.cpp:46-93` (`Command::extractArgs` — the first-space-outside-quotes loop, the `min(cmd2ExecLen, argsLen) − 1` truncation window, the quote toggle that *keeps* the quotes in the command part, the args copy at `i <= len2` that copies the NUL one past the window, the trailing-space trim `l -= 2` walk); `:202-205` (`run(hWnd)` → `run(hWnd, L".")`); `:207-266` (`run(hWnd, cwd)` — the buffer ladder `cmdPure/cmdIntermediate/cmd2Exec` 3× MAX_PATH + `args` MAX_PATH → `argsIntermediate` 512 → `args2Exec` 536, the `extractArgs` pair, the `ExpandEnvironmentStrings` pair (0 → keep the original, `>= len` → truncate at `len − 1`), the `expandNppEnvironmentStrs` triple over the cwd too, `ShellExecute(hWnd, L"open", …, SW_SHOW)` `:238`, the `<= 32` gate + the error box: `GetLastErrorAsString` + "An attempt was made to execute the below command." + the dashed rule + `Command:`/`Arguments:`/`Error Code:` + the rule again, title `ShellExecute - ERROR`, `MB_ICONINFORMATION`); `:264-309` (`insertVariable` — `GetDlgItemText(MAX_PATH)` then the `$(NAME)` insert); `:390-392` (`IDCANCEL` — close only); `:394-411` (`IDOK` — `run(_hParent)`, `> 32` → `addTextToCombo` + close, else `removeTextFromCombo` + stay open); `:413-457` (`IDC_BUTTON_SAVE` — `UserCommand uc(Shortcut(), cmd, cmdID)` + `uc.doDialog()` (the shortcut-name dialog), and on OK: the `nbTopLevelItem == 0` → `InsertMenu(posBase − 1, (UINT)-1)` head separator, `push_back`, `InsertMenu(posBase + nbTopLevelItem, …)`); `:459-480` (`IDC_BUTTON_FILE_BROWSER` — `CustomFileDialog` with the "Executable File" `.exe .com .cmd .bat` + "All Files" filters, the picked path quoted when it contains spaces, then `addTextToCombo`); `:482-496` (`IDC_BUTTON_VARIABLES` — `LoadMenu`/`GetSubMenu`/`TrackPopupMenu(TPM_LEFTALIGN, rcButton.right, rcButton.top)` + the `PostMessage(WM_NULL)` tail); `:506-512`/`:514-521` (`addTextToCombo`/`removeTextFromCombo` — `CB_FINDSTRINGEXACT`/`CB_ADDSTRING`/`CB_SETCURSEL`/`CB_DELETESTRING`, the combo *is* the history — the current reference has no `RunHistory`); `RunDlg.rc:27-39` (`IDD_RUN_DLG` 402×80: the `BS_CENTER` groupbox "The &Program to Run", the `CBS_DROPDOWN|CBS_AUTOHSCROLL|CBS_SORT` combo, `...`/`&+`, `&Run` (DEFPUSHBUTTON)/`&Save...`/`&Cancel`) + `:41-57` (`IDR_RUN_DLG_MENU_VARIABLES` — the eleven `NAME\tdescription` rows); `Notepad_plus.cpp:2953-2961` (`IDM_EXECUTE` — `doDialog(isRTL)` + the first-time `changeDlgLang("Run")`); `:564-570` (`runPosBase = 4`, the `nbRunTopLevelItem >= 1` → `InsertMenu(hRunMenu, runPosBase − 1, MF_BYPOSITION, (UINT)-1, 0)` region head, `attach(hRunMenu, runPosBase, IDM_SETTING_SHORTCUT_MAPPER_RUN, L"Modify Shortcut/Delete Command...")`); `Parameters.cpp:951-1040` (`DynamicMenu::attach`/`destroy`/`createMenu` — the folder runs, the no-two-separators-in-a-row rule, the `nb > 0` tail separator + the `MF_BYCOMMAND` insert of `_lastCmd` that **fails** in the Run menu (the id lives in the Settings menu, not here) so the menu ends with a bare separator); `NppCommands.cpp:4335`/`:4393-4403` (the `WM_COMMAND` shortcut branch — `ID_USER_CMD + i` → `getUserCommandList()[i]` → `Command(ucmd.getCmd()).run(hwnd)`); `resource.h:445`/`:454` (`ID_USER_CMD` 21000, `ID_USER_CMD_LIMIT` 21499); `Parameters.cpp:4196-4198` + `:5067` (the `shortcuts.xml` `<Command>` read — `cmdID = ID_USER_CMD + size` + `_runMenuItems.emplace_back` — and the `insertUserCmd` write-back).

**Goal:** Run… (F5) opens the dialog exactly as the reference draws it; Run launches through the reference's exact split/expand/exec/error pipeline; Save… names the command and appends it to the Run menu's dynamic region (persisted in `shortcuts.xml`); a Run-menu row launches the same pipeline through the `WM_COMMAND` branch; every failure answers with the reference's own `ShellExecute - ERROR` text.

**What was built:**

- **The pure pipeline (`NppCore/include/NppRunCommand.h` + `src/NppRunCommand.cpp`, 139 + 271 lines)** — `extractArgs` verbatim with all four quirks (the truncation window, the kept quotes, the `i <= len2` one-past copy, the trailing-space walk); the `SE_ERR_*` code model (`<= 32` = failure, the eleven codes the reference can answer) + `shellExecuteErrorText` (the Tier-2 `FormatMessage` replacement — the *live reference's own answers* encoded verbatim: empty command → 11 "Bad format.", unresolvable command → 31 "General failure.", captured from the running Windows build); `commandLineToArgv` (the `CommandLineToArgvW` equivalent the launch needs — quotes, doubled quotes, backslash runs); `expandEnvironmentStrings` (the `ExpandEnvironmentStrings` buffer contract: 0 = failure, `>= destLen` = truncated answer); the two `Command::run` overloads with the buffer ladder verbatim. The pipeline lives in `NppCore` behind two seams — the Phase-59 `npp::NppVarProvider` and the new `npp::NppShellProvider` (`launch` answers in the `SE_ERR_*` model, `> 32` = success) — so the suite pins the split, the argv, the expansions and the error texts **without ever launching a process**.
- **`NppMacShellProvider` (`Sources/App/NppMacShellProvider.{h,mm}`, 54 + 199)** — the Tier-2 `ShellExecute("open")` device model: command + argv → `NSTask` (the command resolved through `$PATH`, detached, stdio to `/dev/null`); no args + an existing file/directory/URL → `NSWorkspace openURL` (the "open" verb's association side); neither → 31 `SE_ERR_NOASSOC` — the reference's own "General failure." answer for an unresolvable command; a launch exception → 31. Nothing is ever run through a shell.
- **`NppEditorVarProvider` (`Sources/App/NppEditorVarProvider.{h,mm}`, 50 + 149)** — the `$(VAR)` provider extracted out of `NppPrinter.mm`'s anonymous namespace into a shared `npp::` class; three users now (the printer bands, the Run dialog, the Run-menu commands).
- **`NppRunDialog` (`Sources/App/NppRunDialog.{h,mm}`, 108 + 410)** — `IDD_RUN_DLG` at one `kDLU` 1.5 factor (603×120 client, the rc's five controls at their exact rects); the combo sorted like `CBS_SORT` with the rc's list ops mapped 1:1 (`CB_FINDSTRINGEXACT` → `indexOfItemWithObjectValue:`, `CB_ADDSTRING`/`CB_SETCURSEL`/`CB_DELETESTRING` → the row ops — session-only history, verbatim: the current reference never persists it); "..." → `NSOpenPanel` with the rc's filter set (Tier-1, the picked path quoted when it has spaces); "+" → the eleven-row Variables popup anchored at the button's **top-right** corner (`TrackPopupMenu(TPM_LEFTALIGN, rcButton.right, rcButton.top)` — AppKit anchors the first item's *text* at the point, so the corner gains the Win32 gutter 11.5 pt back, pixel-verified); Run/Save/Cancel with the `DEFPUSHBUTTON`/`IDCANCEL` key equivalents; `insertVariable` at the caret with the MAX_PATH-259 cap; `IDOK` → `Command::run` → `addTextToCombo` on success / `removeTextFromCombo` + stay open on failure; Save… → the existing `NppShortcutDialog` (the reference's `UserCommand::doDialog` *is* the shortcut-name dialog) + the model push + the menu-region grow; the failure box through `messageBoxOk:title:` with title `ShellExecute - ERROR`.
- **The dispatcher wiring (`NppCommandDispatcher.{h,mm}`)** — the `IDM_EXECUTE` case (create-on-first-use dialog, the F5 accelerator the menu already carried; the first-time `changeDlgLang` is Tier-4 inert until Phase 61); the `NppCommandDispatcher (Run)` category (`runCommandText:` + `addUserCommandFromText:`); `_rebuildRunMenuDynamicRegion:` — the Macro menu's pattern with `runPosBase = 4`: the three rc rows stay, the `posBase − 1` head separator, `createMenu`'s folder runs + no-double-separator rule + tail separator, and the **failed** `MF_BYCOMMAND` insert kept verbatim (the port's tail insert always fails too, so the menu ends with the bare separator — like the reference); the `menuNeedsUpdate:` hook on the Run menu; the `ID_USER_CMD..ID_USER_CMD_LIMIT` branch → `getUserCommandList()[i]` → `runCommandText:` (behind the same `shortcutsXmlIntegrityOk` gate the Macro rows ride).
- **Suite** — `_runPhase60SelfTests:` (39 checks: create-on-first-use, the 603×120 geometry, the five buttons, the eleven-row popup, `insertVariable` + the 259 cap, the sorted combo + exact-match find, Run success/failure through the `messageBoxOkNoticeHandler` seam, Save… through the `shortcutPopupHandler` seam, the menu-region layout + the end-to-end row run) + 30 new `NppCore` checks (the `extractArgs` quirk table, the error-text table, the `CommandLineToArgvW` vectors, the `ExpandEnvironmentStrings` contract, `Command::run` through fake seams, the MAX_PATH 259 cut).
- **QA** — `NPP_QA_PHASE60=dlg|typed|var|menu|err` (+ the `NPP_QA_P60_ANCHOR=1` CGWindowList probe that pinned the popup-anchor model); scripts `qa/phase60/{shoot.sh,parity.py,README.md,wref.py}` + the live reference captures (`ref-*.png`).

**Lessons this phase:**

1. **`popUpMenuPositioningItem:atLocation:inView:nil` anchors the first item's TEXT at the point, not the menu frame's edge** — pixel + `CGWindowList` probe verified (the panel's frame sat 67 pt left of the point, its text column exactly on it). `TPM_LEFTALIGN` at the button edge therefore maps by gaining the *reference's* gutter (11.5 pt) back. And `popUpContextMenu:withEvent:forView:` with a synthesized event ignores the synthesized location (the menu landed at the window's top-left) — it is not the TrackPopupMenu mapping.
2. **A wrong menu layout must fail as a check, never as a raise.** The suite's section-8 out-of-range `itemAtIndex:` raised an ObjC range exception that AppKit swallowed at the dispatch-block edge — the whole suite block exited silently (no crash, no report, all threads idle). Bounds-safe reads + a nil-tolerant `check` restored the report. That silent-abort signature (log stops mid-suite, `sample` shows everything idle, no `objc_exception_throw` hit) is now a known one.
3. **wine menus must be driven with `press` *and* `release`** (a bare `press` traps the mouse inside the tracking loop — one stray release landed near the user's Terminal), and combo text must be typed as key-code taps (`wref.py type_keys`), not `unicode` payloads — wine's combo edit control ignores the latter.
4. **The reference's `extractArgs` copies args with `i <= len2`** — one character past the truncation window (reading the NUL itself). Harmless on Windows (the NUL lands at `args[len2]`, inside the caller's zeroed buffer); the port keeps the shape verbatim with the same bound.
5. **The DLU y-factor drift is visible on this dialog**: the live reference measures 603×158 window / 603×124 client (factor ≈ 1.55 vertically), the port keeps the one 1.5 factor on both axes (603×120 client) — the documented drift all dialogs share, pinned at 2 pt on the x edges by `parity.py`.

**Verification:**

- Build: **zero errors / zero warnings**.
- Console: `NppCore self-test: ALL 143 ✅` (**30 new Phase-60 checks**, baseline 113→143) · `NppBuffer 159 ✅` · `NppEditorView ALL 2798 ✅` (**39 new**) — stable across re-runs.
- QA (`qa/phase60`): `parity.py` all green — the six rc rectangles at `×1.5`, the log↔pixels agreement (the default Run button's blue ring spans the logged rect, the Save/Cancel labels centred), the five x edges within the 2 pt border-inset drift of the live reference (group `11.0..592.5`, combo `21.0..527.5`, buttons `187/259.5`, `267/339.5`, `346/418.5`), the eleven-row Variables popup anchored at the + button's top-right (text column 592.5 ≈ 582 + 11.5, first row at the button's top edge), the Run menu's `9 = 3 rc + separator + 4 rows + separator` with three separators and the bare tail, and the `ShellExecute - ERROR` box as its own narrower window.
- Disk: the port's `session.xml` sits at **`bdf977cddd445a9f3af90301c606c847`** and is **stable across consecutive suite runs** (mtime untouched by the runs — every QA/suite instance is SIGKILLed). The md5 differs from the Phase-59 baseline (`51c0621…`): during this phase's *debugging*, two silently-aborted suite runs (the section-8 range exception, lesson 2) plus one overlapping debug instance left the mid-state session on disk — the write happened while the suite block exited before its state restores. The finished build never rewrites it (verified twice through the snapshot-timer window; no new `backup/` entries). Reference repo: `git status --porcelain` **clean**; the reference's `change.log` still carries its pre-existing `*` dirty flag (untouched, never saved).

**Decisions locked:** the combo history is **session-only** (the current reference has no `RunHistory` — `CB_ADDSTRING`/`CB_DELETESTRING` *are* the whole history, nothing persists); the `ShellExecute("open")` device model is **NSTask argv + `$PATH` + `NSWorkspace` associations** (Tier-2) answering in the `SE_ERR_*` model; the error texts are the **live reference's `FormatMessage` answers encoded verbatim** (no message-file dependency — "Bad format."/"General failure."); Save… reuses **`NppShortcutDialog`** (the reference's `UserCommand::doDialog` is the same dialog); the Run menu mirrors the Macro menu's rebuild pattern with `runPosBase = 4` and the failed tail insert kept verbatim; the `NppShellProvider` seam keeps the suite process-free (the real provider is exercised by the QA modes only); `NppEditorVarProvider` is the shared provider (extracted, not copied).

**Known gaps (by design):** the Run dialog's localization component (`changeDlgLang("Run")` — Phase 61); the plugin notifications around user commands (Phases 62-67); the NSAlert chrome of the `ShellExecute - ERROR` box vs the reference's 300×182 `MessageBox` (Tier-1, the text is verbatim); `NppDarkMode::darkMessageBoxW` (Tier-4 — the port follows the system appearance); the `...` browser's `.exe/.com/.cmd/.bat` filter keeps its Windows extension set plus the macOS executable UTTypes (Tier-2 — those extensions are what the reference filters).

---

## Phase 61 — Localization engine (`NativeLangSpeaker` → `NppLocalization`) + native-English resource parity ✅ (2026-12-05)

**Scope:** the whole localization engine — `localization.h/.cpp`'s `MenuPosition` + `NativeLangSpeaker` (every getter, the `english.xml` boot quirk, the RTL flags, the `messageBox` resolution) ported verbatim over the port's `NppXml`; `LocalizationSwitcher` + the `nativeLang.xml` boot chapter in `NppParameters`; the Preferences ▸ General combo's pack list + the live `switchToLang` reload; and the hooks the earlier phases left inert for it — the Run dialog's first-create `changeDlgLang("Run")`, `doSaveOrNot`'s strings, the two `ShortcutsXml*` security boxes, the `nppLocalizedStr` seam, `updateCommandShortcuts`' two speaker names, and the recent-file list's `setLangEncoding`. `english.xml` ships in the bundle's `Resources/localization/` — the reference's shipped-English state.

**Why the engine lives in NppCore:** every getter is pure string/XML work over the loaded pack, so the suite pins them (the `english.xml` quirk, the RTL parsing, the `LocalizationSwitcher` name↔file table, the `MiscStrings`/`MessageBox`/`DoSaveOrNot` lookups, the `changeMenuLang`/`changeDlgLang` walks) without a window or a file. The Win32 appliers (`ModifyMenu`/`GetDlgItem`/`SetWindowText`/`CB_*`) reach the live UI through small target structs of function primitives — `MenuLangTarget`, `DlgLangTarget`, `UserDefineLangTarget`, `TabMenuLangTarget`, `TabDropMenuLangTarget`, `TrayMenuLangTarget` — and the `messageBox` tail through a `MessageBoxHandler` seam (Tier-1: `Sources/App` shows an `NSAlert`); `Sources/App` implements those over `NSMenu`/`NSWindow`/`NSPopUpButton`.

**Files:**
- `NppCore/include/NppLocalization.h` + `NppCore/src/NppLocalization.cpp` — the engine (new).
- `NppCore/include/Parameters.h` + `NppCore/src/Parameters.cpp` — `LocalizationSwitcher` (verbatim + the `clearLanguageList` PORT SEAM), `localizationDefs[]` (the 96-name table), `getLangFromXmlFileName`/`getXmlFilePathFromLangName`/`addLanguageFromXml`/`switchToLang`, `NppParameters::loadNativeLangXml` + `reloadLang` + `getNativeLang`/`getLocalizationSwitcher`/`get/setNativeLangSpeaker`/`setStartWithLocFileName`, the `_pXmlNativeLangDoc`/`_localizationSwitcher`/`_pNativeLangSpeaker`/`_startWithLocFileName` members, the `load()` chapter call.
- `NppCore/src/NppSelfTest.cpp` — **56 new** Phase-61 checks (every getter, the `english.xml` quirk both ways, the RTL parsing, the `LocalizationSwitcher` table, the shipped `english.xml` parity).
- `NppCore/src/NppAppDefaults.cpp` — `nppLocalizedStr` now delegates to the registered speaker.
- `Sources/App/NppCommandDispatcher.{h,mm}` — `bootstrapNativeLang` (speaker init + register + RTL feed), `reloadNativeLang` (the `NPPM_INTERNAL_RELOADNATIVELANG` target), `applyLocalizedMenuLang` + `_applyLocalizedCommandTitleInMenu:` (the `changeMenuLang` sinks), `topLevelTitleHandler` (the menu-bar seam), the `IDM_EXECUTE` first-create `changeDlgLang("Run")` hop, `doSaveOrNot`'s `getDoSaveOrNotStrings` + `$STR_REPLACE$`, the two `ShortcutsXml*` boxes' `getMsgBoxLang`, `updateCommandShortcuts`' two speaker names, `setLangEncoding`.
- `Sources/App/NppRunDialog.{h,mm}` — `applyLocalizedLang` (the `DlgLangTarget` over the title/group/Run/Cancel/Save controls) + the `_groupBox` ivar.
- `Sources/App/NppPreferenceDialog.mm` — the General combo's pack-list population (`:783-799`) + the `CBN_SELCHANGE` `switchToLang`+reload (`:919-945`).
- `Sources/App/NppMenuBarView.{h,mm}` — `setTitleAtIndex:title:` + the shared `NppConsumeMenuMnemonics`.
- `Sources/App/AppDelegate.mm` — the boot (`bootstrapNativeLang` + `topLevelTitleHandler` + `bootstrapLocalizationSwitcher`), the `-bootstrapLocalizationSwitcher` scan, `_runPhase61SelfTests:` (**9 new** checks).
- `project.yml` + `Resources/localization/english.xml` — the shipped pack (`type: folder`, verbatim from `installer/nativeLang/`).

**The English quirk (kept verbatim):** `init()` with `loadIfEnglish = false` (the boot default) **nulls an `english.xml` document** (`localization.cpp:173-176`) — English is the built-in default, so a shipped-English install leaves the speaker disabled and every getter answers the compiled-in string. The combo's `CBN_SELCHANGE` re-activates it through the reload pass (`loadIfEnglish = true`). With `english.xml` alone the combo shows the single **"English"** entry — the very list the live reference shows.

**Verification:**

- Build: **zero errors / zero warnings**.
- Console: `NppCore self-test: ALL 199 ✅` (**56 new**, baseline 143→199) · `NppBuffer 159 ✅` · `NppEditorView ALL 2807 ✅` (**9 new** boot-wiring checks) — stable across re-runs.
- Disk: `session.xml` stable at **`bdf977cddd445a9f3af90301c606c847`** (every suite/QA instance SIGKILLed; the finished build never rewrites it). Reference repo `git status --porcelain` **clean**.

**Decisions locked:** the engine's Win32 appliers reach the UI through **target structs of function primitives** (Tier-2) rather than a Win32 shim — the walks stay verbatim, only the last reach is mapped; the `messageBox` tail is a **`MessageBoxHandler` seam** (Tier-1 `NSAlert`, a null handler answers `IDOK` like the headless host seams); `LocalizationSwitcher.clearLanguageList` is a **PORT SEAM** (the reference builds the list once, the suite re-runs the bootstrap); `english.xml` ships **alone** (the live reference's `localization/` dir holds exactly one file — verified); the combo reads the **switcher** (not a hardcoded list) and the `CBN_SELCHANGE` does the reference's **`switchToLang("English")` + reload, then the picked language + reload**; the menu-bar title rename rides a **`topLevelTitleHandler` block** (the bar is `AppDelegate`'s, the dispatcher's `changeMenuLang` Entries pass calls it).

**Known gaps (by design):** the remaining created dialogs' relanguage (GoToLine/RunMacro/ColumnEditor/FindCharsInRange/StyleConfig/Find/UDL/Hash — their `changeDlgLang` hooks stay documented until their localization seams land; the reference's `isCreated()` gate skips closed dialogs, so a reload never forces one open); the engine `messageBox`'s `NSAlert` handler for the 96 `messageBox` call sites (the resolution + substitution are ported; the box presentation rides each call site's existing seam); the plugin `NPPN_NATIVELANGCHANGED` notification (Phases 62-67); the `-L=` CLI override slot is wired but the parser lands with the CLI phase (69).

---

## Phase 62 — Plugin API design for macOS bundles + `docs/PLUGIN_API.md` ✅ (2026-12-05)

**Scope:** the **design + guide** phase of the plugin block (62-67) — no runtime
code lands here; the loader is Phase 63. The deliverable is `docs/PLUGIN_API.md`:
the reference plugin system inventoried from source (the six-export C ABI,
`NppData`/`FuncItem`/`ShortcutKey`, the ~118 `NPPM_*` messages, the 32 `NPPN_*`
notifications, the menu/toolbar/dialog/config integration, the reserved id
ranges, the boot sequence) and the **macOS `.bundle` design** that maps it 1:1
(`dlopen`/`dlsym` for `LoadLibraryEx`/`GetProcAddress`, the `NppData._sendMessage`
trampoline for `SendMessage`, a fixed non-colliding message base keeping every
`NPPM_*`/`NPPN_*` offset identical, `.bundle` packaging, the port's own
menu/toolbar/dock/config surfaces) with its Tier map.

**Why design-only:** the plugin system is a message-passing C ABI, not a GUI
framework — so the design is portable almost verbatim, and the *implementation*
(scanning, `dlopen`, registration, notification fan-out) is a self-contained
loader that belongs to Phase 63. Landing it early would put unverifiable runtime
code into a phase whose job is the design; the guide is what a plugin author (and
Phase 63) needs first.

**Files:**
- `docs/PLUGIN_API.md` — the design + guide (new; ~9 sections: what a plugin is,
  Windows layout/discovery, the six exports, the `NPPM_*` channel, the `NPPN_*`
  channel, the integration points, the macOS design + Tier map, the condensed
  author guide, the phase roadmap).

**Verification:**

- Build: **zero errors / zero warnings** (no code changed — the doc is the only
  artifact; the suite is re-run to prove no regression).
- Console: `NppCore self-test: ALL 199 ✅` · `NppBuffer 159 ✅` ·
  `NppEditorView ALL 2807 ✅` — **unchanged** from Phase 61 (no runtime code in
  this phase).
- Disk: `session.xml` stable at **`bdf977cddd445a9f3af90301c606c847`**; reference
  repo `git status --porcelain` **clean** (read-only inventory).

**Decisions locked:** the plugin package is a **`.bundle`** (dylib + `Info.plist`),
discovered by the same `<root>/*/` walk with the `Config`/`disabled` skips; the
six exports keep their **exact** signatures + call order (`extern "C"` + default
visibility, resolved by `dlsym`); `NppData`'s three `HWND`s become **opaque
`void*` handles** plus a **`_sendMessage` function-pointer trampoline** (the
macOS `SendMessage`); the message base is a **fixed non-colliding constant**
keeping every `NPPM_*`/`NPPN_*` **offset identical** so Windows plugin source
compiles here by changing only `SendMessage` → `_sendMessage` + the package;
ANSI mode / `isUnicode == FALSE`, the two `*_DEPRECATED` messages, and the
Plugins Admin UAC `wingup` are **Tier-4** (Unicode-only / no-op aliases / no
macOS analogue); the crash/exception boxes map to the **`NppNotepadPlusHost`
`messageBoxOk` seam** (`NSAlert`).

**Known gaps (by design):** everything runtime — the scan/`dlopen`/register/
disable loader (Phase 63), the menu + `NPPM_*`/`NPPN_*` integration (Phase 64),
the config + import/index + Plugins Admin (Phase 65), the sample plugin +
harness (Phase 66); this phase is the design + guide those land against.

---

## Phase 63 — PluginsManager port: scan / `dlopen` / register / disable ✅ (2026-12-06)

**Scope:** the **loader** half of the plugin block (62-67) — the design Phase 62
wrote becomes working code. `NppPluginsManager` ports the reference's
`loadPlugins` + `loadPluginFromPath` (`PluginsManager.cpp:99-315` + `:317-575`),
`NppPluginInterface.h` ports the ABI (`PluginInterface.h:28-72`), and the app
boots it where the reference does (`Notepad_plus.cpp:536-540`). The menu and the
`NPPM_*`/`NPPN_*` channels stay Phase 64's, as does the crash/exception alerting.

**What the port does 1:1:**

- **The scan** (`:317-360`) — enumerate the root's entries, skipping `"."`,
  `".."`, `"Config"` and `"disabled"` **case-insensitively** (`_wcsicmp`,
  `:356-359`); candidates are collected first and loaded in order (`:505-509`).
  The reference's per-entry body is duplicated verbatim (once for the first
  `FindFirstFile` hit, again inside the `FindNextFile` loop) — one loop covers
  both, and the duplication is noted in the source rather than copied.
- **The package** — the reference demands `<Name>\<Name>.dll`, the DLL named
  after its folder; the port demands `<Name>.bundle`, a **directory**, with the
  Mach-O at `<Name>.bundle/Contents/MacOS/<Name>`. A plain folder, a stray file
  and a `.bundle` *file* are all passed over silently, exactly as the reference
  passes over a folder where its DLL should be.
- **The ABI sequence** (`:141-172`) — `isUnicode` (must be present **and** answer
  true) → `setInfo` → `getName` (**called** here) → `beNotified` → `messageProc`
  → **`setInfo(_nppData)` is called** → `getFuncsArray` (**called**, must return
  a non-empty `FuncItem` array). Same order, same six names, same null-checks,
  and the same **verbatim rejection texts** (`"This ANSI plugin is not
  compatible with your Unicode Notepad++."`, `"Missing \"setInfo\" function"`,
  … `"Missing \"FuncItems\" array, or the nb of Function Item is not set
  correctly"`).
- **The already-loaded guard** (`:102-103`, `_loadedDlls`/`isInLoadedDlls`,
  `PluginsManager.h:76-85`/`:158-164`) — keyed on the module's own file name,
  case-insensitively, recorded only once the plugin is live (`:271`); a repeat
  is skipped silently, with no diagnostic.
- **The disable** (`:319-320`) — `disable()` short-circuits the whole scan;
  `hasPlugins()` (`PluginsManager.h:126`) answers the plugin count.
- **The dtor** — `FreeLibrary` → `dlclose` (`PluginsManager.h:50-57`).
- **The boot** — `init(nppData)` + `loadPlugins(getPluginRootDir())`, run before
  any view or menu is built; the plugin root is created when missing, like the
  reference's `CreateDirectory` (`Parameters.cpp:1368-1371`).

**The macOS mappings:**

| Windows | macOS port | Tier |
|---|---|---|
| `LoadLibraryEx` + `GetProcAddress` | `dlopen(RTLD_NOW \| RTLD_LOCAL)` + `dlsym` | 2 |
| `GetLastErrorAsString()` in the load-failure text | `dlerror()`'s text (it names every path tried) | 2 |
| `<nppPath>\plugins` as the scan root | `<userPath>/plugins` — a macOS app bundle is code-sealed and read-only in `/Applications`, so the packages live in the user config dir (the folder `%APPDATA%\Notepad++\plugins` already is on Windows, `Parameters.cpp:1352-1358`) | 3 |
| `getBinaryArchitectureType` pre-check (`:56-97`, the ARM64/32/64-bit messages) | dropped — `dlopen` fails an arch mismatch by itself, so there is nothing to pre-check and no message to raise | 4 |
| the Lexilla external-lexer branch (`:176-270`) | dropped — the port's lexers are linked in, not loaded from a plugin | 4 |
| `pluginExceptionAlert` / `pluginCrashAlert` boxes + the "remove this plugin?" prompt | the loader **records** each failure in `loadErrors()` and skips the plugin; the boxes map to the `NppNotepadPlusHost::messageBoxOk` seam in Phase 64 | 3 (64) |
| `NppData`'s three `HWND`s + `::SendMessage` | opaque `void*` handles + the `_sendMessage` trampoline (installed live at boot; the `NPPM_*` dispatch behind it is Phase 64) | 3 |

**Files:**
- `NppCore/include/NppPluginInterface.h` (new) — the ABI: `NppData` (three opaque
  handles + `_sendMessage`), the six function-pointer shapes, `ShortcutKey`,
  `FuncItem` (`menuItemSize = 64`), `PFUNCGETFUNCSARRAY`.
- `NppCore/include/NppPluginsManager.h` + `NppCore/src/NppPluginsManager.cpp`
  (new) — `PluginInfo`, `LoadedDllInfo`, the scan, the export sequence, the
  guards. Two documented **PORT SEAMS**: `registerPlugin` (a `dlsym` stand-in,
  so every rejection text is pinned without a broken dylib per case) and
  `clearPlugins` (re-run the loader against redirected dirs).
- `TestFixtures/plugins/NppTestPlugin.cpp` + the `NppTestPlugin` **`bundle`**
  target (new) — a real plugin that exports exactly the six symbols plus
  test-only probes, records the host's call order, keeps what `setInfo` handed
  it, and can answer `isUnicode() == FALSE` or an empty command table through
  `NPP_TEST_PLUGIN_MODE`. XcodeGen builds it as a genuine
  `NppTestPlugin.bundle/Contents/{MacOS/NppTestPlugin,Info.plist}`; it is never
  linked or embedded.
- `Sources/App/AppDelegate.mm` — `-bootstrapPlugins` (+ the `NppPluginSendMessage`
  trampoline and the suite's in-process fixture plugin), the `_pluginsManager`
  ivar, the boot call, `-runPhase63SelfTests:`.
- `NppCore/include/NppAppDefaults.h` — `_pluginRootDir`
  (`Parameters.h:1647 getPluginRootDir()`).
- `project.yml` — the fixture target + the app's non-linking, non-embedding
  dependency on it.

**Verification:**

- Build: **zero errors / zero warnings** (app + all six libraries + the fixture).
- Console: `NppCore self-test: ALL 199 ✅` · `NppBuffer 159 ✅` ·
  `NppEditorView ALL 2861 ✅` — **+54 Phase-63 checks, zero regressions** (199 and
  159 unchanged). The new checks cover: the boot state (the loader runs, the root
  is `<userPath>/plugins`, is created, and loaded exactly the packages present);
  the **real `dlopen`/`dlsym` path** against the built fixture (load answer,
  `hasPlugins`, `_moduleName`, the package path, `getName()`'s text, the command
  count, the menu text with its `&` mnemonics, the NULL-`_pFunc` separator,
  `_init2Check`, the `Ctrl+Shift+J` `ShortcutKey`, the plugin's own record of
  `isUnicode → getName → setInfo → getFuncsArray`, `setInfo` called exactly
  once, both handles arriving, and the `_sendMessage` round trip in both
  directions); the already-loaded guard on a re-scan; the `Config`/`disabled`/
  plain-folder/stray-`.bundle`-file exclusions with no diagnostic; a package
  whose dylib is missing (`dlerror()`'s text names it, the scan continues); the
  ANSI and empty-`FuncItems` rejections through a real load with the
  reference's texts; the missing-root and `disable()` short-circuits; and the
  full export sequence case by case through the seam (all seven rejections,
  then a clean registration at index 0).
- GUI (launched for real, `screencapture`): the window renders unchanged —
  the 13-title menu bar (…Search / Run / **Plugins** / Settings / Macro /
  Language / …), toolbar, tab bar and status bar all pixel-identical to the
  accepted baseline. With the fixture **installed as a real plugin** in
  `<userPath>/plugins`, the boot log reports `NppPluginsManager: 1 plugin(s)
  loaded` and the UI is unchanged — no Plugins-menu rows yet, which is Phase 64
  by design. A pre-existing `plugins/config/` folder (the user's own data, dated
  Nov 18) was skipped by the case-insensitive `Config` rule, live confirmation
  of `:358`.
- Disk: `session.xml` stable at **`bdf977cddd445a9f3af90301c606c847`**; the
  fixture removed from the plugin root afterwards; reference repo
  `git status --porcelain` **clean**; printer queue **empty**.
- Pixel-perfection: no visible surface changes this phase, so the screenshot
  diff folds into the Phase-75 harness (the user's standing decision from
  Phase 61); the launch above is the guard.

**Decisions locked:** the scan recognises **only `<Name>.bundle` directories**
(a bare `.dylib` in the root is not a plugin, matching the reference's rigid
`<Name>\<Name>.dll` pair); `RTLD_LOCAL` mirrors the reference's private
`LoadLibrary` namespace; `dlopen` failure texts are `dlerror()`'s verbatim
(no rewording); the scan root is the **user config dir**, not the bundle; the
loader records failures instead of boxing them, so the suite pins the texts
headless and Phase 64 raises them through the host seam; the six exports are
**all required** — `isUnicode` included, `PluginsManager.cpp:141-143` — correcting
the Phase-62 doc's looser wording.

**Known gaps (by design):** the Plugins menu (`initMenu`/`addInMenuFromPMIndex`/
`runPluginCommand`), the `NPPM_*` relay + `NPPN_*` fan-out (`relay*`, `notify`),
the dynamic id/marker/indicator allocators, the crash/exception boxes and
`getLoadedPluginNames` are **Phase 64** ✅; the `plugins/Config` dirs + the
import/index mechanism + Plugins Admin are **Phase 65**; the shipped sample
plugin + its harness are **Phase 66**.

## Phase 64 — Plugin menu + message integration: the dispatcher becomes the plugin host ✅ (2026-12-06)

**Scope:** the **integration** half of the plugin block (62-67). The handles
Phase 63 handed out start answering: `NppNotepadPlusMsgs.h` ports the id space,
`NppPluginsManager` gains the menu model, the command table, the notify fan-out,
the relay and the allocators, and the `NppCommandDispatcher` grows the
`(Plugins)` category that is the port's `Notepad_plus::process` + the Plugins
popup. Everything a plugin can ask for now works against the live app.

**What the port does 1:1:**

- **The id space** — `kNppPluginMsgBase = 0x0400` (the reference's `WM_USER`), so
  all **118 `NPPM_*`** and all **33 `NPPN_*`** are *value*-identical to Windows,
  the 12 `RUNCOMMAND_USER`-based ids (`WM_USER + 3000` = 4024) included — **0
  mismatches** when the two headers are compared id by id. `LINKTRIGGERED`
  (`NppConstants.h:31` = `WM_USER + 555`) is defined with them.
- **The Plugins popup** (`PluginsManager.cpp:575-641`) — `initMenu` runs the
  **model** pass once at boot, `addInMenuFromPMIndex` registers each row: the
  `NULL` `_pFunc` becomes a separator and is **not** a command (`:596-601`), the
  id is `ID_PLUGINS_CMD + _pluginsCommands.size() - 1` (`:604`), `_init2Check`
  seeds the check (`:604-610`) and a `ShortcutKey` becomes a `PluginCmdShortcut`
  in the accelerator table (`:524-540`). `renderMenuInto` re-renders the region
  before every open — the Tier-2 counterpart of the reference keeping `_hPluginsMenu`
  alive — and the final order is the reference's: submenus, `initMenu`'s
  separator, then the rc's `Open Plugins Folder...` (`Notepad_plus.rc:1325-1327`).
- **The command dispatch** (`NppCommands.cpp:4406-4414`) — `22000..22999` runs
  the plugin's `_pFunc`; an id from the **dynamic** range is not a command at all
  but a number a plugin asked to own, and it comes back to *every* plugin as
  `relayNppMessages(WM_COMMAND, id, 0)` — `wParam` **is** the id, `lParam` is 0,
  so `LOWORD(wParam)` is the id and `HIWORD(wParam)` is 0 exactly as on Windows.
- **The `process` mirror** (`NppBigSwitch.cpp:532-4599`) — every served case
  `return`s its own answer; the tail is `relayNppMessages()` + `return FALSE`
  (`:4599`), so an id the port does not serve answers **0 to its sender** (the
  `DefWindowProc` answer) and still reaches every plugin's `messageProc`, the
  sender's own included. 49 `NPPM_*` cases are served today.
- **The notify fan-out** (`PluginsManager.cpp:697-733`) — each plugin gets its
  **own copy** of the `NMHDR` struct, and `NPPN_SHUTDOWN` latches
  `_noMoreNotification`: nothing at all is delivered afterwards (`:726-730`).
  **30 of the reference's 32 codes fire**, at the same sites the reference fires
  them, with the same `hwndFrom`/`idFrom` payloads — including the reference's
  quirks (`hwndFrom` = the buffer for `READONLYCHANGED`/`GLOBALMODIFIED`, = the
  tab index for `DOCORDERCHANGED`, = the `ShortcutKey*` for `SHORTCUTREMAPPED`,
  = 0 for `SNAPSHOTDIRTYFILELOADED`).
- **The `WM_NOTIFY` relay** (`NppBigSwitch.cpp:2468-2481`) — the reference hands
  plugins the **whole** `SCNotification` before `Notepad_plus::notify()` sees it,
  so the editor's notification bridge does the same: every `SCN_*`, struct body
  intact. The synthetic `SCN_PAINTED` whose `wParam` is `LINKTRIGGERED` (link
  clicks in the editor and in the Go To dialog) goes through the same door.
- **The allocators** — `NPPM_ALLOCATECMDID` (`NppBigSwitch.cpp:3415`,
  `PluginsManager.cpp:798-810`), `ALLOCATEMARKER` (`MARKER_PLUGINS 1..15`,
  `:812-822`), `ALLOCATEINDICATOR` (`INDICATOR_PLUGINS 9..20`, `:824-834`), each
  handing out disjoint blocks and refusing a request that does not fit.
- **The string answers** — the reference's convention throughout: `wParam` = the
  buffer's size, `lParam` = the `wchar_t` buffer, `wParam == 0` means "assume it
  is large enough"; a buffer that is too small answers `FALSE` and copies
  nothing.
- **`getLoadedPluginNames`** (`:836-849`) — `"\r\n    <name> (<version>)"` per
  loaded module, surfaced in Debug Info (`Plugins: …` / `Plugins: none`).
- **`getShortcutByCmdID` / `removeShortcutByCmdID`** (`:524-540`, `:555-570`) —
  the Shortcut Mapper's plugin page reads and clears the same table.

**The macOS mappings:**

| Windows | macOS port | Tier |
|---|---|---|
| `SendMessage(_nppHandle, …)` | `NppPluginSendMessage` behind `_sendMessage`; the three handles are matched by **identity**, never by bridging whatever arrived — `(__bridge id)` on an arbitrary number retains garbage and faults, while Windows' kernel `HWND` lookup cannot | 3 |
| the two Scintilla `HWND`s | the two `NppEditorView` objects; `-execute:withW:withL:` is the whole `SCI_*` surface, so `SCI_GETTEXTLEN` through the handle reads that view | 2 |
| `DefWindowProc`'s answer | a pointer the host does not know answers `0` | 2 |
| `_hPluginsMenu` + `InsertMenu`/`CheckMenuItem` | an `NSMenu` rebuilt from the model before every open (`menuNeedsUpdate:`); there is no addressable `HMENU`, so `NPPM_GETMENUHANDLE` answers `0` and the check state lives in the manager (`_pluginMenuChecks`), read back by `validateMenuItem:` | 2 |
| `"\tCtrl+Shift+J"` appended to the menu text | dropped — the row carries a native `keyEquivalent` + modifier mask instead, which AppKit draws in its own right column | 2 |
| `InsertMenu`'s `&` mnemonic consumption | `NppConsumeMenuMnemonics()` on popup names and rows (the shared helper the menu bar already used) | 2 |
| `wParam = MAKEWPARAM(lo, hi)` on the `WM_COMMAND`/`WM_NOTIFY` paths Win32 uses | **Tier-2:** the same 32-bit packing is kept wherever the port posts a `WM_COMMAND`-shaped message, and the dynamic-range relay passes `wParam = id` verbatim (see the row above), so a plugin's `LOWORD`/`HIWORD` tests read the same numbers | 2 |
| `GetDlgCtrlID(hwndFrom)` in the synthetic `SCN_PAINTED` | `idFrom = 0` — the port has no control-id concept | 4 |
| `NPPM_GETMENUHANDLE` + `CheckMenuItem` in `SETMENUITEMCHECK` | the check store keyed on the command id (the portable half of the reference's two paths) | 2 |
| `pluginExceptionAlert` / `pluginCrashAlert` | `loadErrors()` is drained into one alert listing every failure; "Yes" moves the bundle to `<root>/disabled` | 3 |
| `GetModuleFileName`-based plugin home path | both `NPPM_GETPLUGINSCONFIGDIR` and `NPPM_GETPLUGINHOMEPATH` answer `_pluginRootDir` (the port has one folder, `docs/PLATFORM_MAPPING.md`) | 3 |

**Files:**
- `NppCore/include/NppNotepadPlusMsgs.h` (new) — the id space (`kNppPluginMsgBase`,
  `kNppWmCommand`, `LINKTRIGGERED`, the `DOCSTATUS_*` mask, all 118 + 33 ids).
- `NppCore/include/NppIdAllocator.h` + `NppDynamicCommandIds.h` — the three
  allocators and the plugin/dynamic id ranges (`PluginsManager.h:38-45`).
- `NppCore/{include/NppPluginsManager.h,src/NppPluginsManager.cpp}` — the
  integration half: `initMenu`/`addInMenuFromPMIndex`/`renderMenuInto` over a
  `PluginsMenuTarget` seam, `runPluginCommand` ×2, `notify` ×2,
  `relayNppMessages`/`relayPluginMessages`, the shortcut pair, the allocators,
  `getLoadedPluginNames`, the load-failure/alert seams.
- `Sources/App/NppPluginMessages.{h,mm}` — the doorway: `NppPluginsSetHost`,
  `NppPluginNppHandle`/`NppPluginScintillaHandle`, `NppPluginSendMessage` (the
  identity-routed trampoline), `NppPluginsNotify`/`…From`/`…Scintilla`/
  `…LinkTriggered`.
- `Sources/App/NppCommandDispatcher.{h,mm}` — the `(Plugins)` category
  (`installPluginHost`, `runPluginsMenuModelPass`, `rebuildPluginsMenuRegion:`,
  `isPluginCommandChecked:`, `NppPluginsMenuTarget`), the 49-case `NPPM_*`
  switch in `pluginMessage:handle:wParam:lParam:`, the plugin/dynamic ranges in
  `_command:`, the `validateMenuItem:` branch, `_buildPluginsMenu` +
  `menuNeedsUpdate:`, `reloadNativeLangNotifyingPlugins:`.
- `Sources/App/{NppEditorView.mm,NppGoToLineDialog.mm,NppShortcutMapperDialog.mm,NppWindowsDialog.mm,NppDockingManager.mm,NppPreferenceDialog.mm,NppMenuBarView.h,AppDelegate.mm}` —
  the 30 `NPPN_*` seams, the `SCN_*` bridge, the boot wiring, the Debug Info
  plugin list, `IDM_SETTING_OPENPLUGINSDIR` → the real root.
- `NppCore/{include/NppLangNames.h,src/NppLangNames.cpp}` — `nppGetLangName`
  gained the optional `userDefineLangName` parameter `nppGetLangDesc` already
  carried, so `NPPM_GETLANGUAGENAME` and `NPPM_GETLANGUAGEDESC` answer `L_USER`
  with the same `" - <UDL name>"` suffix (`getLangDesc`,
  `Notepad_plus.cpp:3012-3032`).
- `TestFixtures/plugins/NppTestPlugin.cpp` — the probes the new suite drives:
  `testReset`, the `beNotified`/`messageProc` recorders (last code, `hwndFrom`,
  `idFrom`, `wParam`, `position`, a 256-entry code ring), the three handle
  getters, `testSendToScintillaMain/Second`, `testSendToUnknownHandle`.

**Verification:**

- Build: **zero errors / zero warnings** (app + six libraries + the fixture).
- Console: `NppCore self-test: ALL 199 ✅` · `NppBuffer 159 ✅` ·
  `NppEditorView ALL 2909 ✅` — **+48 Phase-64 checks, zero regressions**. They
  cover: the three handles (`setInfo` got exactly the dispatcher + the two live
  views); the `NPPM_*` answers (version `0x000803DF` = the reference's 8.991,
  current buffer id, `GETCURRENTSCINTILLA`/`GETCURRENTLANGTYPE` through `lParam`,
  `GETFILENAME`/`GETFULLCURRENTPATH` incl. the too-small buffer, both plugin-dir
  answers, `GETMENUHANDLE` = 0); an unhandled id answering 0 to its sender while
  still reaching `messageProc`; `SCI_GETLENGTH` through **each** Scintilla handle
  and 0 through an unknown one; the menu (two commands registered, the separator
  row not, the ids, `_init2Check`, the `Ctrl+Shift+J` accelerator, the rebuilt
  region's three rows, the mnemonic-free titles, `validateMenuItem:`'s state, the
  native key equivalent, the rc row last); command dispatch through the plugin
  range and the dynamic range's `WM_COMMAND`; `SETMENUITEMCHECK` both ways; the
  `NPPN_*` payloads, the `SCN_*` struct body, the live bridge, the
  `LINKTRIGGERED` stamp and the post-shutdown latch; the three allocator ranges;
  `getLoadedPluginNames`; and the host swap back.
- The suite passes in **both** states — plugin root empty and the fixture
  installed — because the two older checks that assumed a bare install (the
  Phase-13 Plugins-menu count, the Phase-31 `Plugins: none` line) now read the
  live manager, which is what the reference's own Debug Info does.
- GUI (`qa/phase64/`, three shots): empty root → `Open Plugins Folder...` alone,
  the state the Windows reference shows today (installing a plugin **in the
  reference** is not allowed, so that is the baseline); fixture installed →
  `Test Plugin ▸`, the separator, `Open Plugins Folder...`; inside the popup →
  `✓ Test Command One  ⇧⌘J`, the separator, `Test Command Two`. Boot log
  `NppPluginsManager: 1 plugin(s) loaded`; the rest of the window is unchanged
  and normal editing is unaffected (`NppEditorView ALL 2909`).
- Disk: `session.xml` stable at **`bdf977cddd445a9f3af90301c606c847`**; the
  fixture removed from the user's plugin root afterwards (its pre-existing
  `plugins/config/` data untouched); reference repo `git status --porcelain`
  **clean**; printer queue **empty**.
- The load-failure **alert** is the one part of the phase the suite does not
  drive: it is modal, so the checks pin its input (`loadErrors()`' texts, Phase
  63's 54 checks) and the *disable* move is verified by the `disabled` skip rule
  the loader suite already pins.
- Pixel-perfection: the only visible surface is the Plugins popup's plugin
  region, which exists only when a plugin is installed; the three shots above are
  the check, and the screenshot diff folds into the Phase-75 harness.

**Decisions locked:** the port's `NPPM_*` ids are **value**-identical to Windows
(a plugin compiled against the reference's headers gets the same numbers, so the
only porting work is the `HWND` → `void*` handles); the trampoline routes by
**identity** against the three handles the host handed out, because bridging an
arbitrary pointer would retain garbage and fault where `SendMessage` merely
returns; the menu is a **model** (`initMenu` once) plus a **re-render** on every
open, never a persistent native handle; check state is the manager's, not the
menu's, so `NPPM_SETMENUITEMCHECK` works without `NPPM_GETMENUHANDLE`; the
`"\t<shortcut>"` suffix is dropped in favour of the native key equivalent;
`enablePluginAdmin` is passed `false` (and the `Plugins Admin...` row stays
inert) until the plugin index loads — Phase 65 answers it with
`initFromJson()`'s result; `NPPM_GETNPPVERSION` reports the **reference's** version,
not the port's, so a plugin's version gate behaves as on Windows; null-`lParam`
guards answer `FALSE` where the reference would fault (documented deviation).

**Known gaps (by design):** `NPPN_CMDLINEPLUGINMSG` (needs the `--plugin=`
command line, Phase 69) and `NPPN_EXTERNALLEXERBUFFER` (external lexers are not
ported, `NppEditorView.mm`'s `setExternalLexer` seam) are the only two
notifications without a site; `NPPM_GETMENUHANDLE` answers 0, so the
`HMENU`-based plugin APIs (`ADDTOOLBARICON_FORDARKMODE`, the docking family
`DMMSHOW`/`DMMREGASDCKDLG`/`DMMHIDE`/`DMMUPDATEDISPINFO`/`DMMVIEWOTHERTAB`,
`DOCLIST*`, `CREATELEXER`, `ENCODESCI`/`DECODESCI`, `DARKMODESUBCLASSANDTHEME`,
`ADDSCNMODIFIEDFLAGS`, `GETAPPDATAPLUGINSALLOWED`, `DISABLEAUTOUPDATE`) are
recognised but relayed rather than served — the list and the reason for each are
`docs/PLUGIN_API.md` §7.8; the `plugins/Config` dirs + the import/index
mechanism + Plugins Admin are **Phase 65** ✅; the shipped sample plugin + its
harness are **Phase 66**.

---

## Phase 65 — Plugins Admin: the plugin index, the compatibility gate, the dialog and the importer ✅ (2026-12-06)

**Scope:** the **config + index** third of the plugin block (62-67). The nppPluginList
document becomes readable (`NppMiniJson` → `NppPluginList`), the loader gains the
version gate that decides what may load, `NppPluginsAdminDialog` ports the five-tab
dialog (`WinControls/PluginsAdmin`, 1,934 lines), and Settings gains
`Plugins Admin...` + `Import Plugin(s)...`. This is the phase where the plugin
block stops being an engine with no UI.

**What the port does 1:1:**

- **`NppVersion`** (`Common.cpp:1935-2117`) — the four-part parse with its two
  throw messages verbatim (`more than 4` / `not number`), `toString()`'s
  trailing-zero drop (so `1.0` **prints as `1`**, and the Installed tab's version
  column shows exactly that), `compareTo`'s four-field walk, and
  `isCompatibleTo`'s five documented cases: unbounded matches anything, `<x,x>`
  is exact, `<from,to>` is closed at both ends, an empty `from` means "up to", an
  empty `to` means "from … up" — and a version that is *itself* empty is
  compatible to nothing.
- **The interval parsers** (`pluginsAdmin.cpp:604-671`) — `nppGetIntervalVersions`
  (`6.9` exact, `[4.2,6.6.6]` closed, `[8.3,]` open high, `[,8.2.1]` open low,
  anything else empty) and `nppGetTwoIntervalVersions` (two intervals glued with
  `][`), plus `cutStringBy` (`Parameters.cpp:831-855`) with its `allowEmptyStr`
  half, which is what lets `[8.3,]` keep its empty second piece.
- **The JSON reader** — `NppMiniJson.{h,cpp}`, a strict RFC 8259 reader with BOM
  skip, surrogate pairs and nlohmann's *last duplicate key wins* (`std::map`
  assignment), because `json::at` throwing on a missing key is what makes the
  reference skip an incomplete index record. `nppPluginListLoadFromJson`
  (`:673-770`) reads all eight mandatory properties, so a record missing
  `repository` or `homepage` — or carrying a five-part version — is dropped by
  the per-item catch, verbatim.
- **The list model** (`pluginsAdmin.h:92-138`) — `NppPluginViewList` keeps the
  reference's two views: `_list` in push order, `_uiRows` inserted in **ordinal**
  alphabetical order (`std::wstring::compare`, so `Alpha` precedes `beta`,
  `ListView.cpp:246-275`), and `nbItem()` counting **rows** while `nbRecord()`
  counts records — the asymmetry `hideFromListIndex` depends on (a plugin the
  user already installed leaves the Available *view*, never the index).
  `findPluginInfoFromFolderName` walks `_list` and reports the **record** index,
  case-insensitively, exactly like `:1112-1123`.
- **The loader's gate** (`PluginsManager.cpp:374-425`) — for every package the
  scan finds, the version read off the package is compared with the index: equal
  → Notepad++ must sit in `npp-compatible-versions`; older **and** an
  `old-versions-compatibility` pair → the first interval must name the package,
  the second must name Notepad++. Both rejections push a copy of the record into
  the **Incompatible** list with the reference's two warning texts *verbatim*
  (including the doubled space the empty version leaves in `version  is`), and
  the plugin is not loaded. No index → no opinion → everything loads (`:377`).
- **The dialog** (`pluginsAdmin.cpp`, 1,934 lines) — five tabs in the reference's
  order, one two-column checkbox list re-bound per tab (`LVS_EX_CHECKBOXES` → a
  checkbox whose title is the Plugin column), `switchDialog`'s visibility +
  enable matrix (`:1376-1409`), the description panel as `describe()` everywhere
  except the Incompatible tab's bare `_description` (`:1341-1344`, `:1603`),
  `searchInPlugins`' two-character floor, names-then-descriptions order,
  `isNextMode` +1 walk and wrap-around (`:102-145`, `:1237-1280`), the
  `Plugin list version:` label and the nppPluginList repository link
  (`:227-231`), and `LVN_ITEMCHANGED`'s enable pass — which enables only the
  **two** buttons the current tab names, so a tick on Installed never enables
  Activate.
- **The five builders** (`:893-1105`) — Available (one row per *compatible*
  record), Incompatible (every record the gate left), Installed (each loaded
  package: the index's metadata when known, the `(path, name)` ctor's
  file-name-as-display-name when not, and the version **re-read off the
  package**), Updates (a copy of the index record whenever the installed copy is
  older), Deactivated (the `<root>/disabled` scan, reusing the index's metadata,
  the reference's `Information is not available for outdated or unregistered
  plugins..` fallback for unknown ones, and its rule that a deactivated copy of
  an *active* plugin adds no second Updates row).
- **The importer** (`Notepad_plus.cpp:7304-7349` + `NppCommands.cpp:3434-3452`) —
  the panel, the copy, the overwrite-without-merge rule (`bFailIfExists = FALSE`),
  the never-copy-onto-itself guard, and the verbatim
  `NeedToRestartToLoadPlugins` box only when something actually moved.

**Platform mapping (Tier map in `docs/PLATFORM_MAPPING.md`):**

- **Tier-3** the index file: the reference reads the JSON out of
  `nppPluginList.dll`'s `IDR_PLUGINLISTJSONFILE` resource (release) or a plain
  `nppPluginList.json` (debug). The port ships the JSON form in the bundle
  (`Resources/plugins/Config/nppPluginList.json`, the same 117,691-byte document,
  version 1.9.8, 186 plugins) and the boot copies it into the writable
  `<userPath>/plugins/Config` **only when absent** — the installer's job, and
  never over a file the user replaced.
- **Tier-3** the version sources: a Mach-O carries no `VS_FIXEDFILEINFO`, so a
  `.bundle` reports `CFBundleShortVersionString`, the index reports its own
  top-level `"version"`, and Notepad++ reports the single
  `nppReportedVersionString()` (`8.991`) that `NPPM_GETNPPVERSION` also answers —
  one number for both sides of every comparison.
- **Tier-3** the config dirs: the reference's `_pluginConfDir` (install side) and
  `_userPluginConfDir` (`%APPDATA%\Notepad++\plugins\Config`) fold into
  `<userPath>/plugins/Config`, exactly the shape the reference's own local mode
  uses (`Parameters.cpp:1339-1340`). `NPPM_GETPLUGINSCONFIGDIR` now answers the
  first and `NPPM_GETPLUGINHOMEPATH` the root, with the reference's length/`TRUE`
  semantics.
- **Tier-2** the operations: `gup.exe`'s work is done in-process (move packages
  between `<root>` and `<root>/disabled`, Trash for Remove), then `IDM_FILE_EXIT`
  and `NSWorkspace` relaunches the bundle — the same user-visible sequence,
  without a second process.
- **Tier-4** drops: the Authenticode chain over `nppPluginList.dll` and `gup.exe`
  (nothing to sign, nothing to verify), the XP gate, the UAC/"not administrator"
  hints, and `changePluginsAdminDlgLang` (the localization phase ships
  `english.xml` alone, so the .rc's English is already what shows).
- **The one deliberate deviation:** **Install and Update stay visible but
  permanently disabled.** Downloading and executing third-party machine code on a
  user's behalf, authorised by a signature chain that has no macOS counterpart,
  is not what this port does; the repository link already offers the release.
  Everything else the dialog can do — Deactivate, Activate, Remove, Search,
  Browse, Import — is live. It is documented in the dialog's header, in
  `docs/PLUGIN_API.md` and in `docs/PLATFORM_MAPPING.md`, and pinned by a check.

**Verified:**

- Build: clean (`** BUILD SUCCEEDED **`, no warnings).
- Suite: `NppCore ALL 199` · `NppBuffer ALL 159` · `NppEditorView **ALL 3034**`
  (Phase 65 adds **125** checks: the version class and its throws, the five
  compatibility cases, the interval parsers and `cutStringBy`, the JSON reader's
  kinds/duplicates/BOM/truncation, the shipped 186-record index, the list model's
  two views, five gate scenarios with both verbatim warnings, the five builders,
  the tab/button matrix, the wrap-around search, `describe()`, and the importer's
  package rule) — **0 FAILED**.
- GUI (`qa/phase65/`, nine shots, `README.md` documents each; the
  reference instance's window was closed during the run, so the layout was pinned
  against `pluginsAdmin.rc` + `pluginsAdmin.cpp` and the port's control rects are
  those dialog units through the one 1.5 factor): the Plugins popup's reference order
  (`Test Plugin ▸`, separator, **`Plugins Admin...`**, separator,
  `Open Plugins Folder...`); the Available tab with 183 rows, a selection and the
  `describe()` panel; `Search: Compare` + Next landing on the Compare row; the
  Installed tab (an unstamped package shows its file name and the version
  `toString()` gives); the same tab ticked → **Deactivate** + **Remove** enabled
  while **Activate** stays hidden and disabled; the Deactivated tab with the
  fallback description; Updates and Incompatible empty (this machine has neither).
- Disk: the boot's index copy is the only file the phase adds to the user's tree
  (`plugins/Config/nppPluginList.json`, md5 `bcedd8514db0893d9cf0cbc4db82628d`),
  the QA fixtures were removed (the plugin tree verified identical afterwards),
  `session.xml` stable at **`bdf977cddd445a9f3af90301c606c847`**, the reference
  repo `git status --porcelain` **clean**, the printer queue **empty**.

**Decisions locked:** the model keeps the reference's **bytes** (`describe()` and
both incompatibility texts stay `\r\n`) and the dialog converts to `\n` only when
displaying; the Config dir is **one** folder, not two; the index is copied at boot
**if absent**, never overwritten; the version Notepad++ compares with is
`nppReportedVersionString()`, so the gate and `NPPM_GETNPPVERSION` can never
disagree; a package's version is `CFBundleShortVersionString` and a missing key
leaves the version **untouched** (the reference's `doesFileExist` guard shape),
which is why an unstamped fixture compares equal to an index record saying `0`;
`updateList()` runs on the **first** open only (`isCreated()` gate,
`NppCommands.cpp:3483-3489`) — so the suite drives its own dialog object and never
the boot's, or the user's first open would be empty; the suite also runs its
dialog against **its own** `NppPluginsManager` with the fixture loaded, because
the Installed tab is built from what is loaded — reading the user's real plugin
root instead would make three checks silently disappear whenever the user has
nothing installed (the count went 3034 → 3031 exactly that way); a tick enables
only the two buttons of the tab the list belongs to, so a tick on Installed never
enables Activate even though the reference's `EnableWindow` pair is written
without a visibility test; and the reference's `removeFromFolderName` leak is not
reproduced (the port frees).

**Known gaps (by design):** Install/Update are inert (above); the dialog's
dark-mode tree is the current default style's fg/bg pair applied to the table and
the panel, not the full `NppDarkMode` subclass pass (Phase 55's seam); the
`NPPM_GETPLUGINSCONFIGDIR` answer is `<userPath>/plugins/Config`, so a plugin that
expects the install-side folder sees the user folder (the reference's local mode
behaves identically); the shipped sample plugin + its harness are **Phase 66**.

## Phase 66 — The example plugin, and the harness that installs it for real ✅ (2026-12-06)

**Scope:** the last piece of the plugin block that is not an engine: **a plugin
written the way an author writes one**, built by the port's own build, installed
into the ordinary folder, launched, photographed, and uninstalled. Phase 62 wrote
the ABI, 63 the loader, 64 the host, 65 the index and its dialog — all of them
proved against fixtures the *suite* staged. This phase asks the other question:
does the thing an author copies from the template actually work in the app the
user runs? The answer is `SamplePlugin/` plus `qa/phase66/run.sh`, and asking it
turned up four host bugs that no fixture-driven test could see.

**The plugin (`SamplePlugin/`) is the official template, ported.** The anchor is
`github.com/npp-plugins/plugintemplate` — the project `readme.FIRST` reduces to
four steps in two files, and the folder keeps that shape exactly: STEP 1 (the
name) and STEP 2 (the command number) in `PluginDefinition.h`, STEP 3 (the
command bodies) and STEP 4 (the notification reaction) in
`PluginDefinition.cpp`, and the six exports plus the `DllMain` twin in
`NppSamplePlugin.mm`. The template's own two demo commands are kept verbatim in
behaviour — `hello()` sends `IDM_FILE_NEW`, asks `NPPM_GETCURRENTSCINTILLA` which
view is current and writes `Hello, Notepad++!` with `SCI_SETTEXT`; `helloDlg()` is
the one call the port cannot do in portable C++ (`MessageBox(NULL, text, caption,
MB_OK)`), so it goes through a five-line `NSAlert` in the `.mm`. The template's
`nbFunc = 2` becomes 6 because three rows are added, one per part of the API the
template never reaches:

| Row | Caption | Shortcut | What it proves |
|---|---|---|---|
| 0 | `Hello Notepad++` | — | the template's command: `NPPM_MENUCOMMAND` + `NPPM_GETCURRENTSCINTILLA` + `SCI_SETTEXT` |
| 1 | `Hello (with dialog)` | — | the one platform call (`MessageBox` → `NSAlert`) |
| 2 | — | — | the `NULL` caption row → a separator, counted in `nbFunc` but not in `commandCount()` |
| 3 | `&Document Info` | ⌥⇧⌘D | the host queries + `NPPM_GETNPPVERSION` + `SCI_GETLINECOUNT`/`SCI_GETTEXT`, summarized into `STATUSBAR_DOC_TYPE` |
| 4 | `&Caret Watcher` | ⌥⇧⌘C | `NPPM_SETMENUITEMCHECK` both ways, `SCI_MARKERDEFINE`/`SCI_MARKERADD`/`SCI_SETMARGINMASKN`, and the `SCN_UPDATEUI` readout into `STATUSBAR_CUR_POS`; its `_init2Check` comes from the settings file |
| 5 | `&Write Config File` | ⌥⇧⌘W | the two-call `NPPM_GETPLUGINSCONFIGDIR` (+ `NPPM_GETPLUGINHOMEPATH`) and the `NppSamplePlugin.ini` round-trip |

`nbFunc = 6`, `commandCount() == 5`, and the ids the host hands out are
`ID_PLUGINS_CMD+0..4` = 22000…22004 — the ids the harness asserts on. `getName()`
answers `Notepad++ Sample Plugin` while the module is `NppSamplePlugin.bundle`, on
purpose: the popup title comes from the name (`PluginsManager.cpp:581`) and Debug
Info + `NPPM_MSGTOPLUGIN` from the module (`:836-849`, `:757-789`), and MIME Tools
is the reference's own example of the two differing. `MARKETING_VERSION 1.0.0`
stamps `CFBundleShortVersionString`, which is what the Debug Info list reads, so
the plugin's line is `\r\n    NppSamplePlugin (1.0.0)`.

**The settings file is the plugin's, not the host's.** `NppSamplePlugin.ini`
lands in the folder `NPPM_GETPLUGINSCONFIGDIR` names, written from the
write-command, from `NPPN_SHUTDOWN` and from the bundle's destructor (the host's
unload path and its shutdown notification have no guaranteed order, so a plugin
that wants its state saved has to write from both). Its first two lines are the
two answers the host gave — `# config dir :` and `# plugin home:` — which is how
the harness proves the two-call message without a debugger, and below them
`runs=` and `watcher=`. `watcher=` is what `_init2Check` reads at `setInfo`, so
the tick the user left on comes back on the next launch — the row-check behaviour
the reference has and the port had never been made to demonstrate.

**Two Darwin authoring traps, found the hard way and documented in the source.**
(1) In a *wide* format string `%s` takes a `char*`, so `swprintf(buf, n, L"path:
%s", dir.c_str())` with a `wstring` reads garbage: the portable form is `%ls`.
(2) A character the C locale cannot encode — an em dash in a status-bar format
string — makes `swprintf` **fail and leave the buffer empty**, with no
diagnostic; the plugin's host-facing format strings stay ASCII and the port does
not call `setlocale` for them. Both are in `PluginDefinition.cpp` as comments
where an author will hit them, and in `docs/PLATFORM_MAPPING.md`.

**Four host bugs the sample exposed.** A fixture that the test itself stages
cannot find any of these, because in every case the fixture and the real thing
differ in *history*, not in code:

1. **A plugin check outlived its plugin.** The port kept the ticks in a set keyed
   by command id, so unloading a plugin left `_init2Check` drawn on
   `ID_PLUGINS_CMD`, which the *next* plugin to load is handed. On Windows that
   state is unrepresentable: the tick is a bit in the plugin's own submenu, and
   the submenu dies with it (`NppBigSwitch.cpp:3301-3306`). `-setPluginsManager:`
   and `-runPluginsMenuModelPass` now empty the store
   (`-resetPluginMenuChecksForRebuiltMenu`).
2. **The plugin's notification relay ran before the host's own pass.** The
   reference's `WM_NOTIFY` tail handles the codes it cares about *first* and hands
   the struct to `_pluginsManager.notify` only afterwards
   (`NppBigSwitch.cpp:2468-2481`), so an `NPPM_SETSTATUSBAR` from an
   `SCN_UPDATEUI` handler lands **on top of** the host's `updateStatusBar`
   (`NppNotification.cpp:499-502`). The port's relay sat above the app-level hop,
   so the host's `Ln: 1  Col: 1  Pos: 1` won and the caret watcher looked broken.
   `-[NppEditorView notification:]` now posts the hop and relays after it, and the
   p66 check asserts the plugin is the **last** writer.
3. **The shortcuts chapter dropped a plugin's own shortcuts.** The port's re-run
   seam in `Parameters.cpp` cleared `_pluginCommands` and `_pluginCustomizedCmds`
   on every pass. The reference's `load()` touches neither
   (`Parameters.cpp:1675-1729`): those rows are the host's registrations, appended
   by `initMenu`/`addInMenuFromPMIndex` (`PluginsManager.cpp:596-600`), and the
   chapter only ever *replays* a saved override onto an existing row. Clearing
   them meant that after any later `load()` — the Phase-44 suite does exactly that
   — a plugin's `ShortcutKey` rows, its Shortcut Editor rows and its menu
   accelerators were gone. That is why `port-submenu.png` now shows ⌥⇧⌘D/C/W where
   it used to show nothing.
4. **The Phase-64 suite left what it borrowed.** Its fixture registered three rows
   on `ID_PLUGINS_CMD+0..2` and never gave them back, so every later phase saw the
   ids taken and the next plugin's rows shifted. It now saves and restores
   `getPluginCommandList()`, re-runs `NppAcceleratorUpdate()` and asserts the ids
   are free and the fixture's tick is gone.

**The harness (`qa/phase66/run.sh`) is the install test.** It refuses to start
while a port instance is running, snapshots the user's plugin tree and
`session.xml`, copies the built bundle into `<userPath>/plugins` the way an author
does, launches once per mode (10: `menu`, `submenu`, `hello`, `docinfo`, `watch`,
`watchcheck`, `dialog`, `config`, `watchconfig`, `restored`), photographs what the
mode leaves on screen, asserts the `.ini` round-trip between the launches
(`runs=1, watcher=0` → `runs=2, watcher=1` → the tick restored), then uninstalls
and **refuses to call the run good unless both snapshots match**. It also proves
what the parity rule costs: the reference's plugins are `.dll`s under CrossOver,
so **no reference install is possible** — the reference shots for this phase are
the popup's shape and order only, taken from the live Windows instance, and the
plugin's behaviour is proved against the reference's *source*, not its binary.

**`NPP_QA_SKIP_SELFTEST=1` — the discovery that made the shots honest.** With the
suite running, the caret watcher looked broken in every screenshot even though the
host logic was right: the suite exercises the exit path, `NPPN_SHUTDOWN` sets the
reference's one-way `_noMoreNotification` latch (`PluginsManager.cpp:726-730`),
and from that moment the process delivers nothing to any plugin — including the
`SCN_UPDATEUI` the watcher lives on. A real user's session never has that history,
so the harness launches with the suite skipped (the gate is at the one
`-runEditorSelfTests` call site) and the suite is verified by the plain launches
instead. This is a phase-66-shaped trap for every later plugin phase.

**Suite: 199 / 159 / 3089 checks, 0 FAILED.** `-runPhase66SelfTests:` loads the
same package through the real loader on a throwaway root with a redirected plugin
Config dir and proves: the six exports and the `isUnicode` gate, the table
(`nbFunc = 6`, five rows, the separator at index 2), the ids and the `⌥⇧⌘`
accelerators, `hello()`'s new document and text, `Document Info`'s summary string,
the marker/margin pair the watcher sets and clears, the check going both ways
through `NPPM_SETMENUITEMCHECK` **with lParam honoured in both directions**, the
live `SCN_UPDATEUI` through the editor's own bridge *and* the last-writer
ordering, `NPPM_MSGTOPLUGIN` in both directions (matched by `_moduleName`, the
callee's return ignored, an unknown module FALSE), the `.ini` written on the
command, on `NPPN_SHUTDOWN` (which also clears the row's own check — the host
never unchecks for a plugin) and on `dlclose`, and the `_init2Check` restore.

**Disk:** nothing is left behind — the harness removes the package and
`NppSamplePlugin.ini`, and the run ends with the plugin tree identical to the
snapshot (`plugins/config/nppPluginList.json`, md5
`bcedd8514db0893d9cf0cbc4db82628d`). **Disclosure:** early in the phase a hung
modal from a suite run did reach the user's app data before the QA hook learned to
stop the snapshot timer; two snapshot backups (`backup/new 3@2026-12-06_164254`,
`…_164613`) and the stale `<File filename="new 3">` entry they had added to
`session.xml` (and to `session.xml.inCaseOfCorruption.bak`) were removed by hand.
`session.xml` is therefore **`9ddb06b81f20904cfaf38951420fadd9`**, not the
`bdf977cddd445a9f3af90301c606c847` the Phase-65 entry recorded; every run since
has verified it unchanged. The two empty folders `plugins/config/HelloWindows` and
`…/RelayWindows` (dated 2026-11-18) predate this phase and were left alone. The
reference repo stays read-only, the reference `notepad++.exe` document-clean, and
the printer queue **empty** — no mode of this phase can reach `IDM_FILE_PRINTNOW`.

**Decisions locked:** the sample follows the **upstream template**, not a
port-invented demo — a reader comparing folders should find the same four steps
and the same two demo commands; the three extra rows are additive and marked as
the port's addition; the sample's shortcuts are **⌥⇧⌘** + D/C/W, because the
template ships no shortcuts at all (`setCommand(0, TEXT("Hello Notepad++"), hello,
NULL, false)`) and the first letters an author reaches for are taken — `Ctrl+Alt+S`
is Save As and `Ctrl+Alt+I` is Find Increment in the reference's own table, which is
the kind of thing a migration guide has to say out loud (Phase 67); the plugin
clears its own row check on `NPPN_SHUTDOWN` because the host keeps the menu alive
until every plugin is unloaded, and a check drawn for a feature that has just
stopped is a lie on screen — while the **host** independently empties the store
whenever the popup is rebuilt, because a host cannot rely on a plugin being
well-behaved; the `_pluginCommands` vectors are the one accumulator in the
shortcuts chapter the port does **not** clear, with the reference's `load()` cited
at the seam; the plugin relay goes **after** the host's hop because that is the
reference's order and because plugins that write the status bar depend on it; and
the QA launches skip the suite for the latch reason above.

**Known gaps (by design):** the sample is a C++ plugin with one `.mm` — it uses no
dialog of its own, so the plugin-side dialog plumbing (`NPPM_ALLOCATECMDID` inside
a modal, the `WM_NOTIFY` of a plugin-owned window) stays as Phase 64 left it; the
plugin's `NPPM_MSGTOPLUGIN` server answers one private id only; the `.ini` is a
flat `key=value` file, the template's own shape, not the reference's `IniFile`
class; and `NPP_QA_SKIP_SELFTEST` is a QA-only seam — a plain launch still runs
all 3089 checks.

---

## Phase 67 — The migration guide, and the Windows-idiom plugin that proves it ✅ (2026-12-06)

**Scope:** the last document of the plugin block, and the only one whose readers
are not the port's maintainers. `docs/PLUGIN_MIGRATION.md` answers one question:
**what has to change in a Windows plugin that already works?** Phase 62-66 built
and proved the host and the native authoring path; this phase is the other road in
— someone with a `.dll` project, a `DllMain` and twenty `::SendMessage` call sites.
A guide like this is easy to write and easy to be wrong in, so the phase's real
deliverable is a **second plugin**: `TestFixtures/plugins-winstyle/` is written the
way a Windows plugin is written and carried over with only the edits the guide
lists, and every section below is a claim that bundle, the suite and the harness
execute. Zero reference screenshots were needed or taken: the guide's subject is a
plugin's source, and the port's own rendering is what the harness photographs.

**The opt-in name layer (`NppCore/include/wincompat/`) is what lets the source keep
its first three lines.** `windows.h` answers the decorations (`__cdecl`,
`__stdcall`, `WINAPI`, `__declspec(x)`, the SAL annotations) as nothing at all, the
message scalars (`HWND` → `void*`, `UINT`, `DWORD`, `WPARAM`, `LPARAM`, `LRESULT`,
`BOOL` with `TRUE`/`FALSE`), `TCHAR` = `wchar_t` with `TEXT(x)` → `L##x`,
`MAX_PATH`, `WM_USER`/`WM_COMMAND`, and four pure helpers — `lstrcpy`/`lstrlen`/
`lstrcat`/`lstrcmp` are exactly the `wcscpy`/`wcslen`/`wcscat`/`wcscmp` that a
Unicode Windows build maps them to. `PluginInterface.h` and `Notepad_plus_msgs.h`
are aliases for the port's own `NppPluginInterface.h` and `NppNotepadPlusMsgs.h`,
plus the six `extern "C"` declarations the reference's file carries and the three
left-over enums (`ExternalLexerAutoIndentMode`, `winVer`, `Platform`). The layer is
opt-in **by construction** — only a target that puts the directory on its search
path sees it, which for the whole build tree is exactly one target — and it refuses
three things on purpose: **no Win32 function** (so `MessageBox`, `SetTimer`,
`GetModuleFileName`, `LoadLibrary`, `_tfopen`, `ShellExecute` … stop the build at
the name, and §5.8's table maps it — the migration surface enumerated by the
compiler instead of by a grep the author might get wrong), **no `WM_*` the port does
not deliver** (a `case WM_TIMER:` that compiles and can never fire is a silent bug,
so the name stays undefined and §6 lists the truth), and **no `lstrcmpi`** (Win32's
is a linguistic, locale-dependent compare; `wcscasecmp` only approximates it, so the
name stays undefined and the author decides).

**The fixture is the guide's proof, and its only special build setting is that
header path.** `NppWinStylePlugin` is a `type: bundle` target with
`HEADER_SEARCH_PATHS: $(SRCROOT)/NppCore/include/wincompat` first,
`MARKETING_VERSION 2.0.0`, `link: false, embed: false` on the app dependency — the
same rule the two earlier plugin targets use. Its source is Windows idiom
throughout, and the migration steps are numbered in it: **STEP A** the three
includes, unchanged; **STEP B** the `::SendMessage` seam — a three-line global
`SendMessage()` forwarding to `NppData::_sendMessage`, which is what lets the `::`
spelling and every existing call site keep working, for the host handle *and* the
two view handles; **STEP C** the `DllMain` pair behind the plugin's own `_WIN32`
guard, with the `#else` half a `constructor`/`destructor` pair and the
`DLL_PROCESS_*` vocabulary deliberately *not* faked (a `DllMain` that compiles and
is never called is the worst possible migration outcome); **STEP D** the six exports
under `extern "C"` with `__declspec(dllexport)` as the no-op macro and no `.def`
file; **STEP E** the paths — the two-call `NPPM_GETPLUGINSCONFIGDIR`, `/`
separators, and a checked `wcstombs` for the C library; **STEP F** the format
strings (`%ls`, ASCII-only, return value checked); **STEP G** the byte-based
`SCI_*` payload. Four rows, three commands + the `NULL` separator at index 1,
`⌥⇧⌘K`/`⌥⇧⌘Q`, and a settings file that reports its own counters, because the app
never links a plugin and cannot read its globals.

**Two bugs came out of the fixture, one in it and one in the host.**

* **The fixture's `SCI_SETTEXT` passed a wide buffer.** It compiled, and the
  document came back containing the single character `N` — Scintilla read the
  `wchar_t` array as bytes and stopped at the first NUL. That is not a port quirk:
  the template's own comment on the same line says `Scintilla control has no
  Unicode mode, so we use (char *) here`. The fix is `STEP G` (convert to UTF-8),
  the guide's §5.7 is the rule (`NPPM_*` payloads are `wchar_t*`, `SCI_*` payloads
  are UTF-8 `char*`), and the way it was found in one run instead of one suite run
  per guess is §13's third level: a 60-line standalone host that `dlopen`s the
  bundle and drives it with a logging `_sendMessage` stub.
* **The host drew status-bar part text unclipped.** The reference hands `DrawText`
  the part rect with `borders.between` added to the left and `borders.vertical`
  taken off the right (`StatusBar.cpp:125-128`, `:156`) and `DrawText` clips to it,
  so a plugin writing a long sentence to `STATUSBAR_DOC_TYPE` is truncated by its
  field. The port used `drawAtPoint:` with no clip, so the text ran over the
  neighbouring parts — visible in this phase's first `port-hello.png`, and in
  Phase 66's `port-docinfo.png` as first shot, i.e. a real 1:1 gap that had been on
  screen since the status bar was ported and had simply never been photographed with
  long text. `NppStatusBarView`'s `drawRect:` now clips each part to the same inset,
  and both shots were re-taken to show it (`qa/phase67/port-hello.png`,
  `qa/phase66/port-docinfo.png`).

**The suite gained 35 `p67:` checks** (3089 → 3124) that load the built bundle
through the real loader on a throwaway root with both host folders redirected, and
assert what the guide claims: the six `__declspec(dllexport)` exports resolve with
no load complaint; a `TEXT()` name arrives intact; `nbFunc` counts the separator
while the flat list does not — and the flat list is filled by the **menu pass**, not
by the load, so it is provably empty before it; the ids are `ID_PLUGINS_CMD`-based
with the separator skipped; the `ShortcutKey{Ctrl,Alt,Shift,'K'}` is stored
unchanged and renders ⌘⌥⇧K, while a row with a null `_pShKey` still registers
without one; the seam drives `NPPM_MENUCOMMAND` **and** `SCI_SETTEXT` on the view
handle; `NPPN_READY` and a two-broadcast `NPPN_BUFFERACTIVATED` delta both run; both
host paths survive the UTF-8 conversion and land in the file; `NPPM_MSGTOPLUGIN`
reaches the right `messageProc` and fills the `void*` back, an unknown module name
answers FALSE without calling anyone, a self-send is delivered (the host does not
skip the sender), an un-answered `NPPM_*` arrives on the broadcast tail, and a fresh
`NPPM_ALLOCATECMDID` id comes back as `WM_COMMAND` 0x0111; and the destructor runs
on unload while the next `dlopen` + `setInfo` reads the file back.

**`qa/phase67/run.sh` (7 modes) is the install test** — the Phase-66 pattern, with
the two rules that harness needs: `NPP_QA_SKIP_SELFTEST=1` (the suite's
`NPPN_SHUTDOWN` latches the host for the rest of the process) and the snapshot timer
stopped before a dirty document is left on screen. It installs the built bundle into
the real `<userPath>/plugins`, shoots `menu`, `submenu`, `ready`, `hello`, `ping`,
`config`, `config2`, and checks the settings file **across** launches — `runs=1` then
`runs=2`, with the `# config dir :` and `# plugin home:` lines naming the user's real
paths — then uninstalls and refuses to pass unless the plugin tree and `session.xml`
are byte-identical to the snapshots it took first. `qa/phase67/README.md` documents
the modes and the file.

**Facts this phase pinned down, four of them worth stating because they are traps:**
`PluginCommand::_funcID` is the plugin's **row index**, not the command id
(`PluginsManager.cpp:589` passes `j`), so `runPluginCommand(i)` takes the flat
command index while `runPluginCommand(name, id)` takes the row — two live
addressing schemes, one call apart, and the harness uses the second while the suite
uses the first; the `dlsym` order is `isUnicode` → `setInfo` → `getName` →
`beNotified` → `messageProc` → `getFuncsArray` and **all six are required**; the
reference's taken `Ctrl+Alt` letters are S, U, I, B, F, R, L, Space, Enter and F3
(`Parameters.cpp`, the rows with both `_isCtrl` and `_isAlt`), which is why the
sample and the fixture reach for `Ctrl+Alt+Shift` instead; and `NPPN_READY` is 1001,
not 1002 — the mistake the standalone host made before the fixture did.

**Decisions locked:** the guide is its own document (`docs/PLUGIN_MIGRATION.md`),
not another section of `PLUGIN_API.md`, because its reader starts from working
Windows code and needs "what changes", not "what is"; the migration layer is a
**name** layer only — the port's standing rule against behaviour shims means the
compiler must enumerate the real surface, so a Win32 call is an error, not a
mapping; the fixture lives under `TestFixtures/` because it is a test subject, while
`SamplePlugin/` stays the folder an author copies, so the two roads in are never
confused; the fixture keeps its `DllMain` under `#ifdef _WIN32` rather than deleting
it, because the guide's argument is the diff; the guide states the taken letters and
the no-answer list explicitly (§9, §14) rather than implying the API is uniform; and
this phase used **no** reference screenshots — nothing in it is a UI question, and
the CrossOver instance was left untouched.

**Verification:** build clean (`** BUILD SUCCEEDED **`, no new warnings) · suite
`NppCore ALL 199 ✅` / `NppBuffer ALL 159 ✅` / `NppEditorView ALL 3124 ✅`, 0 FAILED,
stable across the runs · `qa/phase67/run.sh` green end to end (install → 7 shots →
`.ini` `runs=1`→`runs=2` + both host paths → uninstall → plugin tree identical,
`session.xml` `9ddb06b81f20904cfaf38951420fadd9` unchanged) · Phase 66's harness
re-run after the status-bar clip, all 10 modes green · no port process left running
· the reference repo's `git status` clean · the printer queue empty (no mode of this
phase reaches `IDM_FILE_PRINTNOW`, and the Brother stays untouched).


## Phase 68 — The command line, the single instance, and the four roads a file takes in ✅ (2026-12-07)

**Scope:** the two planned phases (68 = single-instance + open-with + drag-drop,
69 = the command-line interface) turned out to be one body of work. A second instance
of Notepad++ hands over nothing but its command line — `COPYDATA_PARAMS`,
`COPYDATA_FULL_CMDLINE`, `COPYDATA_FILENAMESW` — so porting the handoff without the
parser means porting a wire with no payload, and porting the parser without the handoff
means flags that only the first process can ever see. Both rows are ✅ now, and the
phase is named after what they add up to: **the way a file gets into this application**.

**The four roads.** Every one of them ends in the reference's
`Notepad_plus::loadCommandlineParams` (`Notepad_plus.cpp:7104-7200`), which is the point
of the whole design and the reason `-ro`, `-l`, `-udl=`, `-n`, `-c`, `-p`, `-r`,
`-monitor`, `-openSession` and `-openFoldersAsWorkspace` mean the same thing whichever
way the file arrived:

1. **the boot command line** — `main.mm` is now the `WinMain` port end to end (the mutex,
   the parse, the module/user directories, the `load()`, the silent modes' forced
   multi-instance, the file list, `chdir`, the hand-off attempt, `nppSetBootCmdLine`), and
   `consumeBootCmdLineFileList` is the `Notepad_plus_Window::init:192-456` half: the
   hidden-window rule, the files, `-loadingTime`, `--help`, then the two silent modes;
2. **a second instance's handoff** — the sender sends restore, the DTO, the raw command
   line and the file list in that order and exits 0 without a window; the receiver runs
   `handleHandoffTag:payload:` per confirmed message;
3. **Launch Services on a running app** — `application:openURLs:` and the reopen path,
   which on macOS is what a double-click is; there is no second process to hand off from,
   so `openFileNamesViaCmdLinePath:` builds the DTO the parser would have built;
4. **a drag** — `dropURLs:intoView:`, which was already the `dropFiles` port (Phase 19/43)
   and gained this phase its window-chrome entry point and its batch semantics.

**The wire.** `CreateMutex` + `ERROR_ALREADY_EXISTS` becomes a `flock` on
`<instanceDir>/nppInstance.lock`; `FindWindow` + `WM_COPYDATA` becomes an `AF_UNIX`
`SOCK_STREAM` at `<instanceDir>/nppInstance.sock`, one connection per handoff, each
message a frame of `"NPPC" + u64 dwData + u32 cbData + bytes`. What the reference does
with its window procedure, the port does with the socket credentials and a hash: the peer
must be **another copy of this binary** (`getpeereid` + `LOCAL_PEERPID` + `proc_pidpath`,
the counterpart of `GetModuleFileNameEx` + `IsSameFile` + the integrity-level test), then
SHA-256 over `(dwData, cbData, bytes)` is written back as the challenge and the sender's
`NPP_CONFIRM_MAGIC` is waited for exactly 1000 ms — the reference's
"we will wait for the response NPP_CONFIRM_MAGIC for 1 second, then we will give up and
ignore the data". No ack, nothing is dispatched. Two frames are read and ignored because
the reference's switch does: a `NPP_COPYDATA_CONFIRM` arriving *at* us, and a payload of
zero length. One tag is the port's own, `COPYDATA_RESTORE = 4`, because
`IsZoomed`/`IsIconic`/`SetForegroundWindow` cannot cross a process boundary: the sender
asks, the receiver performs the same three steps.

Two things about the folder are load-bearing. It is `<Application Support>`, **not**
`<userPath>`: the reference's named kernel object does not move when `-settingsDir=`
moves the settings folder, so two settings dirs must not mean two instances. And a QA run
is isolated by default (`NPP_QA_INSTANCE_DIR`, else `$TMPDIR/nppInstance-qa-<uid>`),
because a harness that took the real lock would hand its files to the Notepad++ the user
is working in — or take the lock out from under it.

**The parser.** `nppParseCmdLine` runs `winmain.cpp:743-835` in the reference's order,
and the order is the feature: `isInList` erases what it matches, so a flag never opens as
a document; the value flags run before the numbered ones, per the reference's own comment;
`-l` runs before `-L`. The quirks the shape produces are ported as behaviour, with a check
each: `-l"SQL"` is **two** tokens, so the flag has no value and both halves become file
names; `-LC++` is read as a locale code called `c++`, matches nothing, and is eaten either
way, so nothing opens; a bare `-c` or `-settingsDir=` is not consumed and opens as a file
called `-c`; `-Ro` is a file name, because the flag table is case-sensitive; `-lC++` answers
`L_TEXT`, because `getLangIDFromStr` compares against the table's internal names and an
unknown language is Normal Text, not "no language".

**Six bugs, five of them pre-existing.** This phase is the first time the command-line
paths ran in a real launch, and that found things:

1. `nppGetFullPathName` (Phase 31) prepended the CWD for relative input but then asked
   the **original** string whether it was absolute, so `relative.txt` came back as
   `Users/me/relative.txt` — a path that resolves to nothing. `GetFullPathName` always
   answers an absolute path. Caught by the parser's `nppQuotedFileNames` check.
2. `openFileNamesViaCmdLinePath:` built its `CmdLineParamsDTO` from the struct's own
   defaults, which are `0/0/0` for line/column/position — and the loader's jump test is
   `lineNumber >= 0 || positionNumber >= 0`. Every double-clicked file would have had its
   caret moved to position 0. The parser's answer for "the flag was not there" is `-1`
   (`winmain.cpp:295`), and that is what the DTO has to carry.
3. `TheFirstOne` was `acquire()`'s bool, so a lock file that could not be created (missing
   folder, no permission) made the process the **second** instance: it would look for a
   first instance that did not exist, fail, and log its way to a window. The reference
   asks about one error code and nothing else, and so does `main.mm` now.
4. `NPP_QA_INSTANCE_DIR` pointing at a folder nobody had created hit bug 3. The folder is
   made on the way now.
5. the Phase-56 File-Association check assumed the group's seventeen extensions were all
   in the "not registered" list — true until this phase declared them in `Info.plist`. The
   invariant was always the `LB_FINDSTRINGEXACT` partition across both lists, and the check
   now says that.
6. eight suite checks assumed the process had been launched the way it always had been.
   `Notepad++ -nosession` is a legal launch as of this phase, and on the first one the
   Phase-24 session checks and the three Phase-57 Backup-page checks went red — correctly,
   about their own precondition rather than about the code: the save paths are
   `_rememberLastSession && !_isCmdlineNosessionActivated` (`NppBigSwitch.cpp:997` and
   `:3049`) and the Backup page reports `isSnapshotMode()`, the conjunction, so a
   `-nosession` launch really does show the snapshot box off. Both blocks now save the flag,
   pin it for the block and hand it back, the `p24` restore check asserts it came back, and
   `isSnapshotMode()`'s third term — dead code until a flag could reach it — is driven for
   real instead of assumed. A suite that only passes on the launch *it* prefers is not a
   suite; the same rule is why the Phase-68 block gives back every answer it borrows.

Three more were caught in the new code by the harness rather than shipped: `proc_pidpath`
needs the **whole** buffer as its size (asking for `sizeof(buf) - 1` answers 0/ENOMEM for
every pid), the accepted fd inherits `O_NONBLOCK` so `EAGAIN` is a retry and not an error,
and the sender needs `SO_NOSIGPIPE` or a dead first instance kills it.

**What the reference has that the port still does not.** `asNotepad.xml` is a file next to
the exe, not a flag — there is no such folder on macOS and no reason to invent a marker, so
`asNotepadStyle` is a `NppParameters` answer and everything it forces (`-multiInst`,
`-_isNoTab`, `-_isNoSession`, the `/p` `/P` → `-quickPrint` rewrite) is ported and tested.
`-systemtray`, the ghost-typing eggs (`-qn=`/`-qt=`/`-qf=`/`-qSpeed`), the `NPPUACOP_*`
helper modes, `App Paths` and the elevated receiver's `-pluginMessage` blanking are all
**Tier-4**: parsed and consumed — so their arguments never open as documents — and not
implemented. And `-quickPrint`'s print step is refused by policy: the reference's
`IDM_FILE_PRINTNOW` is "no dialog, the default printer, paper out", and this port never
sends a flag-initiated job to a real device. The step is a `printNowHandler` whose default
is "declined + logged", the exit still runs, and a host that wants the print installs the
handler — `qa/phase68/run.sh` does, to a `CGPDFContext`.

**Suite (+112 `p68:` checks, 199/159/3238 — and two older blocks rewired, see finding
6).** The parser is driven with the exact strings
the reference documents; the protocol is driven over `socketpair()` and a private listening
socket with the identity check forced either way, so all three ways of dying are proved:
an untrusted peer never gets as far as the hash, a peer that will not confirm its own bytes
is counted as dropped, and a confirmation that confirms something else is the same no-answer.
The loader runs live — `-ro`, `-l`, `-udl=`, `-n3`, `-n3 -c3`, `-p10`, a position landing
inside a CR-LF pair, `-openFoldersAsWorkspace` opening nothing, `-openSession` applying only
to a single name — and the block gives back everything it borrowed (the boot pair, the
command-line string, the title-bar add, the two silent-mode flags, the `-nosession` gate,
the active view and buffer, the receiver's handler and its three counters), because the
suite runs inside the same process as the user's launch. One `p56:` check was rewritten to
state the invariant it was really testing (see bug 5).

**`qa/phase68/run.sh` (13 modes)** is the part the suite cannot do: a second process that
really exits and really hands over (`handoff`), Launch Services reaching the instance that
is already up (`openurls`), a bare relaunch that restores and opens nothing (`reopen`), a
foreign binary — `foreign_peer.c`, compiled on the spot — writing a **well-formed** frame to
the real socket and getting nothing but `NppIpc: reject:` naming both paths (`foreign`),
`-export=functionList` writing the JSON and quitting itself (`funclist`), `-quickPrint`
declined and `-quickPrint` rendered to a PDF (`quickprint`, `quickprintpdf`), the loading
box and the help dialog shot from their own window rectangles (`loadingtime`, `help`), and
the built `Info.plist` checked against `defExtArray` (`assoc`). Every launch runs with
`NPP_QA_INSTANCE_DIR` in a folder of its own and is `kill -9`ed; the plugin tree and
`session.xml` are snapshotted before and after and must come back identical.

**Decisions locked:** the two phases stay one phase, and the log says so rather than
pretending row 69 arrived on its own; the lock and socket live outside `<userPath>`, because
the reference's mutex is settings-dir independent; `COPYDATA_RESTORE` is added as a fourth
tag rather than dropped, because the alternative is a handoff that silently fails to raise
the window; editor drops are coalesced on the next turn of the main queue rather than
handled per URL, because `Vendor/` must not change and `dropFiles`' rules are batch rules;
the print seam stays a seam with a declining default rather than a real print, on a machine
whose default printer is a real Brother; and the QA markers are behind `NPP_QA_PHASE68` so
an ordinary launch logs nothing extra.

**Verification:** build clean (`** BUILD SUCCEEDED **`, no warnings) · suite
`NppCore ALL 199 ✅` / `NppBuffer ALL 159 ✅` / `NppEditorView ALL 3238 ✅`, 0 FAILED ·
`qa/phase68/run.sh` green end to end, all 13 modes, plugin tree identical and
`session.xml` `9ddb06b81f20904cfaf38951420fadd9` unchanged · `qa/phase67/run.sh` and
`qa/phase66/run.sh` re-run green after the phase's changes · the printer queue empty
throughout (the only `-quickPrint` runs are the harness's, and one of them renders to a
PDF) · no port process left running · the reference repo's `git status` clean · **zero
reference screenshots** — nothing here is a pixel question, and the CrossOver instance was
not touched.


## Phase 70 — The menu-bar icon and the Services verb ✅ (2026-12-07)

**Scope:** the phase row promised "Finder/Services/Quick Look/Status-bar-item
integration", and the reference turned out to contain half of it. `NppShell` — the
COM shell extension that put "Edit with Notepad++" in the Finder-equivalent context
menu, plus the Quick Look thumbnail provider — was **deleted upstream in `2bcc32cb9`**,
so there is no code to port there and the phase says so (Tier-4). What is alive in the
reference is the other half, and it is the older and stranger of the two:
`trayIconControler` (`PowerEditor/src/WinControls/TrayIcon/trayIconControler.cpp`, 4 methods, 128 lines) and
the six places that call it. That is what this phase ports, and it turns a preference
that has been stored since Phase 12 into behaviour: `GUIConfig name="TrayIcon"` used to
round-trip through `config.xml` and drive nothing.

**The tray object.** `Sources/App/NppStatusItemController.{h,mm}` is the port of
`trayIconControler`, method for method: `addIcon`/`removeIcon` (`Shell_NotifyIcon`
`NIM_ADD`/`NIM_DELETE` → `NSStatusBar.systemStatusBar` + `NSStatusItem`), `setIcon`
(`loadTrayIcon`'s `LR_LOADFROMFILE` of `SysTrayIcon.ico` → the bundle's
`SysTrayIconTemplate`, template-rendered so it follows the menu bar's light/dark),
`setTooltip` and `isInTray`. The reference's tooltip is the empty string —
`setTooltipText(L"")` (`Notepad_plus.cpp:523`) — and the port keeps that quirk exactly:
the item has no `accessibilityLabel` text either, which is why the harness reads the
item's *count* rather than its title.

The three clicks are the whole class on Windows (`WM_LBUTTONUP` restores, `WM_MBUTTONUP`
is "New and Paste", `WM_RBUTTONUP` is `TrackPopupMenu`), and getting them was most of
this phase, because an `NSStatusItem` button is not a window proc:

* **the left button** is the button's own action, restricted with
  `-sendActionOn:NSEventMaskLeftMouseUp` so it fires on mouse-up like `WM_LBUTTONUP`.
  The mask is an `NSEventMask`, not an `NSEventType` — the first version passed an event
  type and the click fired on *mouse-down*, which is measurable but not what the
  reference does.
* **the right and middle buttons never reach a status item's action.** AppKit's
  `NSStatusBarButton` only ever sends its action for the left button. They come from a
  `+[NSEvent addLocalMonitorForEventsMatchingMask:handler:]` installed when the icon is
  added and removed when it is taken away, scoped to `event.window == statusItem.button.window`
  so a right click anywhere else in the app is left alone.
* **macOS opens menus on mouse-down**, the reference on `WM_RBUTTONUP`. Tier-2: the
  popup is put up from the monitor's mouse-down, because by mouse-up AppKit has already
  decided the click was unhandled.

**The popup is never attached.** `statusItem.menu = menu` would be the obvious macOS
shape and it breaks the port: an item with a menu swallows every click, so the left and
middle roads would die. `showTrayMenu` therefore builds the menu (`IDR_SYSTRAYPOPUP_MENU`,
`Notepad_plus.rc:1374-1387`, eight rows) and puts it up with
`-[NSMenu popUpMenuPositioningItem:atLocation:inView:]` at the button's bottom-left —
the `TrackPopupMenu` + `TPM_LEFTALIGN` twin, modal, and anchored to the *item* rather
than to the cursor, because a status item's menu cannot be torn loose to a point
(Tier-2). It also has to run the builder block first: the reference's `LoadMenu` +
`changeLangTrayIconContexMenu` run inside `WM_RBUTTONUP`, at the showing, and a version
of this file that showed a menu nobody had filled put up nothing at all and returned
immediately. `TrayMenuLangTarget` is the port's `changeLangTrayIconContexMenu`
(`localization.cpp:610-634`) and is wired through the same path.

**The two buttons.** Yellow is `SC_MINIMIZE`, red is `WM_CLOSE`, and the tray's whole
contract is what the two do under the four `sta_*` states (`NppBigSwitch.cpp:3118-3145`,
`Notepad_plus_Window.cpp:137-139`/`:203-208`):

| `TrayIcon` | yellow | red |
|---|---|---|
| `no` / `0` (`sta_none`, the factory value) | minimize | quit |
| `yes` / `1` (`sta_minimize`) | **hide** | quit |
| `2` (`sta_close`) | minimize | **hide** |
| `3` (`sta_minimize_close`) | **hide** | **hide** |

`NppMainWindow`'s `miniaturizeOverride` is what lets the yellow button be intercepted at
all, and the three seams — `hideToTrayHandler`, `showFromTrayHandler`,
`postCloseMessageHandler` — are the only reason the tray code lives on the dispatcher
instead of in AppKit: everything else (`isInTray`, the hidden-dialogue list, the
`sta_*` switch) is dispatcher state.

**The Dock tile is the taskbar button.** `SW_HIDE` on Windows takes the window *and* its
taskbar button; here that button is the Dock tile, so "hidden" is two things at once:
`orderOut:` and `NSApplicationActivationPolicyAccessory`. Restoring is `.regular`,
`activateIgnoringOtherApps:` and `makeKeyAndOrderFront:`. Tier-2, and the harness reads
exactly those two facts from outside: `count of windows` (0 when hidden) and
`background only` (true when hidden).

**`-systemtray`, and the icon that never goes away.** `Notepad_plus_Window::init` creates
the frame with `showCmd = SW_HIDE` when `-systemtray` was given and then takes the second
of its three `trayIconControler` sites — the only one that *adds* immediately
(`:203-208`) — instead of calling `ShowWindow`. `addTrayIconForPrelaunch` is that branch,
and `isPrelaunch` is why every later restore keeps the icon: `NppBigSwitch.cpp:3189` and
`NppIO.cpp:324`/`:496` all guard the `doTrayIcon(REMOVE)` with `if (!isPrelaunch())`.
Phase 68 parked `-systemtray` as Tier-4; it is Tier-2 now, and it is genuinely useful —
`-systemtray file.txt` boots invisible and shows the file the moment it is opened, which
is `doOpen`'s own unhide, not a special case.

**`doOpen` shows the window, on both branches.** `NppIO.cpp:319-328` (the "I already have
this document" branch) and `:491-500` (the "I just loaded it" branch) each call
`ShowWindow(SW_SHOW)` + the conditional `doTrayIcon(REMOVE)` + `WM_SIZE`, and neither
calls `restoreMinimizeDialogs()` or `showFloatingContainers(true)` — which is the
reference's asymmetry against the popup's own handlers (`NppCommands.cpp:4229-4231`) and
the reason handing a hidden instance a file is enough to see it. The port's
`showWindowFromOpen` is deliberately a different method from `showWindowFromTray` for
that reason. The two branches are not equally reachable, and the difference is a genuine
reference quirk that the suite now pins: the dedup in front of the first branch is
`FileManager::getBufferFromName`, which answers a buffer only when
`_referees[0]->isVisible()` (`Buffer.cpp:2562`) and `Window::isVisible()` is
`::IsWindowVisible` (`Window.h:85-87`) — false for a child of a hidden window. So a
hidden instance **cannot recognise a document it already has**: the same file arrives as
a second buffer, and the found-buffer branch only runs in the state the popup's own show
rows leave behind (window visible, icon still on the bar). Ported, not corrected.

**`minimizeDialogs` / `restoreMinimizeDialogs`** (`Notepad_plus.cpp:8688-8714`) run over
the reference's ordered list minus `_aboutDlg`, and they keep the upstream bug verbatim:
**the SHA-1 and SHA-512 dialogs are not in the list**, so a hide with one of them open
does not bring it back. Ten dialog headers gained a `window` accessor so the list can be
walked; the tray's own rows bypass `validateMenuItem:`, like `TrackPopupMenu`'s command
ids do.

**The Services verb is the shell extension's macOS half.** The extension's whole
behaviour was one command line, `"<exe>" "%1"`, so the port declares one verb —
**Edit with Notepad++** — taking `public.file-url` / `public.item` (multi-selection), and
routes it to `openFileNamesViaCmdLinePath:road:@"services"`, which is Phase 68's door and
therefore honours `-ro`, `-n`, `-c` and friends exactly as a second instance's handoff
does. `NSUpdateDynamicServices()` runs at boot, and `pbs -dump_pboard` shows exactly one
registration for `org.notepadpp.macos`. **Delivery is not verifiable on this machine**:
`NSPerformService` answers `YES` and the pasteboard server then reports *"Application
org.notepadpp.macos never opened its Services port before the timeout"* — for a control
app built by hand in the same session too, so the boundary is the environment. The mode
asserts the registration; the suite asserts the in-process half (the selector, the
pasteboard reading, the empty-pasteboard case, the road it lands on).

**`kRegExtGroups` could not hold the reference's own list.** The File Association
table's dimensions (10 groups × 4 names × 16 chars) truncated the 76-extension
`defExtArray` Phase 68 read, so the page silently dropped extensions and
`CFBundleDocumentTypes` disagreed with it. Now 10 × 28 × 18 with a non-circular guard,
and `Info.plist` declares 77 unique extensions in 11 types — the harness's `assoc`
check from Phase 68 still passes against it.

**Five defects, all found by verifying at runtime rather than by reading.** Every one of
them is the kind that survives a code review:

1. the boot construction site built the icon with a bare `alloc` instead of
   `_trayIconOrCreate`, so it had no `clickHandler` — the item appeared on the bar and
   answered no click at all (the suite now pins that the dispatcher's icon always
   carries its callback *and* its builder, the reference's two ctor arguments);
2. `showTrayMenu` showed before it built (above);
3. `sendActionOn:` given an event type instead of a mask — the left click fired on
   mouse-down;
4. `applicationShouldTerminateAfterLastWindowClosed:` answered the closing of a **menu**
   window as "the last window closed" and quit a hidden instance — twice, from
   `-[NSApplication(NSWindowCache) _scheduleCheckForTerminateAfterLastWindowClosed…]`.
   `SW_HIDE` keeps the reference's process alive, and here the icon is the only way
   back, so the answer is now NO while the main window is hidden to the tray. Both real
   quit roads go through `postCloseMessage` → `[NSApp terminate:]`, which never consults
   it, so nothing else changed.
5. **The quit tail refreshed the chrome of a process that was already leaving, and that
   crashed.** Every real quit walked out through `quitSessionTail` → `fileCloseAll` →
   `activateBuffer:`, and each activation landed in `viewManagerDidUpdateActiveBuffer:` →
   `updateWindowTitleFromBuffer:`, whose `self.mainWindow` load faulted in `objc_retain` on a
   pointer in no mapped region — the disassembly puts it on the `objc_retainAutoreleasedReturnValue`
   at `-updateWindowTitleFromBuffer:` + 436. Eight reports on 2026-12-07 (09:27, 09:49, 09:50,
   15:08, before the harness ever quit anything, then 16:31, 16:41 and 16:59 twice, once the
   harness started quitting for real instead of being killed). The reference refreshes its title
   at the same point (`notifyBufferActivated` → `setTitle`) and is fine, because its frame is a
   plain `HWND` that outlives the close loop; here the window belongs to a process that is
   already leaving and nothing can observe the title it would set — the same is true of the
   status bar, the toolbar and the Find highlight in that method. So it now returns while
   `_isTerminating` is set, which is invisible and cannot strand a visible window: the Cancel
   road clears `_isTerminating` before showing anything, and it cannot have closed a buffer,
   because `fileCloseAll` prompts for every one before it closes any. Two full harness runs and
   about ten real quits after the guard: no new report. **The wild value itself is still open** —
   it predates this phase, arrives only on this road, and finding it needs a live session under a
   debugger rather than a post-mortem.

**A suite-hygiene family, found by the same runs.** Four blocks (`p50`, `p47`, `p68`,
`p44`) deleted their fixture directory while the buffers that read it were still open.
A buffer in `DOC_DELETED` asks `doCloseOrNot("Keep non existing file")` the next time
anything activates it (`Notepad_plus.cpp:2672`) — and that box is **not** gated by File
Status Auto-Detection, in the reference or here, so the suite stopped there on a modal
nobody could answer, four runs in a row. The blocks now evict before they delete
(`NppSuiteEvictBuffersUnder`, the eviction road the suite's own restore already used),
and the whole suite runs under a default `fileStatusConfirmHandler` seam that answers
what the reference's default button answers (`IDYES`, keep) and logs, so one future
block's leftover is a log line instead of a frozen run. Phase 70's own block learned the
same lesson twice: its `doOpen` section closed buffers with `IDM_FILE_CLOSE` and stopped
at the tray's "New and Paste" dirty `new 4`.

**What the reference has that the port does not.** `WM_TASKBARCREATED` →
`reAddTrayIcon` (Explorer restart) has no macOS trigger, so it is not ported; the tooltip
is the empty string in both; the double-click case does not exist in the reference at all
(there is no `WM_LBUTTONDBLCLK` handler) and was not invented here; Quick Look and a
Finder Sync extension are **Tier-4** because `NppShell` is gone.

**Two things this machine cannot prove, and one defect it did not explain.** Services
*delivery* is unverifiable here: `NSPerformService` answers "Application org.notepadpp.macos
never opened its Services port before the timeout", and it answers the same for a control app
built by hand, so the verb is registered-verified (`pbs -dump_pboard`, the plist, the
selector, the body, and the same `openFileNamesViaCmdLinePath:` road the harness does drive)
rather than end-to-end-verified. A middle click cannot be injected at all — this keyboard has
no middle button, and `kCGSessionEventTap` and `kCGHIDEventTap` both drop
`kCGEventOtherMouse*` — so that mapping is code-verified only. And the wild `self.mainWindow`
behind defect 5 is still open: the guard makes the crash unreachable, it does not say where
the pointer came from. Two further reports from today are one-offs that no current build
reproduces: a `SIGBUS` at 14:23 inside `_runPhase67SelfTests:` (Phase 67's self-tests and
harness have been green since, including on this build) and an `abort` at 15:19 from an
Objective-C exception that escaped an Apple Event handler (`objc_exception_rethrow` →
`__abort_message`, on a road the Phase 68 open-with modes now cover green).

**Suite (+84 `p70:` checks, 199/159/3326).** Thirteen sections: the borrow list, the
`trayIconControler` state machine, the icon's image, the `SC_MINIMIZE`/`SC_CLOSE` truth
table across all four states and `-systemtray`, what a hide does to the window and the
policy and what a restore undoes, `-systemtray`'s forever-icon, the popup's eight rows
and the language seam, the two blocks the controller cannot work without, the
last-window-closed answer, the popup's command bodies (including the four show rows never
removing the icon and "Close Tray Icon" quitting only an invisible instance),
`minimizeDialogs`' list with the SHA omission pinned, `doOpen`'s two unhides with the
`isVisible()` gate's unreachability pinned, the Services verb, and the give-back.
`+1 p50:` check from the eviction fix. Zero modal prompts left anywhere in the suite.

**`qa/phase70/run.sh` (10 modes)** is the part a suite cannot do, and its rule is that
**nothing is taken on the app's word**: the tray item is counted as `menu bar 2` of the
process, the activation policy is read as `background only`, visibility as `count of
windows`, and the clicks are `CGEventPost` events at the coordinates System Events
reports for the item (`1058,4 36×24` here). Modes: the suite itself; the four-row truth
table from the real yellow and red buttons; `-systemtray`'s hidden boot, its popup and
its only quit row; the popup put up while no window exists (the last-window-closed
regression); the popup as a finger opens it, with the two rows whose behaviour the two
implementations agree on; a file handed to a hidden instance; and the Services verb's
registration. Ten shots, the user's plugin tree and `session.xml` md5s identical before
and after, and **zero reference screenshots** — the Windows tray is a `Shell_NotifyIcon`
bubble on a different operating system, and every question here was a behaviour question.
`qa/phase70/README.md` keeps the list of things measuring this taught the port, including
the middle click's non-injectability on this machine (no middle button; both
`kCGSessionEventTap` and `kCGHIDEventTap` drop `kCGEventOtherMouse*`) and why a
timer-shown popup is invisible to `menus of menu bar item 1 of menu bar 2`.

**Decisions locked:** the tray lives on the dispatcher and only window visibility,
activation policy and `WM_CLOSE` are AppDelegate seams; the Dock tile is the taskbar
button and is therefore part of "hidden", not an extra; the popup is never attached to the
item; the reference's quirks (empty tooltip, no double-click, the four show rows keeping
the icon, "Close Tray Icon" needing an invisible window, the SHA dialogs missing from
`minimizeDialogs`, the hidden instance's blind dedup) are ported verbatim and pinned by
checks that say so; Quick Look and Finder Sync stay Tier-4 with `NppShell`'s deletion as
the reason; and **one port instance at a time, zero at the end** became hard constraint 6
of `AGENTS.md`, with the harness's `one_at_a_time` and its `trap … EXIT INT TERM HUP`
as the enforcement — an interrupted run had left a fleet of windows on the user's
desktop, and that is not a thing a phase review is allowed to do twice.

**Verification:** build clean (`** BUILD SUCCEEDED **`, no warnings) · suite
199/159/**3326** three runs in a row, zero prompts, zero failures · `qa/phase70/run.sh`
10/10 modes green, plugin tree `bcedd8514db0893d9cf0cbc4db82628d` and `session.xml`
`9ddb06b81f20904cfaf38951420fadd9` unchanged across it · `qa/phase68`, `qa/phase67` and
`qa/phase66` re-run green (no regression from the Services plist, the extension table or
the tray) · `pbs -dump_pboard` shows one verb for `org.notepadpp.macos` · ten shots under
`qa/phase70/` · the printer queue empty throughout (nothing in this phase can print) ·
zero port processes left running · the reference repo's `git status` clean · **zero
reference screenshots** taken.

---

## Phase 71 — The auto-update mechanism and the crash-safe tail ✅ (2026-12-08)

**Scope:** the row promised "auto-update mechanism + crash recovery / session
restore on abnormal exit". The reference holds two chapters, and the phase ports
both: the **updater roads** (`winmain.cpp:977-994` boot + `:1061-1070` exit,
`launchUpdater` `:430-452`, `buildGupParams` `Parameters.cpp:9526-9561`,
`IDM_UPDATE_NPP`/`IDM_CONFUPDATERPROXY` `NppCommands.cpp:3821-3877`, the
Plugins Admin's staged `wingup` trio, the Help-menu deletion, the
`disableNppAutoUpdate.xml` marker, `NPPM_DISABLEAUTOUPDATE`) and the
**end-session/crash family** (`isEndSessionCritical()` and its gates, the
`WM_ENDSESSION` roads, `doException` + the five catch clauses +
`emergency`/`dumpFiles` `Notepad_plus.cpp:6670-6702`). There is no
`sessionSnapshot`/`doSnapshot` chapter in this reference — verified twice —
so "session restore on abnormal exit" is what the reference itself does: the
session written at every exit, plus the RECOV dumps on a dying one.

**The updater (`NppCore/src/NppUpdater.cpp` + `include/NppUpdater.h`).**
`pathsFrom` is the reference's three-line path pair (the same lines exist in
three reference places); `needsElevation4Access` asks `access(2)` W_OK where
the reference asks the ACL; `checkModule` is the pinned-signature gate — and,
like the reference's `checkModule` returning `true` when `NDEBUG` is
undefined, it is compiled **inside** `#ifdef NDEBUG`, so a Debug build carries
neither the gate nor its Security.framework calls. The spawn is a detached
`posix_spawn` (`POSIX_SPAWN_SETSID` + `addchdir_np` for the helper's cwd) with
argv built through the port's own `parseCommandLine`, so the quoting rules the
reference's `ShellExecute` applies are the port's `:140-147` rules instead —
a quote right after `=` keeps its quotes, which is exactly what the stub in
`qa/phase71` records. `buildGupParams` is verbatim token for token, `-parm64`
on arm64, the pinned Authenticode identity strings kept as the constants they
are in the reference (`-chkCertName=NOTEPAD++`, the `Île-de-France` subject —
which needed `\u00cele`, because a `\x` escape swallows every following hex
digit and `\xccele` would have been U+0CCE), the `-errLogPath` folder being
the Tier-2 counterpart of `%LOCALAPPDATA%\Notepad++`. `launchUpdater` keeps
the date gate (`today < next` sleeps), the interval's make-positive, and the
advance-before-launch order. The shipped default carries **no helper**, so
`_doesExistUpdater=false` and the Help menu loses its two updater rows +
separator (12→9, deleted by index 8,7,7 exactly where the reference's three
`DeleteMenu` calls land).

**The two roads and one placement correction.** The boot road runs in
`main.mm` 8b, under the reference's full condition including
`!isNppAutoUpdateDisabled()` — and the exit road deliberately does *not*
consult that marker, the reference's own asymmetry (`winmain.cpp:991` vs
`:1063`), kept verbatim. The exit road's first draft sat after `[app run]` in
`main.mm`, which the harness's `exitlaunch` mode proved is dead code: **AppKit
ends the process inside the `terminate:` reply — the code after `[NSApp run]`
never runs.** The tail therefore lives at the end of
`applicationWillTerminate:` (the last application code before that `exit()`),
with its boot facts recorded through `nppupdater::setExitFacts`; the
`isException` half of the guard holds by construction, because the crash
handlers abort inside the run loop and the terminate tail is then never
reached. `qa/phase71` measures all of it: the boot road spawns the stub with
the exact 13-token argv and the quit-time config carries the advanced date;
the gated road never wakes; the exit road spawns once at the quit and
re-saves `config.xml` (the reference's "for updating the nextUpdateDate in
the already saved config.xml"); the SIGTERM road, with the session marked
critical, never starts an installer.

**The crash tail (`Sources/App/NppCrashRecovery.{h,mm}`).**
`NSSetUncaughtExceptionHandler` + `std::set_terminate` are the port's catch
family, installed exactly where `winmain.cpp:998-999` installs its pair. The
terminate handler rethrows and runs the reference's five clauses verbatim
(God Damned `Int Exception`, Runtime, General, Unknown — same texts, same
titles), and the ObjC handler is the `catch(...)` clause with the exception's
name and reason attached the way the reference's `Win32Exception` clause
attaches code/type/address. `doException` is the verbatim road:
"Recovery initiating" → `emergency` → "Recovery success" (with the directory
in the text) or "Recovery failure", and `dumpFiles` keeps the reference's
naming (`File%03d[_utf8].dump`), its destructive rule (the dump renames the
buffer and clears its dirty flag — the reference's own "This function is
destructive" warning), and its answer formula (`somethingsaved ||
!somedirty`, so "nothing to lose" is a success). The dump path needed one
Tier-2 fix: Apple's `swprintf` consumes `%s` arguments as BYTE strings, so
the template uses `%ls` — the produced path is the reference's
`wsprintf` shape. MiniDumper is Tier-4 (the OS writes its own `.ips`); the
recovery boxes are `NSAlert`s with the reference's texts.

**The end-session quartet.** `endSessionStart`/`makeEndSessionCritical`/
`isEndSessionCritical` are the reference's set-only flags, and all of its
gates are live: the speaker's `messageBox` answers `IDCANCEL` without showing
anything, `doSaveOrNot` answers `IDCANCEL`, the three `writeSession` boxes
skip, `doSave`'s four-failure-box chain is skipped (its `CANCELSHUTDOWN`
retry bails only when NOT critical — critical falls through to the inevitable
exit), the wingup launch at the quit tail is gated, and the exit-time updater
is gated. The macOS triggers: `NSWorkspaceWillPowerOffNotification` is
`WM_QUERYENDSESSION` (the flag, nothing else — AppKit's follow-up terminate
request *is* the prompt), and `SIGTERM`/`SIGHUP` via `sigaction` is
`WM_ENDSESSION` + the critical bitmask (flag, flag, silent terminate).
`SIGINT` is not the reference's road and is left default; `SIGKILL` has no
handler anywhere, which is what the RECOV dumps exist for.

**Plugins Admin staging.** When the helper IS present, the remove and
activate/deactivate roads now build the reference's exact `-clean` /
`-moveFolder` command lines and stage the `wingup` trio
(`setWingupFullPath/Params/Dir`), and the quit tail launches it — the
reference's `exitToInstallRemovePlugins`/`exitToDeactivateActivatePlugins`
flow, with the port's `.bundle` package names. With no helper (the shipped
default) the Phase-65 Trash/move road stays, because the reference cannot
even reach its Plugins Admin without `gup` (`:801`). The reference's
`setElevationRequired(true)` in the APPDATA settings branch is ported at the
same branch point (the port always takes it), and `NPPM_DISABLEAUTOUPDATE`
joined the plugin-message switch.

**Verified quirks kept:** the exit road ignores the marker; the exit road
re-reads the mode pair but does not re-apply the `-quickPrint`/`-export`
suppression (the `:1061` refresh undoes it there too); `dumpFiles` does not
create its directory (only `emergency` does); the second dump of a clean set
answers *true*; the reference's `Date`-advances-before-launch order and
interval sign-flip; the marker lives in the install directory, not the user
one (the suite's first draft had that wrong and the reference corrected it).

**Verification:** build clean (Debug warning-free; the `NDEBUG` path re-checked
with `-fsyntax-only`) · suite 199/159/**3355** (+29 `p71:`), zero failures ·
`qa/phase71/run.sh` **12/12** modes green (selftest, the three menu/state
shapes, marker, `startup`/`gated`/`exitlaunch` argv-exact against a stub
helper, `sigterm`, `critical`, and the two real-crash roads whose three
recovery boxes each were dismissed by real OK-clicks and whose dumps held the
typed text) · regressions `qa/phase70` 10/10, `qa/phase68` 13/13,
`qa/phase67`, `qa/phase66` green · the user's whole settings tree by md5
(`config.xml`, `session.xml` `9ddb06b81f20904cfaf38951420fadd9`, `shortcuts.xml`,
`contextMenu.xml`, `langs.xml`, `stylers.xml` and plugin tree
`bcedd8514db0893d9cf0cbc4db82628d`) unchanged across the run · zero port
processes left · printer untouched · the six new `.ips` files are the harness
modes' own deliberate crashes (two per crash run), which is the OS's Tier-4
stand-in for MiniDumper · **zero reference screenshots** (the updater is a
Windows helper binary and the recovery boxes are text-verified against the
reference source) · three **port** shots by `qa/phase71/shots.sh`, taken with a
real click on the in-window `?` title and the popup's own rectangle: the
nine-row Help menu (the shipped default), the twelve-row one (helper present),
and a real crash's `Unknown Exception` box.

## Phase 72 — Context-menu customization + tab-context-menu XML ✅ (2026-12-08)

**Scope:** the row promised "context-menu customization + tab-context-menu XML (same
format)". The reference's whole feature is six pieces, and all six are ported: the
shipped `contextMenu.xml` (`CONTEXTMENU_XML_CONTENT`, `NppConstants.h:470-550`) and the
bootstrap that writes it when the file is missing (`Parameters.cpp:1758-1768`); the
chapter that reads both files (`loadContextMenuXmls`) and the resolver that turns their
rows into command ids (`getContextMenuFromXmlTree` `:3027-3180`, with
`getCmdIdFromMenuEntryItemName` walking the main menu and
`getCmdIdFromPluginMenuEntryItemName` the Plugins menu); `ContextMenu::create` +
`display`; the `WM_CONTEXTMENU` road (`NppBigSwitch.cpp:2174-2215`) and the boot's
`SCI_USEPOPUP / SC_POPUP_NEVER` (`Notepad_plus.cpp:719-727`); the tab popup with its
optional `tabContextMenu.xml` (`NppNotification.cpp:1112-1245`) and
`changeLangTabContextMenu` (`localization.cpp:485-530`); and Settings ▸ Editing Popup
ContextMenu… with the pack's `ContextMenuXmlEditWarning` (`NppCommands.cpp:3526-3539`).

**Where it lives.** The algorithms stayed in `NppCore`, where the reference keeps them:
`Parameters.cpp` holds both chapters, both resolvers and the file→item-list resolver, and
`NppCore/include/NppMenuTree.h` is the seam that lets them keep their Win32 shape — it
declares `itemCount`/`itemString`/`subMenu`/`itemId`, which are `GetMenuItemCount`,
`GetMenuString(MF_BYPOSITION|MF_STRING)`, `GetSubMenu` and `GetMenuItemID`, positionally,
and nothing else. The walkers are therefore line-for-line the reference's, including the
`parentMenuPos` stack. Only the drawing is native: `Sources/App/NppContextMenuBuilder.mm`
is `ContextMenu::create` over `NSMenu`, `NppNSMenuNode`/`NppMainMenuRoot` answer the four
questions from `NSMenu`s and the menu bar's own title array (the port's menu bar is a
view, not a handle), and `NppCommandDispatcher.mm` carries both popups plus the two roads
that open them.

**The quirks the reference has and the port keeps.** The separator rules are written
against the **array index**, not the popup: `i == 0` and `i == size()-1` with
`_cmdID == 0` are never inserted, but the leading one still sets `lastIsSep`, so a run of
top-level separators collapses and `[sep,Cut,sep,sep,Copy,sep]` is three rows (Cut, sep,
Copy) rather than two. A folder head is opened only when `_folderName` differs from the
current run, and separators *inside* a folder are always inserted
(`InsertMenu(hParentFolder, j++, …)`). `copyLink` rewrites row `c - 1` with
`SetMenuItemInfo(…, MIIM_ID|MIIM_STRING|MIIM_STATE)` where `c` is `GetMenuItemCount`
taken **after** the insert — so the row is the one just inserted, the Copy row itself, and
the folder head when the Copy item lives in a folder; the port rewrites that row in place
(`NSMenu` has no replace, and remove+insert would drop a submenu the reference keeps).
`GetMenuState`/`MIIM_CHECKMARKS` are a documented Tier-2 no-op: the port's single source
of enablement and checking is `validateMenuItem:` at display time, and the reference's own
`enableCommand` switch has no `IDM_EDIT_COPY_LINK` case, so the rewritten row's
`MFS_ENABLED` maps to the same default answer. Plugin rows drop when no plugin supplies
them, which is why the shipped file's 40 `<Item>` rows resolve to 37 and its edit popup to
23 top-level rows — with the two separators around the dropped rows collapsing into one.

**The `english.xml` question, settled rather than assumed.** The tab popup's
`"Rename"`/`"Print"` versus the pack's `"Rename..."`/`"Print..."` depends on
`changeLangTabContextMenu` running at all, and it does not: `NativeLangSpeaker::init(doc)`
is called at boot with `loadIfEnglish = false` (`localization.cpp:171-176`), so
`_nativeLang` is null on an English install and the positional pass is a no-op — the code's
own strings win. Only the runtime language switch (`Notepad_plus.cpp:7446`,
`init(doc, true)`) makes the pass live, and there the gate is real:
`hasCustomTabContextMenu()` skips the positional rename for a file the user wrote
(`localization.cpp:521-526`). The suite pushes a synthetic pack in exactly that way to
exercise both sides of the gate, then restores the boot state with an empty document.

**Two real defects fell out.** (1) The walker's `subMenu()` results were temporaries held
by raw pointers on `parentMenuPos` — a use-after-free the reference never has because
`HMENU`s outlive the walk; the nodes are pooled now. (2) The editor had a **dead zone**:
the frontend sizes the content view to the document's own extent
(`ScintillaCocoa.mm:2033` — `docWidth = Wrapping() ? clipRect.size.width : scrollWidth`),
so with wrap off and short lines the area to the right of the text belonged to the
`NSClipView` behind it and swallowed every click. Measured with a document whose only line
is `hello`: a click over those five characters moved the caret to Col 2, a click anywhere
else in the window moved nothing and produced no popup at all — while the reference, whose
Scintilla window is one rectangle, shows its popup anywhere inside it.
`NppEditorView -hitTest:` now hands the clip view's own hits to the content view, so
Scintilla maps the point to the nearest position past the EOL as the Windows control does;
the scrollers and the margin view are siblings of the clip view and are untouched, and two
new checks pin both the fixture's shape and the hit test itself.

**The user's Dock, and what it actually took.** The harness family left up to 17
blank Notepad++ tiles in the user's Dock, and the first fix — "quit politely
instead of killing" — was wrong: measured against a fresh Dock, one instance adds
exactly one tile and releases it on exit whatever the signal, while *overlapping*
instances are what leave tiles behind. So the answer is not a better teardown but
never having the tile: `NPP_QA_NO_DOCK=1` (`main.mm`, a QA-only seam) runs the
instance as an accessory app — the one activation policy with no Dock tile at all —
and `qa/phase72` sets it on every launch, its seven modes and both shots included.
Windows, key handling and popups still work; a popup the app tracks *itself* does
not, because an accessory app is not the active one, so the `tabpopup` mode now
prints the tab's offset and `shots.sh` posts a real right-click there — which is
the better road anyway (`WM_RBUTTONDOWN` TabBar.cpp:1230-1240 + `NM_RCLICK`
NppNotification.cpp:1037 → `NppTabBarView -rightMouseDown:` →
`tabBar:wantContextMenuForTab:atScreenPoint:`). The Phase-70 tray checks still pin
"the Dock tile leaves with SW_HIDE and comes back with SW_SHOW": the two tray roads
record the policy they *want* through `nppSetTrayActivationPolicy`, which is what
they assert, and `qa/phase70` deliberately does not set the seam because its modes
read the live policy. AGENTS.md gained hard constraint 8 for all of this.

**What a clean exit of a bare instance costs, measured twice.** A SIGTERMed
instance whose settings dir is the user's own rewrites `session.xml`
(`9ddb06b8… → 517ab4e1…`, later `… → 34731010…`) and resets `<History nbMaxFile>`
in `config.xml` from the user's 30 to the built-in 10; both were restored
byte-for-byte (the port's own `session.xml.inCaseOfCorruption.bak` for the session,
the recorded value for the History attribute), and the two QA values that had
leaked into `config.xml` (`lastUsedDirPath=/tmp/p56-last` and the suite's temp
paths in the recent-files history) were cleaned. Redirecting `HOME` is *not* a way
to sandbox an instance — `NSHomeDirectory()` answers from `getpwuid()->pw_dir`, not
`$HOME` — and it is actively dangerous here, because a harness that redirects
`$HOME` also expands its own `$USERDIR` snapshot checks into the fake tree and
reports "unchanged" while the app works on the user's. `-settingsDir=` is the only
mechanism the port honours, which is why the suite's own `selftest` launch stays
bare and stays hard-killed (the suite cannot take a redirected settings dir:
`NppParameters::load()` re-applies the command-line dir to `_userPath`, and one of
Phase 25's config tests then throws). That bare launch is also why a full run of
this harness still touches the user's `config.xml`: the Phase-21 `<History>` tests
leave the in-memory user document with a rebuilt, empty `<History>` node, and the
exit save persists it as `<History />`, so the user's `nbMaxFile`/`inSubMenu`/
`customLength` attributes disappear. Not a production deviation — `writeHistory` is
verbatim and reuses the node — but a suite side effect: the attributes were restored
after every run (here `nbMaxFile="30" inSubMenu="no" customLength="-1"`).

**Phase 73 delivered that fix and then found the leak this note was written about was
still open.** The suite now runs inside `-settingsDir=` sandboxes (finding 1 of the
Phase-73 entry), and the sweep that proves it re-witnessed the user's `config.xml` anyway
— which is how it caught a second, unrelated writer: `qa/phase70`'s `services` mode, whose
`NSPerformService` attempt asked Launch Services to run the registered bundle with none of
the harness's instances alive, i.e. **bare** (no `-settingsDir`, no seam). That bare
instance wrote `<History />` into the user's `config.xml` and put a Dock tile no part of the
harness could see or end. The mode now runs the attempt against a live sandboxed instance,
refuses any instance count other than its own one, and the user's `config.xml` is witnessed
by md5 in `qa/phase73/run.sh`. The attributes were restored again
(`nbMaxFile="30" inSubMenu="no" customLength="-1"`) and a green sweep run afterwards left
the file byte-identical.

**Verification:** build clean (Debug, warning-free) · suite 199/159/**3407** (+52 `p72:`),
zero failures · `qa/phase72/run.sh` **7/7** modes green — `generate` compares the
generated file against `CONTEXTMENU_XML_CONTENT` extracted from the reference source at
run time (4688 bytes, CRLF, byte-identical) and asserts no `tabContextMenu.xml` is
created; `useredit` proves the user's file is read and never rewritten; `broken` proves a
corrupt file costs the popup and nothing else; `dump` reads both popups row for row;
`tabctx` drives the tab popup from the user's file at boot *and* through the resolve seam;
`editxml` shows the pack's box and opens the file · regressions `qa/phase71` 12/12 and
`qa/phase70` green run-by-run (its `trayboth`/`trayno` and the suite's three `p45`
focus checks are click/focus-race flaky in a full sequence and pass alone — pre-existing,
not this phase's) · two **port** shots by `qa/phase72/shots.sh`, both through a real
right-click and the popup's own rectangle: `port-edit-popup.png` shows the shipped file's
23 rows with the second row reading **Copy link**, and `port-tab-popup.png` the 17 default
rows with the five folders · **zero reference screenshots** — the popup chrome is Phase
18's and was compared then, the user was working at the machine, and what changed here is
the popups' content, which `dump` and the suite settle row by row · plugin tree
`bcedd8514db0893d9cf0cbc4db82628d` and `session.xml` `9ddb06b81f20904cfaf38951420fadd9`
unchanged across every run · **zero Dock tiles**: the harness and both shots ran
with `NPP_QA_NO_DOCK=1` and the Dock's item count did not move (23 before, 23
after) · zero port processes left · the printer untouched.

---

## Phase 73 — Segment I hardening sweep + docs update ✅ (2026-12-08 → 09)

**Scope:** the row promised "Segment I hardening sweep + docs update". Nothing is
ported here. The point of a sweep is that a segment is not the sum of its phases: Phases
62-72 each passed their own harness when they landed, but they share the boot road (the
plugin loader, the tray's `-systemtray` branch), the exit road (the session write, the
updater, the handoff's second instance) and the menu tree (the Plugins rows, the updater
rows, the context menu), and a change that keeps one phase green can break a neighbour.
So this phase re-proved the whole segment at once, fixed what that found, and left the
documentation and the QA harnesses in the state the next 10 phases can rely on.

**What the sweep found — five things, all real, none of them in the port's logic.**

1. **The startup suite had been running on the user's own config dir for 40+ phases,
   and could not be moved.** Every harness in the family launches with
   `-settingsDir=<throwaway>` — except the ones that run the suite, which had to run
   bare. The cause was confirmed with `lldb`, not guessed: `load()` **re-applies** the
   command-line settings dir to `_userPath` (`Parameters.cpp:347-362`, verbatim — it is
   the first priority of the user-directory ladder), so a suite block that redirects
   `_userPath` into its own temp tree has that redirect undone by its very next
   `load()`. Its fixture then lands in the launcher's tree, the file it reads back is
   not the one it wrote, and a block that trusts that read throws. p25's broken-node
   block reached `std::string::substr(npos, …)`, the `out_of_range` escaped to the
   Phase-71 exception road, and that road answers with a modal **General Exception**
   box — which nobody is there to press OK on during a boot, so the whole launch
   stopped (no `NppEditorView self-test:` line ever printed). Three changes, all
   documented as port-only suite hygiene in the code: `-[AppDelegate
   _runEditorSelfTests]` saves `NppParameters::getCmdSettingsDir()`, clears it with
   `setCmdSettingsDir(L"")` for the suite's duration and restores it with the rest of
   the pinned state (a new getter, `Parameters.h:1737`); every live phase block runs
   inside one `try` that records a throw as a named failure instead of halting the app
   (a suite must report, never stop the launch); and the two p25 blocks that fed an
   unchecked `find()` into `substr()`/`replace()` now check for `npos`, report and skip.
   *Result:* the suite now runs sandboxed, and the sweep runs it twice — against a
   **pristine** tree and against a **copy of the user's own** — because a first-run tree
   is not a cosmetic case (see 2).

2. **Six Macro-menu checks were hard-coded to this machine's `shortcuts.xml`, and the
   pristine tree proved it.** The suite was green against the user's settings and lost
   six checks (`p12/p13` composite, `p14` toolbar, `p43` ×4) against a first-run tree.
   A first run is *supposed* to differ: the reference's shipped `SHORTCUT_XML_CONTENT`
   (`NppConstants.h:416+`) writes one live `<Macro name="qw">` and three live `Command`
   rows outside its comment block, so the Macro menu has extra rows and the saved-macro
   list is non-empty. And `checkMacroState`'s fifth condition
   (`Notepad_plus.cpp:2842-2847`) is

   ```
   enableCommand(IDM_MACRO_RUNMULTIMACRODLG,
       (!_macro.empty() && !_recordingMacro) || !getMacroList().empty(), MENU | TOOLBAR);
   ```

   — the right-hand clause stands on its own, so **Run Multiple is enabled on a fresh
   install and while recording**, exactly as `NppMacro.cpp:452-455` keeps it. Nothing in
   the port was wrong; the expectations were tree-dependent. They now read the formula
   through one helper, `nppMacroListHasEntries()`, and the checks say the same thing on
   both trees. The one that had asserted "while recording, Run Multiple is greyed" was
   the clearest: it had been reading the host's correct behaviour as a bug.

3. **`p68: the four durations accumulate` was reading a live clock.** Green against a
   first-run tree, red against the user's. `nppLoadingTimesText()` is the reference's
   arithmetic verbatim (`Notepad_plus_Window.cpp:421`): the first line is the *remainder*
   against `now()` and the fifth is the sum of all four, so two calls return different
   strings whenever a millisecond ticks over between them — and the old check compared
   two whole boxes after adding `0 ms`. It now exercises the property it is named for:
   "Last session loading" is the one line fed by nothing but `g_sessionLoadingTime`, so
   two adds of 1500 ms must read `1.500` then `3.000`, and the pair is undone with the
   same amount negated (`nppAddSessionLoadingTime` only ever adds, like the reference's
   `sessionLoadingTime +=`), leaving the boot's own figure exactly as the launch made it.

4. **The Phase-70 suite block restored the activation policy behind the seam's back.**
   Its `settle` lambda saved `NSApp.activationPolicy` and put it back with a direct
   `[NSApp setActivationPolicy:]`, which (a) under `NPP_QA_NO_DOCK=1` recorded Accessory
   where the tray wanted Regular and then made the block's own restore check read a
   policy the block had invented, and (b) left `s_nppWantedActivationPolicy` stale. It
   now saves `nppWantedActivationPolicy()` and restores through
   `nppSetTrayActivationPolicy`, and the restore check asserts the wanted policy plus the
   one difference the seam is allowed to make, naming the seam rather than working around
   it.

5. **The harness family was the segment's biggest hazard, not its features.** The audit
   of the six scripts found: `qa/phase66` and `qa/phase67` installing their plugin
   bundles **into the user's own `<userPath>/plugins`** and launching bare against it;
   `qa/phase68` and `qa/phase71` running their `selftest` mode bare — i.e. the suite
   writing `config.xml` in the user's tree, hard-killed to keep the *session* out of it;
   and `qa/phase70` the documented exception to the Dock rule, costing the user up to two
   leftover tiles per run with `killall Dock` as the only repair. All five are converted:
   every launch now carries `-settingsDir=<sandbox>` + `NPP_QA_INSTANCE_DIR=<sandbox>` +
   `NPP_QA_NO_DOCK=1` and is ended with SIGTERM, `kill -9` only for what ignores it, and
   the user's plugin tree and `session.xml` are **witnesses** (read before and after to
   prove they never moved) instead of targets. Three checks got sharper on the way, not
   just safer:

   - `qa/phase66`'s settings round trip: the plugin's own `NPPN_SHUTDOWN` handler turns
     the caret watcher off and saves again (`PluginDefinition.cpp:496-509`, deliberate and
     commented), so a *clean* exit always leaves `watcher=0` while the run itself leaves
     `watcher=1`. The old harness only ever saw `watcher=1` because it SIGKILLed. It now
     checks the value the run wrote (copied before the instance is ended), the value the
     shutdown write leaves, and seeds the killed-session state for the read-back launch.
   - `qa/phase68`'s `-nosession`: `current=<file>` is what a launch shows *with* the
     session too (the command line's file is opened last), so nothing about the old check
     would notice a broken `-nosession`. It is now two launches and a decoy: with the
     sandbox's `session.xml` seeded, `-nosession` must leave that file **byte-identical**
     — the reference's gate at `NppBigSwitch.cpp:993-1005` (`if (_rememberLastSession &&
     !_isCmdlineNosessionActivated) … writeSession(...)`, the port's twin at
     `NppCommandDispatcher.mm:15488`) suppresses the exit-time *write* as well as the
     load — and the same seed without the flag must restore the decoy and write both
     documents back. That second launch is what makes the first one's silence mean
     something.
   - `qa/phase70` runs under the seam at last. Its `bgOnly=` assertions became the log's
     `wanted=` (the two tray roads now log the policy they asked for —
     `p70-qa: hideMainWindowToTray wanted=accessory`, `… showMainWindowFromTray
     wanted=regular`) plus the parts of the external state that stay observable either
     way (`windows=`, `trayItems=`, `minimized=`), and a new mode `tile` measures the
     Dock itself: it boots *without* the seam, counts the user's Dock items with the
     window up (**24** = baseline + 1), again once the instance is hidden (**23**, the
     process alive — that is `SW_HIDE`'s twin, and it is the one thing the seam hides),
     and ends the instance **while it is hidden**, which is the state in which there is
     no tile left to remember (**23** after the kill). Zero residue, and a better proof
     than the flag it replaced.

6. **The sweep's own new witness caught a live leak while the sweep was being written.** The first version of `qa/phase73/run.sh` witnessed only the user's plugin
   tree and `session.xml` — the two files AGENTS.md names — and reported "identical" after
   every run. Witnessing the whole settings dir instead showed the user's `config.xml`
   **changing during the `p70` step**, md5 and all, with `<History />` in place of their
   `nbMaxFile="30" inSubMenu="no" customLength="-1"`. The writer was `qa/phase70`'s
   `services` mode: it performs the Services verb with `NSPerformService`, which asks
   Launch Services to run the *registered bundle* — and with none of the harness's
   instances alive that means starting the built `.app` plainly: no `-settingsDir`, no
   `NPP_QA_NO_DOCK`, no instance dir, and no pid the harness knows. That bare instance
   wrote the user's `config.xml` on its way out and put a Dock tile on the screen that no
   part of the harness could see or end — which is also the most likely explanation for
   the unattributable tiles and the one un-diagnosable `p68 selftest` timeout in the run
   that predated this fix: an untracked instance of the same build tree, appearing between
   two modes. The mode now launches its own sandboxed instance and performs the attempt
   against it (measured: the user's `config.xml` md5 unchanged across the whole mode), and
   it asserts `pgrep` still counts exactly one instance of the build tree afterwards —
   because the hazard is not "did it happen today" but "may it ever happen". The delivery
   itself stays recorded rather than asserted, with both boundary behaviours measured and
   written down (the helper reports `-> YES` and the paths handed over; the live instance
   never logs `road=services`, whether its Services port was opened or not), and the
   handler's real proof remains the p70 suite block, which calls
   `-editWithNotepadPlusPlus:userData:error:` with a live pasteboard and asserts the file
   opens through `loadCommandlineParams`.

7. **The same witness then caught the same class of hazard in the harness family's other
   corner.** `qa/phase72`'s `selftest` was still the last bare launch left anywhere — the
   suite running on the user's own config dir, SIGKILLed to keep its `session.xml` out of
   it, and its Phase-21 `<History>` tests writing `<History />` into the user's
   `config.xml` on the way. It is sandboxed now (`/tmp/p72-qa/cfg/selftest`) and ended with
   SIGTERM like every other launch, which the Phase-73 fix to the suite itself (finding 1)
   had already made possible; `qa/phase72/README.md` and `qa/phase70/README.md` were
   corrected to match, and AGENTS.md records the rule that follows from both: **a harness
   launch that no argument of its own redirects is a bare launch, whatever its environment
   says, and any road that lets Launch Services start the bundle (a Services verb,
   `open -a`, a double-clicked document) is such a launch.**

8. **The launch itself was littering the user's Dock — 18 tiles for one process, and it
   was the port's own doing.** The user launched the built app to look at it and came back
   with a Dock carrying 19 "Notepad++" tiles and one running process. The system log named
   the mechanism exactly, and it is not a port bug in the usual sense: the startup
   self-test suite calls `[NSApp activateIgnoringOtherApps:YES]` 31 times (one per dialog
   it drives), every activation is a front-application change, and **the Dock answers each
   one by inserting a new tile**. For that launch: one `LAUNCH`, one `CHECKIN`, 25
   `SETFRONT` in 450 ms, 20 `Inserting tile … _handleLaunchNotification:` at Dock indexes
   19…38, and ONE `Removing tiles identical to … _emptyDeleteList()` — the coalescing pass
   ran once, so 18 tiles stayed. They were not processes (`lsappinfo` had one record,
   `pgrep` one pid), no quit removed them, and only a Dock restart did. Two things made
   this invisible to every harness: a QA instance runs Accessory, which has no tile to
   duplicate, and every harness but the suite modes skips the suite — so the one launch
   class that was never measured was **the launch a user actually makes**. It also
   regressed silently: the activations grew with the phases, and the count crossed what
   the Dock's single coalescing pass could absorb.
   The fix is three layers, because one was demonstrably not enough:
   * **the suite is opt-in.** `NppSelfTestRequested()` (AppDelegate.h) is the single gate
     for all three suites, and it answers yes only for `NPP_QA_SELFTEST=1`; the call sites
     are additionally inside `#if DEBUG`, so a packaged build does not contain the road at
     all. A launch a user makes runs no suite, steals no focus, and starts ~8 s faster.
   * **a launch that runs the suite never has a Dock tile.** `NppLaunchStaysOutOfDock()` —
     the seam variable *or* the suite — decides the starting policy in `main()` and is
     honoured by every policy change the tray roads make. Having one predicate is the
     point: the first version asked the question twice, and the Phase-70 suite block's own
     policy restore went through the env-only copy, so a suite launch that started
     Accessory became Regular mid-run and jumped the Dock 23 → 41 in a single step. The
     activations made while Accessory are not harmless, merely unmaterialized, and
     becoming Regular materializes every one of them at once.
   * **the invariant is now a test.** `qa/phase73/run.sh`'s new `launch` step measures both
     halves on every sweep: a LaunchServices launch with no environment at all must hold
     exactly baseline+1 Dock items, must show no suite in its own log, and must be back at
     baseline once it is gone; and a `NPP_QA_SELFTEST=1` launch must hold baseline at every
     reading before, during and after the suite. Measured green on 2026-12-09: user launch
     23 → 24 → 24 → 23, suite launch 23 throughout with 199/159/3407 passing.

   (A tooling note that cost time and is worth keeping: `log` is shadowed by a zsh
   function in this shell, so `log show` answered "too many arguments" and every log query
   looked empty. The binary is `/usr/bin/log show`, and it is what produced the evidence
   above.)

**The sweep is `qa/phase73/run.sh`** — one command, kept because the segment will change
again under Phases 74-83. It starts with the `launch` step (finding 8): a launch made the
way a user makes one must own exactly one Dock spot and run no suite, and a suite launch
must never touch the Dock at all. Then it runs the suite twice (pristine, then a copy of the user's); then runs
`qa/phase66`/`67`/`68`/`70`/`71`/`72` as their own scripts, in the order the features come
alive; reads the Dock after every step so a tile can be *attributed*; and insists on zero
instances of the build tree after each step and on all three witnesses at the end — the
user's **settings tree** (`config.xml`, `session.xml`, `shortcuts.xml`, `contextMenu.xml`,
`langs.xml`, `stylers.xml` and the plugin tree, by md5; deliberately not the
`WinePrefix`/`WinePluginFixtures` beside them, which are the user's CrossOver fixtures and
not ours), their `session.xml` on its own, and the Dock item count. The per-step line prints
the user's `config.xml` md5 alongside the Dock count, because finding 6 is the reason both
belong there. Two
details it encodes rather than remembers: the Dock is given 90 s to settle before it is
judged (see the wrinkle below), and no harness's verdict is reimplemented here — each
phase's script stays the authority for its own phase.

**Verification:** build clean (Debug, warning-free) · **the Dock invariant, measured**:
a LaunchServices launch with no environment at all went 23 → 24 → 24 → 23 (one spot, no
suite in its log, nothing left behind), and a `NPP_QA_SELFTEST=1` launch held 23 at every
reading before, during and after a suite that passed 199/159/3407 · suite **199 / 159 / 3407** against a
pristine tree **and** against a copy of the user's settings (the two cases the sweep runs;
the pristine case is what found 2 and 3) · `qa/phase73/run.sh` 7/7 steps green — `p66` 10
modes, `p67` 7, `p68` 13, `p70` 11 (10 + the new `tile`), `p71` 12, `p72` 7 — each
reporting its own "all N mode(s) … untouched" · per-step Dock: 23 after `suite`, `p66`,
`p67`, `p70`, `p71`, `p72`; 24 immediately after `p68`, back to 23 inside the settle
window · plugin tree `bcedd8514db0893d9cf0cbc4db82628d` and `session.xml`
`9ddb06b81f20904cfaf38951420fadd9` unchanged across every run · and, on the closing run
made after findings 6 and 7, the whole settings-tree witness held: the user's `config.xml`
`3dd6ecfc3e6ffd39630317006020dcac` (the restored `nbMaxFile="30" inSubMenu="no"
customLength="-1"` and all) at every one of the seven per-step readings, so **no QA launch
of any kind touches the user's settings any more** — which is what the same witness had
been unable to claim an hour earlier · zero
port processes left · the printer untouched · **zero reference screenshots** — nothing in
a hardening sweep is a pixel question, and each Segment I phase already documented its own
zero-shot rationale (the tray is a `Shell_NotifyIcon`, the updater is a separate app, the
migration guide has no UI, the popup chrome was compared in Phase 18).

**One measured wrinkle, kept honest:** a full 13-mode `qa/phase68` run leaves **one blank
Dock tile at the moment it ends, and the Dock takes it back within ~10 s** (23 → 24 at
t+0, 23 from t+10 on, watched for a minute), while every one of its modes run individually
leaves none — including `openurls`/`reopen`, the two that use `open -a`. It is a release in
flight, not a leftover, and the sweep's settle window is what distinguishes the two: a
leftover (the SIGKILL-while-visible kind, or the +22 the tray's quit road used to make)
never goes back by itself, and still fails the run.

**Two repairs, disclosed:** `killall Dock` once, on a Dock at 30 where it started at 23 —
dead tiles from a sweep run that predated fixes 4 and 5; and `qa/phase68`'s `selftest`
mode timed out once *inside a sweep* (300 s of silence, where the whole suite answers in
~8 s) and passed on its own and before and after, with its log thrown away alongside the
work dir — so the mode now dumps its own log tail on that path, and the sweep keeps its
work dir under `KEEP=1`.

**Decisions locked:** the suite's settings-dir neutralization is suite hygiene, not a
platform mapping — the command-line dir is a statement about the *process*, and the suite
owns its trees, so it is saved and put back with the other pinned state rather than
worked around inside 58 blocks · a suite block may never halt the application: the throw
becomes a named failure and the blocks after it still run · tree-dependent expectations are
defects even when they pass — the pristine tree is now a required case, not an extra one ·
`qa/phase70`'s Dock proof belongs in a mode that opts out of the seam, not in a harness that
opts out of the rule · no harness may launch bare, and the measured cost of doing so (the
user's `session.xml` rewritten, `<History nbMaxFile>` reset 30 → 10) stays in AGENTS.md as
the reason.

**The blank icon, and what it actually meant.** The user then asked why the port's Dock
tile was a grey placeholder while the CrossOver reference showed the chameleon. It was not
a missing asset: the app icon was ported at Phase 18 (`tools/convert_app_icon.py` reads the
reference's own `PowerEditor/src/icons/npp.ico` and writes `Resources/AppIcon.icns`,
`CFBundleIconFile=AppIcon`), and asking AppKit what it would display for the built bundle
(`[NSWorkspace iconForFile:]`) returned the correct artwork all along. What the Dock was
showing was a stale icon-cache entry for the build-tree bundle — the same bundle path
registered and re-registered through tonight's churn — and `lsregister -f` on the bundle
plus one relaunch made the tile render the real icon, identical to the reference's, with no
Dock restart and no extra tile. The lesson is Phase 74's: Phase 18 verified the converted
pixels and never asked what the Dock shows, so a cache problem was indistinguishable from a
missing icon. The Phase-74 icon work therefore verifies the tile, not just the file.

**Known gaps:** the `p68` transient tile above (documented, self-releasing, not a leftover) ·
the suite's 31 `activateIgnoringOtherApps:` calls are still there, and they still would
litter a Dock if a suite launch ever became a Regular one again — what keeps the promise is
`NppLaunchStaysOutOfDock()` being the only answer to that question plus the `launch` step
that measures it; a future phase that sets the activation policy outside that predicate
will be caught by the sweep, not by the user's Dock ·
the unreproducible `p68 selftest` timeout, now instrumented so the next occurrence carries
its own evidence — with finding 6 as the leading suspect (an untracked bare instance of the
same build tree, which the one-instance rule inside a single harness cannot see) and the
`services` mode's per-step instance count as the tripwire · and the `qa/phase72` `selftest`
sandbox (finding 7) is the last of the class: a `grep` over every `qa/phase*/run.sh` launch
site now shows `-settingsDir=` on all of them, the only two lines in the family without it
being `[[ -x "$BIN" ]]` and a `cp -R`, neither of which launches anything.

---

## Phase 74 — Extract & wire all original icons 1:1 ✅ (2026-12-09)

**Scope:** the row promised "Extract & wire all original icons 1:1 (toolbar, tabs,
status, lexers)". The survey came first, because the honest question was not "can we
convert more icons" but "what is actually missing". `PowerEditor/src/icons` holds **327
files** in five trees (`dark` 133, `light` 113, `standard` 77, 4 at the root). An
independent pixel audit of everything the port had already mapped — 78 per-feature files,
the 32 `std-` bitmaps, the 47 `reg-` and 47 `fil-` light icons — found **every one of them
pixel-identical to the reference**. So this phase was a completeness job, not a
conversion job, and it had one real defect inside it rather than a hundred.

**What was actually missing, measured against the reference's own `.rc`:**

1. **the dark Fluent toolbar set — all of it.** The port carried 94 light glyph names and
   **zero** dark ones. `ToolBar::reset` (`ToolBar.cpp:502-528`) answers
   `NppDarkMode::isEnabled()` with `setDefaultImageListDM()`/`setDisableImageListDM()`, and
   `Notepad_plus.rc:177-229` wires those ids to `icons/dark/toolbar/{regular,filled}/*.ico`
   while `:75-127` wires the light ones. The reference does not recolour one bitmap per
   appearance, it **loads a different file** — and the two are different art, not one art
   with a tint: 0 of 47 regular icons match their twin, and the brand colour alone differs
   (`#4CC2FF` + `#DEDEDE` dark against `#0078D4` + `#212121` light). The port's dark
   toolbar was therefore drawing `#212121` glyphs on a `#2D2D2D` band: the original's own
   art, in the wrong appearance. `tools/convert_toolbar_icons.py:33` even says the dark set
   "lands with the dark-mode phase (55)" — it did not.
2. **`IDI_FIND_RESULT_ICON`** (`Notepad_plus.rc:293` → `panels/tabbar/findResult.ico`). The
   Search Results panel's docked tab rendered an SF Symbol — `list.bullet.rectangle` — the
   port's one invented glyph, the only thing in the application the Windows original has no
   counterpart for.
3. **`IDI_GET_INFO_FROM_TOOLTIP`** (`icons/moreOnTooltip.ico`). `StatusBarDrawItem`
   (`FindReplaceDlg.cpp:5764-5790`) draws the glyph *after* the strip text whenever
   `_statusbarTooltipMsg` is non-empty, and hangs the tooltip rect on the glyph. The port
   had the tooltip and no glyph: the reason a find failed was reachable only by hovering.
4. **`IDI_ICONABSENT`** (`icons/iconAbsent.ico`, 13 px) — `IconList::addIcon`'s last resort
   (`ImageListSet.cpp:79-89`), which is what makes a glyph that will not load *loud*
   instead of blank.
5. **`icons/incrementalBg.bmp`.** Not art: 16×16 of exactly `RGB(240,240,240)`, the bitmap
   `ReBar::setGrayBackground` (`ToolBar.cpp:818-829`, called at
   `FindReplaceDlg.cpp:6955`) tiles behind the incremental band. The port filled that band
   with `windowBackgroundColor`, which is `#ECECEC` — four units dark.
6. **`IDI_CHAMELEON` / `IDI_CHAMELEON_DM`** (`AboutDlg.cpp:207` loads them at `scale(80)`).
   Extracted and shipped, **not wired**: the Help menu has no `IDM_HELP_*` handler yet, so
   wiring them now would have meant inventing the surface that draws them.

**The tool.** `tools/extract_icons.py` owns the whole tree in one place: self-contained
PNG/DIB/BMP decoders (the reference's `.ico` entries are 8-bit PNGs *and* 4/8/24/32 bpp
DIBs with AND masks and RGBQUAD palettes) and a PNG writer, with `extract`, `--force`,
`--list` and `--verify`. It wrote 195 new files; a re-run writes 0. `--verify` is the
gate: **328 assets pixel-identical, 316 of 327 reference files shipped, the other 11
carrying a named disposition** — `dead` (the reference's own `.rc` registers no such id:
`standard/tabbar/pinTabButton_hover`, `pinTabButton_pinnedHover`,
`dark/tabbar/pinTabButton_hoverIn`, `pinTabButton_pinnedHoverOnTab`,
`dark|light/panels/tabbar/findResult`, `standard/about/withUkraine`), `blank`
(`empty.ico` ×2 — a blank 16×16 the view draws nothing from), `colour` (`incrementalBg`)
and `app-icon` (Phase 18's `npp.ico`). Nothing in the tree is allowed to be neither shipped
nor explained, which is the property that makes the next 10 icon-touching phases safe to
re-run: `--verify` fails the moment a file appears that nobody has accounted for.

**The wiring.** `tbThemeImage()` (`Sources/App/NppToolbarView.mm`) resolves
`<prefix><stem>-dark` when `NppDarkMode::isEnabled()` and falls back to the shared name,
and `imageForUnit:` now goes through it for the Fluent sets while **bypassing it for
`TB_STANDARD`** — the classic bitmaps have no `_DM` id, so a `std-*-dark` asset would be an
invention, and the harness fails if one ever appears. `tbAbsentImage()` supplies
`IDI_ICONABSENT` where the old code returned `nil`.
`-[NppSearchResultWindow panelIcon]` returns `nppPanelIcon(@"findresult-panel")`, and the
SF Symbol is gone. A new `NppFindStatusStripField` subclass draws the tooltip glyph with
the reference's own geometry (`s = stripHeight & 0x70` → 16 for the 18 pt strip, `s/2` gap
after the text, vertically centred, `:5768-5784`), fed by one `setStatusStripReason:` that
sets the tooltip and the glyph together so neither can drift. The incremental band fills
`#F0F0F0` in the light theme and keeps the dynamic `windowBackgroundColor` in the dark one,
because `NppDarkMode.cpp:3713`/`:3970` route `REBARCLASSNAME` through
`darkRebarNotifyCustomDraw` — the bitmap is the light theme's answer only. `project.yml`
gained `Resources/{searchResult,findDialog,about}` and the project was regenerated.

**Findings.**

1. **The obvious assertion was false, and measuring it was the only way to notice.**
   "Every glyph carries the theme's secondary colour" reads like the definition of the fix.
   It is wrong: 2 of 32 regular and 13 of 32 filled `_off` glyphs are single-colour art *in
   the reference itself* (`docMap_off`, `open_off`, `close_off`, `print_off`, the record and
   the zoom glyphs). The honest per-glyph claim is about **which file the pixels came
   from**, so that is what the `p74` block now compares — the drawn raster against both
   candidate files, requiring the theme's own and *not* the other one's. The second clause
   earns its place: all 64 light/dark `_off` pairs differ, so a wrong-theme resolution
   would otherwise pass invisibly.
2. **A factory failed Find draws no glyph at all.** Wrap-around ON + match-case OFF +
   whole-word OFF is `_isTheMostLaxMode`, and the lax mode passes an *empty* reason
   (`findNext` `:3362-3366`, `processReplace` `:3362-3366`), so `_statusbarTooltipMsg`
   stays empty and `StatusBarDrawItem` returns at `:5764`. The first version of the QA shot
   asked for a plain failed find and correctly drew nothing; the shot now uses the
   regex-error road (`setStatusbarMessageWithRegExprErr`, `:4570-4583`), which always
   carries a reason. The port's lax-mode gate was already correct (Phase 25's check
   `nppBuildNotFoundReason(op).empty()` proves it) — the mistake was entirely in the test.
3. **The suite's own theme seam can crash the dark-mode fan-out.** Driving the appearance
   change through the real fan-out (which is the point of the check) hit
   `assert(index < _themeList.size())` at `Parameters.h:1145`. The cause is a seam
   interaction inside the suite, not a product defect: `clearThemeList`
   (`Parameters.cpp:2935`) is the Phase-38 seam that lets the suite re-run the stylers
   chapter, and an earlier block's redirected `load()` had shrunk the list to the single
   `Default` entry while a Style Configurator created before that still listed the boot
   themes — and `switchToTheme` indexes the list with the combo's index
   (`NppStyleConfigDialog.mm:1584`). The reference cannot reach the state: its
   `ThemeSwitcher::init` runs once per process and nothing ever shrinks the list. The
   `p74` block now restores the boot list with `bootstrapThemeSwitcher`, the same
   boot-state restore the `p38` block already uses for the same reason.
4. **A QA window has to be raised, and cannot be activated.** The first five captures were
   of whatever window was in front, three of them byte-identical to each other. An
   accessory instance (no Dock tile, AGENTS.md hard constraint 8) never becomes the front
   application, and `activateIgnoringOtherApps:` is not available at any price — activation
   is exactly what makes the Dock insert a tile per activation (Phase 73 finding 8).
   `orderFrontRegardless:` raises the window with no front-application change, so the
   harness gets its crop and the user still gets no tile; the harness then waits for the
   next run-loop pass, because AppKit composites after the call returns.
5. **Exact hexes do not survive a screenshot.** `screencapture` writes the display's colour
   space, so `#0078D4` lands *near* itself and a literal comparison fails for reasons that
   have nothing to do with the port. `qa/phase74/pngband.py` therefore reads the band's own
   rectangle (the app logs it as `p74-qa-band:`) and asserts the contrast **sign**: a light
   band with dark glyphs, a dark band with light ones. Measured over two runs: `bg-luma=255
   darker-than-bg=7852`/`8360` and `bg-luma=32 lighter-than-bg=8701`/`8745` — the luma is
   exact, the counts move with the band's contents, so they are asserted as a sign plus a
   floor, never as literals.
6. **The bundle is not the source dir.** Xcode merges `foo.png` + `foo@2x.png` into one
   multi-rep `foo.tiff`, so a check that greps the bundle for `reg-copy_off-dark.png`
   reports a missing file that is present and working. Both bundle-side checks now collect
   *names* across both extensions.
7. **One unreproduced early exit.** One run of the suite step out of six ended with the
   process gone before the third summary, and the work dir took the evidence with it. Three
   consecutive re-runs and the full sweep since have all been clean. The step now copies its
   log to `qa/phase74/suite-died.log` and prints its tail on that path, so the next
   occurrence arrives with its own explanation instead of a shrug.

**Decisions locked:** the per-feature `Resources/<feature>/` layout stays — one complete-tree
tool over the existing dirs, no refactor of 78 working assets to chase a tidier shape ·
`@2x` is written only for the dirs whose views draw at 16/32 pt (`toolbar`, `findDialog`);
the tab-bar and panel surfaces are 1 pt-per-pixel in the reference's own image lists, so an
`@2x` there would be an upscaled guess rather than a representation the original ships ·
`about/chameleon` ships unwired, because extracting art and inventing the dialog that draws
it are different phases · the reference's dead art is recorded as dead rather than deleted
from the gate, so the gate still sees the file and still says why it is not on screen.

**Verification:** build warning-free · the startup suite **199 / 159 / 3426** — the delta
is **19 new `p74` checks** from 12 call sites, three of which sit inside the
appearance × icon-set loop, so the toolbar's claims are answered four times in one process
(twice per appearance) and the strip's and panel's claims once · `qa/phase74` **4/4** steps
(`verify`, `bundle`, `shots`, `suite`) with the user's settings tree, `session.xml` and Dock
unmoved · `tools/extract_icons.py --verify` green, 328 assets pixel-identical · the
Phase-73 segment sweep **8/8**, unchanged from the run that closed Phase 73 · the Dock at
its 23-item baseline before and after every run, no tile left by any of the five Phase-74
QA launches (the sweep's informational reading after `p68` still says 24: that harness's
`openurls`/`dockclick` modes launch through `open -a` by design, and Phase 73 finding 8 is
that becoming Regular materializes the tile — it is gone by the next reading, which is the
value the sweep judges) · the reference tree still read-only and its `git status` clean.

**One more check than the harness alone needed.** The `p74` block does not stop at "the
asset is in the bundle": `-[NppFindDialog statusStripShowsGlyph]` is a new PORT SEAM that
reads the strip view's own answer, and the block walks the reference's condition end to end
— empty reason ⇒ no glyph, a reason ⇒ the glyph, cleared again ⇒ gone — so the
`_statusbarTooltipMsg` test at `:5764` is proven as a condition rather than as a file that
happens to exist. It is the 19th check.

**Known gaps:** the tab-bar and panel icon sets ship 1× only, which is what the reference's
image lists draw, but means a 16 pt tab icon is not backed by a 32 px representation the way
the toolbar's is · the About-dialog chameleons are in the bundle and not on screen until the
Help menu is ported · `iconAbsent` ships 13 px 1× (`NOSCALE`), matching the reference's
single-size `.ico` · and the `p74` block proves the *resolution* of the dark art for the
buttons that are on the band today; a command that is not on the default band is covered by
`--verify` (its file) and by the bundle step (its twin), not by a drawn-pixel comparison.

## Phase 75 — Screenshot-diff harness vs reference app; fix visual deltas ✅ (2026-12-09)

**Scope:** the row promised "Screenshot-diff harness vs reference app; fix visual
deltas". The two halves depend on each other in an awkward way: a comparison that cries
wolf finds nothing real, and a comparison that is quiet about everything proves nothing.
The phase therefore spent most of its effort on the *adjudication* — the source-level
reason that decides whose delta a difference is — and it found one defect, which was the
largest visual difference in the entire application.

**The harness, and where it lives.** `tools/`, not `qa/phase75/`, because Phases 76–83
compare screens too and an engine that lives in one phase's directory gets rewritten
eight times:

* `tools/cgwinlist.m` → `cgwinlist` — every on-screen window as `id · pid · owner · title
  · x y w h · layer`, through Core Graphics (`CGWindowListCopyWindowInfo`). Python has no
  Quartz here (`python3 -c "import Quartz"` fails on this machine), so the enumeration is
  a 100-line Objective-C tool rather than a binding.
* `tools/nppocr.m` → `nppocr` — Vision text recognition over a whole capture or a crop,
  boxes in device px. This is what lets the harness say *what a window says* instead of
  guessing from pixels: `Normal text file`, `length: 0`, `Ln: 1 Col: 1 Pos: 1`, `INS`.
* `tools/nppshot.py` — the engine. A stdlib PNG reader (no Pillow dependency in the
  harness), `Shot.row_bands()/col_runs()/median_box()`, and the four verbs `list`, `ref`,
  `win`, `port`: photograph the reference, photograph one pid, or launch the port in a
  named state, wait for its own marker, shoot it and end it.

**Capturing without touching anything.** Every capture is `screencapture -x -o -l<window
id>`. Asking the window server for *that window's* bits is what makes the whole phase
possible inside the constraints: the reference is never activated, raised, moved or
clicked (it is the user's running application, and stays exactly where they left it), and
the port never needs an activation — which is precisely what puts a Dock tile on the
user's screen. One consequence was worth learning: **window identity is keyed on pid, not
owner name**, because the CrossOver reference's owner name is literally `Notepad++`, the
same name the port answers to; `cmd_ref` excludes the port's own pids.

**Why not a pixel diff.** A Win32 application rendered by CrossOver against a native
AppKit one differs at every pixel, and almost none of it is the port's. A harness that
reports all of it teaches nobody to read it, and the real deltas drown. So every
measurement in `qa/phase75/mainwindow.py` is a **feature with a named finder**, every
comparison carries an **adjudication**, and there are three verdicts instead of two: `OK`,
`ADJUDICATED` (differs, and the reference's own source or a documented mapping explains
it — printed *with* the reason, so the reason can be checked), `FAIL` (differs and nothing
explains it). Nothing is compared that does not exist for the same reason on both sides,
and nothing absolute is compared at all: the two windows are 860×503pt and 1000×672pt, so
every distance is edge to edge *within* one window, and horizontal measures are taken from
the right edge, because Notepad++'s status bar is right-anchored.

**The defect the harness found first, and it was big.** Every launch of the port opened
11 lines of the Phase-3 syntax-highlighting demo. The reference opens an empty document:
`FileManager::newEmptyDocument()` (`Buffer.cpp:1882-1896`) builds a title-only buffer and
`NewDocDefaultSettings::_lang` is `L_TEXT` (`Parameters.h:501`) — which is exactly why the
reference's status bar reads `Normal text file · length: 0 · lines: 1` while the port's
read `C++ source file · length: 306 · lines: 11`. The boot comment had justified this as
"an empty session keeps the demo document, like Windows with no session.xml"; Windows with
no session.xml keeps an **empty** document. The whole first screen was wrong, and 74
phases of behavioural parity had not caught it, because nothing had ever looked.

The fix is not a deletion. The demo has been the boot document since Phase 3 and the suite
grew on top of it — the Phase-23 restore source, and the text dozens of blocks compare
against — so it is what it actually is now: a **fixture**, one predicate next to the
project's other single-answer QA seams:

```objc
BOOL NppQaDemoDocumentRequested(void)   // AppDelegate.mm, beside NppSelfTestRequested / NppLaunchStaysOutOfDock
{
	return [NSProcessInfo.processInfo.environment[@"NPP_QA_DEMO_DOC"] isEqualToString:@"1"]
		|| NppSelfTestRequested();
}
```

`-installStartupDemoDocument` holds the old block verbatim (document, language,
`defineDocType`, save point, and the lexer proof, which moved with it because proving the
cpp lexer needs cpp text), called from the boot under that predicate. A suite launch sees
exactly the document it always saw — 3426 checks unchanged; a launch that asks for no
fixture gets the document the reference gets. `run.sh` asserts **both** halves: `boot`
(a launch with nothing but its sandbox opens the empty "new 1") and `fixture`
(`NPP_QA_DEMO_DOC=1` still gets 306 bytes of C++). Only the second half protects the
suite, and a harness that tested only the first would have been green through a regression
in 3426 checks.

**A new boot marker.** `NPP_QA_PHASE75=<state>` logs `p75-state: <state>` at the end of
the startup sequence, like every other hook here. A screenshot harness that shoots as soon
as a window exists can shoot a window whose status bar has not been filled yet, and then
report the reference as having a status bar the port lacks; now it waits for the
application's own word.

**The six adjudications** (each one: measure, then go to the source, then arithmetic that
has to close):

| delta | ref | port | why it is not the port's |
|---|---|---|---|
| title bar | 29pt, `#303030` | 28pt, light | CrossOver draws the reference its own title bar; no macOS app draws `#303030` in light mode, and neither application draws its own |
| tab strip fill | `#F5F5F5` | `#F0F0F0` | the strip's face is `COLOR_BTNFACE` = `0x00F0F0F0`. The port has the source's value; Wine renders the brush lighter |
| status bar fill | `#F5F5F5` | `#F0F0F0` | the same brush, the same reason |
| line height | 15pt | 10pt | Win32 Scintilla renders a point size at `MulDiv(pt, 96, 72)` device px, the Cocoa port at points — the same number to `SCI_STYLESETSIZE` on both sides (`ScintillaEditView.cpp:895-897` vs `NppEditorView.mm:1689`) |
| line-number margin | 32pt | 27pt | both compute `8 + nbDigits * TEXTWIDTH("8")` (`ScintillaEditView.cpp:3611`, ported verbatim as `-updateLineNumberWidth`): the shared `+8` agrees, and `(32−8)/3 = 8.00pt` against `(27−8)/3 = 6.33pt` is the same DPI convention as the line height above |
| status bar height | 25pt | 22pt | the height is nowhere in Notepad++'s source — the Win32 status control computes it from its font; the port's `kBarHeight` 22pt (`NppStatusBarView.mm:24-26`) is the themed Win32 value, and Wine's control adds ~3pt to its tab and combo rows alike |

**And what had to agree, and did** — the checks that are neither font- nor DPI-dependent,
which is what makes them meaningful across two renderers: the structure (title bar, menu
row, toolbar row, tab strip, editor, status bar, in that order, both sides); the toolbar
icons' ink 15pt against 15pt (so neither side draws the small set at 18 or 24); the
toolbar band 22/21pt and the tab strip 25/24pt; the menu-to-toolbar gap 6pt against 6pt —
the one upper-chrome measure free of both the title bar and the fonts; the **fold margin
25pt against 25pt to the pixel**, the one horizontal measure that must agree absolutely
between two differently sized windows; the caret line `#E8E8FD` on both; the status bar's
first divider from the right 48.5/46.5pt; the thirteen menu labels; the eight status-bar
parts; the `new 1`.

**Findings.**

1. **A wrong finder is worse than no finder**, and three of them were wrong in ways that
   produced confident nonsense. `client_top` returned 1pt for the port's *light* title bar
   (the reference's is dark and findable by colour), which made the menu row look 23pt too
   high; the bands are now chosen by **role, from the tab strip upward**. `margins`
   reported the row's last run — the far right of the window — and compared an 857pt
   "margin block" with a 58pt one; it now stops at the text area. And it then *stitched two
   different margins into one* at tolerance 4, because `#E4E4E4` and `#E0E0E0` are four
   apart: tolerance 2 keeps them two margins while still merging across a margin's own 1px
   divider. Each is commented where it lives, with the number it used to invent.
2. **Vision's letter confusions are not the application's**, and a harness that ignores
   that teaches people to ignore it. It reads `File` as `Eile` and `Ln: 1 Col: 1` as
   `La: 1 Cal 1` — the same misreadings on both sides. The menu check therefore compares a
   normalized vocabulary, and the status-bar check compares **substrings per part** rather
   than Vision's word boxes: the reference's bar came back as two boxes, the port's as
   seven, so box-set comparison would have compared Vision's segmentation, not the
   application's.
3. **Two rows are reported as `NOTE`, not as numbers.** The menu row's ink extent (9pt
   against 16pt) mixes glyph height with the mnemonic underline and the bar's own border,
   and the glyphs are the documented Segoe UI → macOS mapping. The *bar* is the geometry
   that has to agree, and it is 18pt on the port by measurement of the reference
   (`NppMenuBarView.mm:47`); inventing a tolerance for the ink would have been a false
   `OK` or a false `FAIL`.
4. **Nothing in this phase was read as an image.** The budget was 30 screenshots and the
   phase spent single-digit captures, because band models, column runs, colour histograms
   and OCR text are numbers, and `mainwindow.py` prints conclusions *with* their evidence
   so a person can check the reasoning without spending a screenshot on it. That is a
   design requirement of an agent-run harness, not a thrift: the day a comparison has to be
   eyeballed is the day it stops being repeatable.
5. The EOL part (`Windows (CR LF)` against `Unix (LF)`) is the one intended difference in
   the status bar and is printed as a `NOTE` with its source (`Parameters.h:498`,
   `EolType::osdefault`): a port that lied about its own line endings to match a screenshot
   would be worse than one that looks different.

**Decisions locked:** the engine stays in `tools/` and is reused by Phases 76–83; the
per-state tolerances and adjudications stay in `qa/phase75/`. Reference states that would
need the user's app *driven* (dialogs, menus, docked panels) stay capture-only —
Phases 54–60 already store 20 reference captures and `qa/phase5x/parity.py` compares
against them, so the live path compares the two main windows, the only state both sides
reach untouched. The port never copies Wine's numbers to make a pixel agree. The demo
document is a fixture, never a boot behaviour. `NOLIVE=1` compares against the stored
`ref/main.png` so the harness still runs with the reference closed.

**Verification:** build warning-free · `qa/phase75/run.sh` **5/5 steps** (`tools`, `boot`,
`fixture`, `diff`, `suite`) · `mainwindow.py`: **0 unexplained deltas**, 6 adjudicated ·
`bootdoc.py` green in **both** modes · the startup suite **199 / 159 / 3426**, the editor
count pinned at the baseline the fixture's blocks depend on · the Phase-74 harness still
green (4/4) · the Phase-73 segment-I sweep still green (**8/8**, and no harness turned out to depend
on the demo document being the default boot) · Dock **23** throughout, the user's
7-file settings tree and `session.xml` (`c7183bfa…`) byte-identical, 0 instances left.

**Known gaps:** the live comparison covers the two **main windows** — the only state both
applications reach without being driven; dialogs and docked panels remain on the stored
capture path. The reference capture is one window size (860×503pt), so horizontal checks
are limited to right-anchored features and to the margins; a second reference size would
let `adjustPart`'s stretch behaviour be checked too. The tab strip (25/24pt) and toolbar
band (22/21pt) agree inside a 2pt tolerance rather than to the pixel — both are within the
±1pt the two renderers' border conventions explain. And the ink-based finders measure
glyph extent: font-mapped rows are `NOTE`s by design, so a *real* menu-bar regression
would have to be caught by the 18pt bar geometry and the label set, not by the ink.

## Phase 76 — Behaviour parity golden tests (search, encodings, UDL, sessions) ✅ (2026-12-09)

**Scope:** the row promised "Behavior parity golden tests (search, encodings, UDL,
sessions)". Seventy-five phases of green checks had still not answered the question that row
is really about: not *does the port do what the port does*, but *does the port do what
Notepad++ does*. Every earlier phase pins behaviour with a value a human typed into the
source file next to the code under test — which is self-confirming by construction, and this
phase found a case where it had pinned a **defect** as intended behaviour. So Phase 76 moved
the expected values out of the asserting code and into `qa/phase76/golden/` — 20 files whose
own headers say where their numbers came from — and made the app-side block a *reader* of
those files rather than a calculator of expectations.

**Three kinds of authority, and the difference is the whole point.**

1. **An independent oracle**, where one exists. Nothing in this corpus trusts either
   program: Python's `codecs` for the Windows and DOS code pages (a third implementation of
   the same Microsoft tables `WideCharToMultiByte` reads); Python's `xml.etree` for
   `session.xml` and the `.udl.xml` fixtures; and the `SCFIND_*` / `SCE_USER_*` constants
   **parsed** out of `Vendor/scintilla/include/Scintilla.h`, `BoostRegexSearch.h` and
   `SciLexer.h` — the headers both programs build against.
2. **Derived from the reference's source, cited by file and line**, where the reference is
   the only authority: `encodings[]` and its menu chain (`EncodingMapper.cpp:23-73`,
   `menuCmdID.h:428-478`, `Notepad_plus.rc:883-987`), the session reader/writer pair
   (`Parameters.cpp:3416` / `:4832`), the UDL reader (`:4353`, `:5143`, `:5180`), the
   extended-mode escape parser (`FindReplaceDlg.cpp:132-253`), `buildSearchFlags`
   (`FindReplaceDlg.h:141`). These generators read the reference's *text*, so when the
   reference moves, `check` mode fails and the corpus announces the move instead of quietly
   keeping the stale expectation.
3. **Plain pins**, where the shared vendored engine *is* the authority: Scintilla's byte
   positions, pugixml's output form.

**The corpus and its generators.** `qa/phase76/{encodings,sessions,udl,search}.py` write the
goldens (the inventory and per-file authority are in `qa/phase76/README.md`): 49 rows of
`encodings[]` with all 161 aliases; 33 code pages converted both directions against Python;
three session fixtures plus the 34-column model *after the reader* plus the three rewrites;
four UDL fixtures (2.1, pre-2.1 `keyWords`, deliberately broken, and the reference's own
markdown sample) with `GlobalMappers` in both directions; and the three search tables over a
corpus document. The app block (`AppDelegate.mm:36863`, called at `:4184`) reads them in six
sections — A the charset table/aliases/menu, B UTF-8 ↔ code page, C the real command on a
real file, D the three session fixtures through the real `loadSession`/`writeSession`, E the
UDL fixtures through `importUDLFromFile`, F the extended pre-processor, the flags and the
engine — and adds **45 checks**: 3426 → **3471**.

**The corpus is additive, and proven so.** The whole block is gated on `NPP_QA_P76_GOLDEN`;
unset, it returns immediately. `run.sh` runs the same launch twice and pins both numbers, so
`qa/phase73`'s sweep and every earlier harness keeps the 3426 it was written against, and the
day someone makes the corpus non-optional that step goes red rather than silently shifting
eight other harnesses.

**What it found.**

1. **Encoding ▸ Character sets had no command body at all.** `NppCommandDispatcher.mm`
   handled `IDM_FORMAT_ENCODE … IDM_FORMAT_KOI8R_CYRILLIC` nowhere, so all 46 charset items
   were permanently greyed and "assign a code page" was unreachable — the largest single
   missing behaviour in the Encoding menu. Worse, a Phase-13 assertion had *pinned the
   defect* (`[disp validateMenuItem:cp1252] == NO`, commented "charsets wait for Phase
   19/20"), and it had been passing happily for 60 phases: the clearest possible illustration
   of why a hand-typed expectation cannot be the authority. Implemented verbatim from
   `NppCommands.cpp:3107-3207` (`NppCommandDispatcher.mm:5275`), including the
   `originalEncoding != -1` unicode-mode branch, the "encoding is used" `validateMenuItem:`
   branch (`:12421`), and the status-bar part taken from the **menu's own label** via
   `menuTitleForCommandId:` (`:8031`) because that is how the reference does it
   (`GetMenuString(_mainMenuHandle, cmdID, MF_BYCOMMAND)`, `Notepad_plus.cpp:3305-3320`) —
   "Big5", not a name the port invented. The Phase-13 assertion was re-pinned to require the
   opposite of what it required.
2. **CP932 and CP874 were pointed at the wrong iconv tables.** `iconvNameForCodepage`
   returned `SHIFT-JIS` for 932 and `TIS-620` for 874. Those iconv names are JIS X 0201 and
   the strict TIS, where `0x5C` is YEN SIGN, `0x7E` is OVERLINE and `0x80`–`0x97` are
   undefined; Windows 932 and 874 are the **Microsoft** variants, where `0x5C` is REVERSE
   SOLIDUS, `0x7E` is TILDE and the Thai characters exist. A Japanese file containing a
   backslash or a tilde came out with `?` in their place, and no port-side test could see it
   because both sides of the old assertion used the same wrong table. Python's `cp932`/
   `cp874` — a third implementation of the same Microsoft tables — is what caught it. Now
   `CP932` (`WcharMbcsConvertor.cpp:56`) and `CP874` (`:62`).
3. **My own corpus was wrong first, in exactly the way a corpus gets dangerously wrong.**
   The `SCFIND_*` values had been typed from Scintilla 4 (`REGEXP 0x40`, `POSIX 0x10`);
   Scintilla 5 moved them to `0x00200000` / `0x00400000` (`Scintilla.h:524-530`), so the
   flags table was confidently wrong and would have "found" a defect in correct port code.
   The generator now parses the constants out of the vendored headers. Same lesson, same
   fix, one column pair: the engine table's `direction` and `wrap` columns were read swapped
   by the block, whose symptom was indistinguishable from a wrap-restart defect in the port
   (`NppFinder.cpp:305-333`). Both were caught only because the corpus re-derives
   independently of the app.
4. **A golden must describe the model after the reader, not the file as written.** Three
   separate surprises, all of them the corpus's fault to learn: pugixml emits an empty
   element as `<X />` **with the space** (the reference's own `session.xml` on disk is the
   evidence, not a guess); the writer always emits all 35 attributes, so the golden has to
   carry the reader's defaults (`scrollWidth` 1, `map*` −1, `mapKByteInDoc` 512) even for
   fixtures that declare nothing; and `untitleTabRenamed` is the one *conditional* attribute
   (`Parameters.cpp:4925`), so it must be carried only when on. And the comparison is scoped
   to the `<Session>…</Session>` element with line endings normalized, because
   `NppXml::saveFile` passes `format_save_file_text` → pugixml opens the file in text mode
   (`pugixml.cpp:7953`) → only the Windows CRT turns `\n` into `\r\n`: same source, one
   C-runtime difference, and everything outside `<Session>` is GUI state anyway.
5. **`{userPath}`.** The reader confines every `backupFilePath` to
   `<userPath>/backup/<basename>` (`Parameters.cpp:3575-3617`: `PathCanonicalize`, prefix
   test, `PathFindFileName` rebuild; the port's equivalent is `NppCore/src/Parameters.cpp:6716-6728`),
   so the golden cannot name an absolute path that does not exist yet. The corpus writes the
   placeholder, the app substitutes it in both directions, and `run.sh suite` hands the
   rewritten files to `sessions.py rewrite`, which resolves the same placeholder from a path
   the **app itself** reports — so the writer is judged twice, once inside the app and once
   from a language that has never heard of Notepad++. All three fixtures come out
   byte-identical.
6. **A harness can lose checks and still say ALL.** `NppSelfTest.cpp:1009` opens the shipped
   `Resources/localization/english.xml` through a path **relative to the working directory**
   and its `if (f)` skips the four checks inside when the open fails. Launching from
   anywhere but the port root therefore printed a green "ALL 195 checks passed". `run.sh`
   now `cd`s to the root *and* pins all three totals, so the mistake cannot repeat as a
   smaller green number; `qa/phase73`, `74` and `75` got the same `cd` and now report 199
   from any cwd.
7. **The documented gap, deliberately not closed this phase:** 13 DOS/OEM code pages
   (CP437, CP720, CP737, CP775, CP852, CP855, CP857, CP858, CP860, CP861, CP863, CP865,
   CP869 — `encodings[]` offsets 24–39 minus the three iconv knows) assign a code page but
   cannot convert, because macOS `iconv` has no DOS pages. They are pinned as
   `iconvNameForCodepage() == nullptr`, so the gap is a fact the suite holds rather than a
   rumour, and `run.sh coverage` fails if a page becomes convertible without README.md being
   updated. Python's `codecs` already has all 13, so the answers are sitting in the corpus
   waiting for whoever writes the tables.

**Verification:** build warning-free (`AppDelegate.mm`, `NppCommandDispatcher.mm`,
`WcharMbcsConvertor.cpp` recompiled clean) · `qa/phase76/run.sh` green 5/5 steps
(`generators` `coverage` `suite` `baseline` `stable`), suite **199 / 159 / 3471** with the
corpus and **199 / 159 / 3426** without, all three totals pinned, and the three rewritten
session files byte-identical to their goldens from Python as well as from the app · 20 corpus
files re-derive byte-for-byte · `qa/phase73` sweep green **8/8** (its p68 step's transient
24th Dock item settles back as documented) · `qa/phase74` and `qa/phase75` green, both now
reporting 199 from `/tmp` · Dock **23** at every reading, the user's 7-file settings tree and
`session.xml` (`c7183bfa…`) byte-identical, `config.xml` (`0afe245b…`) unchanged at every
per-step reading, 0 instances left.

**Known gaps:** the 13 DOS code pages above. The corpus covers the four subsystems the row
named — search, encodings, UDL, sessions — and not the whole application, so "behaviour
parity" here means *these four have expectations that exist independently of the port*; the
rest of the port is still pinned the older way, and Phase 78 ("full-feature checklist
regression vs Windows version") is where the remaining surface gets the same treatment or an
explicit refusal. Reference states that could only be reached by driving the user's running
application stay on the stored-capture path (Phase 75's 20 captures), because a golden that
requires clicking the user's window is not a golden. And the Tier-2 line-ending difference
above is real, not papered over: the port writes LF, the reference writes CRLF, and the
comparison says so in its own header.

## Phase 77 — Performance pass: large files, memory, startup ✅ (2026-12-09)

**Scope:** the row promised "Performance pass: large files, memory, startup". The first thing
the audit found is that the reference's large-file *logic* is already ported —
`largeFileRestriction` and its seven attributes, `_isLargeFile`, the four `allow*()`
predicates, `SC_DOCUMENTOPTION_STYLES_NONE`, `deactivateWordWrap`, the 2GB warning and
`-loadingTime` all arrived in Phases 20/22/21. So this phase is not about missing logic. It is
about three things the row actually needs: **proof** that the subsystem behaves like the
reference's on real files, **measurement** of startup/open/memory on the build users get, and
— the part that decides whether the next person wastes a week — **attribution** of every cost
to whoever owns it.

**Why attribution is the deliverable.** A performance pass produces two kinds of numbers: ones
the port owns and ones it does not. If those two look the same in a report, someone "fixes" the
second kind, and the fix either changes behaviour the reference defines or edits `scintilla/`,
which AGENTS.md forbids. So the harness answers ownership twice, at source level:

1. `qa/phase77/hotpaths.py engine` digest-compares the vendored trees against the reference's
   own copies. **All six are byte-identical**: Scintilla `src` (74 files) and `include` (11),
   Lexilla `lexers` (128), `lexlib` (29) and `src` (1), and the Boost regex search (4). Every
   measured cost that lives inside them is literally the same code in both products.
2. `hotpaths.py contract` (11 expressions) and `largefile.py contract` (30) compare the two
   trees' *own* hot paths, after normalizing away the accessor difference (the reference
   reaches the restriction through `getNppGUI()`, the port through the Phase-58
   `nppAppDefaults()`), the local binding names, comments and whitespace. **30/30 and 11/11
   agree**, and a probe that matches *neither* file fails — a refactor on either side cannot
   retire a check in silence.

Three differences survive normalization, and all three are stated in `EXTRA_ALIASES` with a
comment rather than hidden inside a regex, so a fourth cannot appear quietly: the reference
writes `(x / 1024) / 1024` where the port writes `x / 1024 / 1024` (integer division is
left-associative — same value, every input); the reference turns wrap off by re-dispatching
`IDM_VIEW_WRAP` inside `if (isWrap)` where the port calls the Tier-2 equivalent
`deactivateWordWrap()` (both gate on the same condition, which is what the probe compares);
and the port's copy of the `backupCurrentBuffer` gate carries a `!buffer ||` guard the
reference does not need, because the port's host pointer may be nil in a headless launch.

**The goldens are derived, and the operator is read out of the reference.** `golden/largefile.tsv`
carries 49 rows: 6 threshold, 5 detect, 32 allow, 6 2GB-boundary. Its generator does not
remember that detection uses `>=` — it searches `Buffer.cpp` for
`isLargeFile = fileSize (>=|>) …largeFileSizeDefInByte` and takes the operator it finds, because
`>=` and `>` are indistinguishable to a human writing a test at the boundary and the boundary is
exactly where a large-file bug lives. `run.sh largefile` re-derives the table into a scratch
directory and requires it byte-identical to the committed one, and re-reads the operator out of
the *port* as a second opinion. Writing the generator surfaced that bug in the generator itself:
`goldens <path>` was ignoring its argument and rewriting the committed golden, which made the
comparison vacuous — the harness's own "re-derive elsewhere" step is what exposed it.

**The app block (`_runPhase77SelfTests:`, +54 checks, gated on `NPP_QA_P77_GOLDEN`)** writes the
`<GUIConfig name="largeFileRestriction" …/>` element the Performance page writes, `load()`s it
from a redirected `_userPath` (the p21/p24 idiom — the real `config.xml` is read, never
written), and asks the port what it decided:

* **6** the six `fileSizeMB` values the Performance spinner offers (1, 20, 200, 1024, 2048,
  4096) become the right byte count. 2048 and 4096 are in the table because
  `getRangeDefaultAttribute` returns `long long`: 2048 MB is `0x80000000`, where an `int`
  would have gone negative and every file would have looked large.
* **2** the writer agrees with the reader — `fileSizeMB` and `suppress2GBWarning` are written
  back and read back after the in-memory value is destroyed. A reader without a matching
  writer loses the setting on the next launch, which no amount of read-side testing catches.
* **5** `Buffer::isLargeFile()` on files of exactly 1 048 575, 1 048 576, 1 048 577 and 0
  bytes, and on 16 MB with the restriction off. Every row is a file the block really writes —
  which is why the "restriction off" row is 16 MB and not the 2GB it is really about.
* **4** the consequences, on the large buffer: `SCI_GETDOCUMENTOPTIONS` really carries
  `SC_DOCUMENTOPTION_STYLES_NONE`; word wrap is off — **the block turns wrap on first, because
  both products start with wrap off and an unchecked precondition would have made that check
  pass forever**; the language stays Normal Text; all four `allow*()` predicates are off.
* **4** `NppIO.cpp:1798`'s backup gate, end to end: backups on, custom directory, one edit,
  save. The large file leaves **no** backup; the same save on a small file leaves exactly one.
  The second half is what makes the first half mean "the file", not "the setting".
* **32** the full truth table of `(!_isLargeFile || allow) || !isEnabled` for all four
  predicates. The buffers keep the `_isLargeFile` they were *loaded* with, exactly as in the
  reference — only the config flags move between rows, which is precisely what the predicates
  read.
* **1** the six 2GB-boundary rows still follow `fileSize + min(1MiB, size/6) > INT_MAX`,
  evaluated in C++ from the reference's expression. Never at runtime: past that boundary a load
  needs 2GB+ of live memory, and a QA run has no right to ask a person's machine for that.

Restore is the careful kind: every buffer is marked with `SCI_SETSAVEPOINT` before `doClose:`,
because a modified buffer would make the close ask "Save changes?" and a modal in the middle of
the suite stops the run for nobody's benefit.

**Measured, on the build users get.** `perf.py` refuses a non-Release bundle — the Debug bundle
the suite family uses is `-O0` and measures the absence of optimization — and Wine is never
timed: the reference on this machine is the user's own running `notepad++.exe`, and launching a
second copy to time it would steal focus and put windows on their screen, while its numbers
would not be the authority anyway. Two metric rules keep the numbers portable: the work of
opening a file is `loading_cmdline_s`, the phase the reference itself measures, not the wall
time until the window appears (which carries the ~0.28 s launch floor); and memory is always
the **marginal** cost over the empty launch, because an idle window already holds ~156 MB and a
factor that counted that would report a 1 MB file as costing 159× its own size.

| subject | size | open work | RSS | marginal RSS/byte |
|---|---|---|---|---|
| (empty launch) | — | — | 156 MB | — (init 0.169 s) |
| small.txt | 1 MB | 0.004 s | 144 MB | — |
| mid.txt | 16 MB | 0.046 s | 194 MB | 2.4× |
| big.txt | 64 MB | 0.176 s | 380 MB | 3.5× |
| manylines.txt | 35.2 MB / 2 000 000 lines | 0.090 s | 301 MB | 4.1× |
| longlines.txt | 32 MB / 1 023 × 32 KB lines | 0.076 s | 225 MB | 2.2× |
| oneline.txt | 32 MB / **one** line | 0.087 s | 732 MB | **18.0×** |
| utf8.txt | 16 MB multibyte | 0.083 s | 182 MB | 1.6× |
| ansi.txt | 16 MB CP1252 CRLF | 0.041 s | 198 MB | 2.6× |

Session restore — the reference's own `loadLastSession()` — is 0.018 s for 25 tabs, 0.175 s for
200 and 0.469 s for 400: **1.2 ms per tab, linear.** Idle CPU over 15 s is 0.09 s (0.6%): the
port owns exactly two `NSTimer`s, both inside the Column Editor dialog, and the reference owns
exactly one `SetTimer` (the Find-in-Files highlight delay), so nothing polls.

**Finding 1 — memory grows with the longest *line*, not with the file. Engine's, not the
port's.** 32 MB in 32 KB lines costs 2.2× the file; the same 32 MB in one line costs **18.0×**,
and its first frame takes 5.2× longer. Not size, not line count: Scintilla's
`LineLayout`/`Positions` for a single unbroken line — the wrap cache, the position arrays, the
style spans. `hotpaths.py engine` says that file is byte-identical in both products, and
AGENTS.md forbids touching it. **Documented, not fixed**, and pinned as
`kind=documented` in `golden/budget.tsv` with a ceiling of 26× that is *reported* every run
rather than asserted — so that an engine bump which changes the cost says so loudly. The
asserted budget next to it (`rss.long_line_control_factor ≤ 4.5`, the 32 KB-line control) is
what would catch a genuinely port-side regression in the same shape.

**Finding 2 — the function list is quadratic in the number of comment zones. The reference's
own algorithm.** `-export=functionList` on a generated 24 MB C++ file with 200 000 functions
and 200 000 `/* … */` comments took **319 s**, 99% of it on the main thread. Not the regex:
`FunctionParser::isInZones()` linearly scans every comment zone for every candidate, so the
work is `zones × candidates`. `hotpaths.py contract` proves the port's `NppFunctionParser.cpp`
is the reference's `functionParser.cpp` expression for expression — the linear scan, the
collect-comments-then-parse-each-zone loops in all three parsers, and the per-candidate
`if (!isInZones(targetStart, commentZones))` recursion. So the Windows original is equally slow
on the same file, and the tree's *contents and order* come out of those zone decisions: making
the port faster means diverging in a feature the user can see. **Documented, not fixed**; if the
project wants it faster, the change belongs in the reference first.

**The 156 MB idle window, accounted instead of assumed.** `vmmap` on an idle Release instance:
**47.2 MB of private dirty** across 5 928 regions, of which **32.2 MB is two IOSurface back
buffers** (1854 × 1084, one per layer) and ~27 MB the malloc zone. The rest of the 156 MB RSS is
shared framework `__TEXT` from the dyld shared cache — every Cocoa process maps it and macOS
accounts it to each of them. Nothing port-owned holds it, so `rss.idle_mb` is budgeted (≤ 260)
and left alone.

**The `-loadingTime` seam.** The reference's `-loadingTime` shows a modal box, which a harness
cannot read and a headless launch cannot survive. `NPP_QA_P77_LOADING_TIME=1` logs the
**identical** text `nppLoadingTimesText()` returns instead of showing it: transport only, never
the measurement, the wording or the caption, and the box itself stays proven by p68's
text-level check of all five lines. Every measurement launch carries it, which is how "how long
did the window take" and "which boot phase did that time go into" come from one run — and
`startup.phases_vs_total_s ≤ 0.01` pins that the four phases still add up to the reported total.

**Budgets are mostly ratios, on purpose.** `golden/budget.tsv` holds 14 rows
(`kind, metric, relation, budget, from, margin, note`); 12 asserted, 2 documented. Absolute
times on a laptop move by tens of percent with thermals, so a golden saying "opening mid.txt
takes 0.046 s" would fail for reasons unrelated to the code; what is asserted is shape —
`open.linear_ratio_16_64 ≤ 6` (a quadratic loader would cost 16×), `open.throughput_mbps ≥ 80`,
`rss.marginal_factor_normal ≤ 6`, `session.per_file_ms ≤ 4`, and the two encoding-path ratios
(UTF-8 ≤ 3.5× the ASCII same size; the CP1252 iconv path ≤ 4× — the budget that notices if
Phase 76's tables ever get slower). `perf.py budget` also **refuses to run** if the table's
metric set and `derive_metrics()` disagree: a budget silently dropped by a rename is worse than
a failing one, because it looks like a pass.

**QA:** `qa/phase77/run.sh` — 8 steps (`contract` `hotpaths` `fixtures` `largefile` `suite`
`p77only` `baseline` `perf`), green 8/8: contract 30/30, hotpaths 6/6 engine trees identical +
11/11 expressions, 9 fixtures re-generated and re-hashed to `golden/fixtures.tsv`, 49 goldens
re-derived byte-identical, suite **199 / 159 / 3525** with both corpora, **3480** with this
phase's alone (additive, and independent of Phase 76), **3426** with neither — all three totals
pinned, so every earlier harness keeps the number it was written against; perf **12 of 12
budgets hold, 2 engine costs reported**. Release rebuilt warning-free (0 warnings) with the new
block, and the earlier family re-run as the regression proof: `qa/phase76` **5/5** (still
199/159/**3471** with its corpus and **3426** without), `qa/phase74` **4/4**, `qa/phase75`
**5/5**, and the `qa/phase73` hardening sweep **8/8** at 199/159/**3426** — the baseline every
one of them was written against, which is the point of gating this phase's block on its own
corpus. Dock **23** at every reading of all four runs, the user's settings tree and
`session.xml` (`c7183bfa…`) byte-identical and `config.xml` (`0afe245b…`) unchanged at every
per-step reading, 0 instances left. The harness refuses to start if an instance from this build
tree is already running: measuring next to one proves nothing, and its own cleanup would kill it.

**Known gaps:** the two engine costs above are the phase's named gaps — the 18× longest-line
memory factor and the quadratic function-list parse — and both are deliberately *not* fixed,
because the fix would land in vendored code or in behaviour the reference defines. The budgets
cover the shapes this phase measured, not all shapes: a file that is simultaneously huge and
one single line, or a 2GB+ load, are pinned by contract and by arithmetic rather than by
opening them, because a QA run must not ask a person's machine for gigabytes. `perf` measures
one machine and pins ratios, so a budget breach on a much slower machine is a signal to
re-baseline (`perf.py baseline`), not automatically a defect. And the phase measures the
*Release* bundle: the Debug bundle the suite family uses is `-O0`, and the two are not
comparable, which is why `perf.py` refuses it rather than reporting a flattering number.

## Phase 78 — Full-feature checklist regression vs Windows version ✅ (2026-12-09)

**Scope:** the row promised "Full-feature checklist regression vs Windows version". Seventy-seven
phases had each proved one feature; nothing had ever asked the question the row actually poses —
**is everything the Windows version offers either offered here, or written down as a decision?**
That question cannot be answered from a checklist a person writes, because such a checklist is a
checklist of the things that person remembered. So this phase generated the checklist from the
thing the Windows application itself loads, and turned it into a **gate**: a row nobody decided
fails the harness, rather than being missing from a report nobody reads. Nothing was ported; one
displayed label was fixed, and the suite assertion that had been pinning it was rewritten to pin
the fix.

**The spine is the menu resource.** `IDR_M30_MENU` in `PowerEditor/src/Notepad_plus.rc` (lines
443–1372) is the menu the application loads (`Notepad_plus_Window.cpp:77`), and a menu resource
*is* the feature surface as Notepad++ ships it: **699 rows** below the menu bar — 90 `POPUP`, 581
`MENUITEM`, 45 `SEPARATOR` — **481 distinct command ids**, 17 top-level rows (15 popups — the 14 named ones plus the
`▼` — and the `＋` and `✕` items the resource appends after `&?`). `ref` parses it and **pins those counts**, so when
Notepad++ upstream changes the surface this phase notices instead of quietly redrawing a smaller
checklist. `IDR_SYSTRAYPOPUP_MENU` (:1374, 8 rows) is compared as its own spine, and
`Parameters.cpp`'s two default key tables as the keyboard half.

**The join is on the command *number*, not the macro name.** The port builds several menus by
arithmetic — `IDM_LANG + i`, `IDM_VIEW_FOLD_1 + i`, the tab-colour swatches — so a name-based diff
reported 149 gaps that do not exist (`IDM_LANG_ADA` *is* `IDM_LANG + 42`). Numbers are the
contract, and `idmap` is what licenses using the reference's resource as the port's checklist:
**531 `IDM_*` names carry identical numbers** in both trees, and the `IDCMD` block the reference
keeps in `resource.h:491-506` agrees **7/7** with the copy the port moved into its `menuCmdID.h` —
shared digest `9a9134e65de05361…`, range 22..50011. Those numbers are not a convenience:
`shortcuts.xml`, `contextMenu.xml`, the toolbar and the plugin API all carry them.

**The port's side is a dump, not a grep.** `NPP_QA_P78_MENU_DUMP` asks the running application to
describe its own menus: `_qa78DumpMenuTree` walks `nppMainMenuTree()` through `NppMenuNode` — the
four positional questions (`GetMenuItemCount`, `GetMenuString`, `GetSubMenu`, `GetMenuItemID`) that
`NppParameters::getCmdIdFromMenuEntryItemName` asks a menu when it resolves `contextMenu.xml` — and
writes TSV. Both sides of the join are then "what the application shows", which is the only fair
comparison: grepping the port's source would compare the reference's *output* against the port's
*input* and call the difference parity.

A fifth question was added to `NppMenuNode` for this: `itemMnemonic(pos)`, documented as **not a
Win32 question** and existing only so the dump can report the access-key position. Windows keeps
the mnemonic inside the label (`GetMenuString` hands back `"Cu&t"`, which is why the reference
needs `purgeMenuItemString`); the port displays the label the way Windows *displays* it and carries
the underline index out-of-band in `NppMenuMnemonics.h`. Without the position the join would
compare `Cut` against `Cut` and never notice a wrong mnemonic; with it, the access key is part of what `parity` means, so all **568 rows that reached parity each matched its underlined letter** — 480 items and 88 popups, the 13 live menu-bar titles and the `＋`/`✕` among them — which validates `NppMenuMnemonics.h` against the resource by a second, independent implementation. The default `-1` leaves Phase 72's resolvers
untouched, and the tray walk reports "no access key" because neither product draws one there (the
reference's own row for `Find in Files...` has no ampersand, and the system draws the tray popup).

A fresh sandbox launch reports **621 rows** (485 items, 88 popups, 45 separators, 3 menu-bar
glyphs), and the arithmetic closes exactly — 716 resource rows − 101 (the `&Language` popup the
boot removes) − 1 (the `▼` placeholder child) − 2 (the updater rows `Notepad_plus.cpp:572-581`
deletes) + 1 (Plugins Admin) + 8 (the tray popup) = **621**. `run.sh dump` pins that number and the
two header facts the whole join keys off (`langMenuCompact=yes`, `excludedLanguages=0`), so the
surface changing shape is said out loud before the join has to explain it.

**The verdicts, and the gate.** `join` gives every one of the 716 resource rows a verdict: **568
`parity`** (same command, same place, same label, same access key), **4 `delta`**, **0 `refused`**,
**0 `gap`**, 101 `variant-inactive`, 43 `structural`. A `gap` **fails the run**. Only a non-parity
row needs a human entry, and `golden/decisions.tsv` has exactly four. `stale` runs the other half
of an honest decisions table: an entry whose difference has *gone* is a lie by omission, so it
fails too — which is what will tell whoever eventually ships an updater that two of these four rows
became parity.

**`shape` is the strongest check in the phase.** The resource's row sequence and the port's are
walked together for all 17 top-level menus and must match element for element — kind, label,
command, access key. Only two kinds of row may appear on one side alone: a **port** row belonging
to a **named runtime region** the reference itself fills (Plugins Admin
`PluginsManager.cpp:626-632`; a submenu per plugin `:579-610`; the recent-files list
`lastRecentFileList.cpp:87-135`; the window list and `▼` drop list `menuCmdID.h:657-664`; saved
macros and user commands `Notepad_plus.cpp:557`/`:568`/`:5973`, inserted with
`static_cast<UINT_PTR>(-1)` because they are dispatched by *position*; the external-lexer and
user-defined languages `:633`/`:674`), and a **resource** row a decision accounts for — plus a
separator it took with it, because that is exactly what the reference's own `DeleteMenu` calls do.
Two rules keep that from becoming a rubber stamp: a row is only excused as *runtime* when the
resource lists that command in that menu not at all (`IDM_WINDOW_MRU_FIRST` is both the resource's
GRAYED placeholder and the runtime list's first id, and `IDM_LANG_USER` is the resource's
"User-Defined" row while `+ i + 1` are the runtime ones — `Notepad_plus.cpp:674`), and a separator
may only be skipped immediately after a runtime or decided row and only where the other side has
none, or a *missing* separator would be waved through. Every menu is in order; the port's 7 rows
that belong to no resource row are all attributed to 2 regions (Plugins Admin, the tray popup), and
an unattributed one fails, because that would mean the port offers something no part of the
reference adds.

**The 101 `variant-inactive` rows are the reference's own duplicate.** The resource carries **two**
`&Language` popups — position 5 the flat list (98 items), 6 the A–Z compact one (20 submenus) — and
`Notepad_plus.cpp:280-287` deletes one at boot, so neither product ever shows both. The port builds
only the live one. Those rows are therefore derived, not typed: the dump's own header says which
layout this launch has, and it is the reference's default (`Parameters.h:812`
`_isLangMenuCompact = true`).

**The keyboard half.** `keys` compares `Parameters.cpp`'s two hard-coded tables against the port's
copies row for row — same key, same command, same Ctrl/Alt/Shift triple, same display name, same
order: **369 + 100 rows, all agreeing**. That matters more than a menu label does: `shortcuts.xml`
stores only the rows the user changed, so the shipped defaults are part of the file format, and the
Shortcut Editor's grid displays the tables' own row order. **470 distinct command ids** in them
resolve to the same number in both products, including the three `IDC_*` rows (`IDC_PREV_DOC`,
`IDC_NEXT_DOC`, `IDC_EDIT_TOGGLEMACRORECORDING`) whose ids the reference keeps in `resource.h`'s
`IDCMD` block and the port moved into `menuCmdID.h`. **74 `VK_*` tokens** are used, and the port's
`WindowsVKCodes.h` + `keys.h` give Microsoft's published `winuser.h` numbers for every one — the
reference's side of that cannot be parsed, since it takes those codes from the SDK, and the tool
says so rather than implying it compared two files. **10 rows** name a command the menu resource
does not list, and all 10 carry the `specialName` column the struct's own comment prescribes for
exactly that case (`Parameters.cpp:93`); `IDM_FILE_RESTORELASTCLOSEDFILE` is among them because the
reference `InsertMenu`s it at runtime (`lastRecentFileList.cpp:112`) — the two halves agreeing
about a row neither resource has. The **19 commented rows** (13 + 6) are disabled in both products
and counted, so silently re-enabling one fails the harness; the 6 Scintilla ones are Ctrl+X /
Ctrl+C / Ctrl+V and their Shift variants, which the reference leaves to the system rather than
intercepting, and the 13 menu ones are rows that carried no key anyway (Undo, Redo, Delete, Select
All, the three zoom rows, two tips, the ISO-8859-10/11/16 encodings) — which is why the port's Undo
and Redo have no accelerator either.

**The defect this phase found, in the 581.** `NppCommandDispatcher.mm` displayed
`Select All In-betw&een {} [] or ()` — the only label of 581 where the RC mnemonic marker had
leaked into the *string* instead of being lifted out of it, so the port drew an ampersand where
Windows draws an underline under the `e`. Fixed to `Select All In-between {} [] or ()` with the
underline at index 18, and the suite assertion at `AppDelegate.mm:4582`, which had been **pinning
the defect** for as long as the label existed, now pins the stripped label plus
`NppMenuItemMnemonic(selBraces) == 18`. That is precisely the class of thing a per-feature phase
cannot see: the command runs, the label is right, one character is wrong, and no single-feature
test looks at it.

**The four decisions.** `?/Update Notepad++` and `?/Set Updater Proxy...` are `delta` because the
reference keeps both in the resource and **deletes** them at menu-init time when there is no updater
helper or `disableNppAutoUpdate.xml` forbids updating (`Notepad_plus.cpp:572-581`: two `DeleteMenu`s
by command, then one by position for the separator they leave behind). The port mirrors the same
rule in `_buildHelpMenu`, and `NppGUI::_doesExistUpdater` is false on macOS (`main.mm:409`,
documented in Phase 71), so both products show the same 9-entry Help popup — while both commands
stay ported, so a build that ships an updater gets the rows back and the two rows become parity,
which `stale` will report. `▼` and `▼/Recent Window` are `delta` in mechanism only: the resource's
`▼` is a popup whose single GRAYED `IDM_DROPLIST_LIST` row is a placeholder that both products
replace at track time (`menuCmdID.h:662-664`, dispatched at `NppCommands.cpp:4417-4419`), and the
port's `▼` is a menu-bar glyph that builds a fresh drop list (`NppMenuBarView.mm:260-295`,
`dropListMenuForMenuBarView:`) rather than owning a persistent popup — so there is no `NSMenu` to
report as its submenu. `＋` and `✕`, the other two glyphs the resource appends after `&?`
(HELP-styled, which is what makes Windows right-justify them), match as plain parity.

**What this phase does not prove, stated in the harness itself.** The runtime regions that were
**empty** in the launch are not exercised — a fresh sandbox has no saved macros, no user commands,
no recent files, no external lexers, no UDL languages, one document and no plugins — so `shape`
prints exactly which regions were empty rather than reporting a green run that checked nothing;
those regions are pinned by the phases that ported them (39/40/45/46). `parity` means the menu
offers the same command in the same place with the same label and access key; it does not re-prove
the command works, which Phases 22–73 and the suite do. The 43 `structural` rows are compared as
shape per menu, because a separator has no command to join on. And Wine is never measured: the
reference *source* is the 1:1 authority, a second `notepad++.exe` would steal the user's focus and
add windows to their screen, and both sides here are data the two applications write about
themselves.

**The document is generated.** `docs/FEATURE_CHECKLIST.md` is written by `report` from the same
`join()`/`align()`/`key_stats()` the harness asserts on — one implementation per fact, so a number
cannot be true in the document and false in the harness — and `run.sh report` regenerates it into a
scratch directory and fails if the committed copy differs from what the data says. No row of it is
typed.

**QA:** `qa/phase78/run.sh` — 12 steps (`idmap` `ref` `dump` `join` `shape` `tray` `keys`
`checklist` `stale` `report` `suite` `baseline`), green **12/12**: `idmap` 531 + 7/7, `ref`
581/90/45/481/699 pinned, `dump` 621 rows with the reconciliation above, `join` **parity=568
delta=4 gap=0**, `shape` 17 menus in order, `tray` 8 rows item for item, `keys` 469 rows + 74 VK
codes, `checklist` byte-identical (716 rows), `stale` 4 of 4 entries still buy something, `report`
byte-identical. The suite is **199 / 159 / 3525** with both corpora and **199 / 159 / 3426** with
neither — this phase deliberately adds **no** in-app suite block: its checks are the join, which
needs a normal launch rather than a suite launch, so the earlier family is the regression proof and
not a formality. `qa/phase77` **8/8** (199/159/**3525**, **3480** with its corpus alone, 12 of 12
budgets on the rebuilt Release), `qa/phase76` **5/5**, `qa/phase75` **5/5**, `qa/phase74` **4/4**
and the `qa/phase73` hardening sweep **8/8** at 3426. Release rebuilt with **0 warnings**. Every
launch is sandboxed (`-settingsDir=` + `NPP_QA_INSTANCE_DIR` + `NPP_QA_NO_DOCK=1`) and every
instance is ended by the harness; the user's whole settings tree and `session.xml` are
**byte-identical** before and after and the Dock stayed at **23** items — and this phase needed
**zero screenshots**, because both sides of the comparison are data the two applications write
about themselves.

**Known gaps:** none of parity. The four `delta` rows are the phase's named differences, each with
the reference's own rule as the reason, and two of them are expected to become parity the day a
macOS updater ships. The named limitation is the vacuous-by-default half: the runtime regions a
fresh settings tree leaves empty are only checked to be *named*, not exercised — a phase that wants
them live has to seed a session, a `shortcuts.xml` with a saved macro, a plugin and a UDL file, and
`shape` says in every run which ones it did not see.

## Phase 79 — Accessibility (VoiceOver) + keyboard navigation ✅ (2026-12-10)

**Scope:** the row promised "Accessibility (VoiceOver) + keyboard navigation" — the two things
the Windows original gets from the operating system and nobody writing a feature ever notices,
because a sighted person with a mouse never asks them. The question this phase had to answer
first is what the reference actually has, and the answer is startling: **nothing**. `grep` the
whole reference tree for `IAccessible`, `IRawElementProviderSimple` or `UiaRaiseAutomationEvent`
and there is not one hit. Windows answers a screen reader from inside the control classes
(`BUTTON`, `EDITTEXT`, `SysListView32`, `ToolbarWindow32`, `msctls_statusbar32` all implement
`IAccessible`), and it gives a dialog its Tab order from the `WS_TABSTOP` bits the template
declares, walked by `::IsDialogMessageW` (`Notepad_plus_Window.cpp:469`, run for every modeless
dialog). Neither answer arrives by itself on macOS, so this phase implements both — and then
measures them **from outside the process**, because reading back what the port's own code set is
the self-confirming trap Phase 76 wrote down.

**The oracle is a second process.** `tools/nppax` is an `AXUIElement` client: `nppax <pid>
[--depth N] [--actions] [--menubar] [--status]` asks `AXUIElementCopyAttributeValue` the same
questions VoiceOver asks — role, title, value, enabled, children, actions — and writes TSV. What
it prints is what a client gets, not what a method returned. Against a running port it reads
**55 chrome items**: `AXMenuBar` → 16 `AXMenuBarItem`; `AXToolbar` → 32 `AXButton`, each with
`AXPress` and the tooltip as `AXHelp`; the tab bar as an `AXTabGroup`; `AXGroup` "status bar" →
6 `AXStaticText`. The rule the phase established from that is **the accessible name is the string
the view draws**, vended as `AXTitle` — with one exception the measurement forced: the status bar
is static text, and static text is where AppKit puts the string in `AXValue`. The port's dump
(`NPP_QA_P79_AX_DUMP`) therefore carries the drawn string and the vended string on the same row,
and `dump` reports **`drawn vs vended: 0 row(s) differ`**, while `chrome` reports **0 problems**
against the outside tree and `tree` pins the 55 items byte for byte.

**The Tab order is joined on the reference's dialog templates, not on a description of them.**
`rcstops.py` parses `Notepad_plus.rc` and the 12 component `.rc` files the way the Windows dialog
manager reads them and **pins 61 dialogs / 956 controls / 360 tab stops**, which meant implementing
Microsoft's actual rules rather than a plausible summary: `WS_TABSTOP` **and** `NOT WS_TABSTOP`
are a tri-state, and a template that says neither is the third case (no `WS_TABSTOP` anywhere ⇒
every control is a stop); `NOT WS_VISIBLE` and `NOT WS_DISABLED` are read too, because the dialog
manager asks *visible* and *enabled* **before** *tabstop*; a `STATIC`/`LTEXT` carrying
`WS_TABSTOP` is a stop; a control line continues after a trailing `,` **or** `|`; and
`L"SysListView32"` is a control whose kind is a window class. Cross-checked against the raw text,
only 2 dialogs differ and both are explained by `NOT WS_VISIBLE`. One launch reports **20 dialogs,
496 controls, 165 stops**, and the join walks each window's template against its installed chain:

```
stops=100 hidden=18 disabled=5 other-page=31 not-a-stop=0 not-installed=0 missing=0
reach=0 kind=2 extra=2 not-rc-stop=55 order=6 explained=65 gap=0
```

`reach=0` and `missing=0` are the two that matter, and they are the phase's real claim: **there is
no control the reference lets you Tab to that the port cannot reach.** `gap=0` is what keeps the
rest honest — every differing row needs a home in `golden/exceptions.tsv` (62 rows: 52
`not-rc-stop`, 6 `order`, 2 `kind`, 2 `extra`), and `stale` runs the other half, failing a row
whose difference has *gone*. `mkexceptions.py` writes the file from the measurement so a citation
is the template line the parser actually read rather than one a human recalled — and then a human
wrote every reason.

**The delta in that line is bigger than any single row, and it is the two products' histories.**
52 `not-rc-stop` rows are not 52 defects: Notepad++'s templates follow the Windows convention that
a push button is not a tab stop (`PUSHBUTTON "OK",IDOK,…` carries no `WS_TABSTOP`, because Enter
activates the default button and the buttons are *clicked*), while AppKit makes every enabled
control a stop. So the port's Tab order is a **superset**: the reference's route is intact and Tab
additionally reaches what Windows expects you to click. Every one of the 52 is cited to the line
that keeps the control out, the 6 `order` rows to the layout decision that moves them, and the
2+2 `kind`/`extra` rows to the Style Configurator's two clickable labels — `LTEXT` with
`WS_TABSTOP` at `WordStyleDlg.rc:75-76`, borderless `NSButton`s here, because AppKit has no
clickable static. Where the reference builds a control in C++ instead of a template — its tab
strips (`TabBar.cpp:66-67`), the Plugins Admin list (`pluginsAdmin.h:113-116` →
`ListView.cpp:41-47`), the Shortcut Mapper grid (`BabyGridWrapper.cpp:31-34`) — `CODE_STOPS`
records the created style and the citation, because a `.rc` parser cannot see them and a join that
read only templates would call the port's control unexplained.

**The port's side is three rules and one loop, in `NppChromeAccessibility.{h,mm}`, and the two
halves of the harness call the same functions so they cannot disagree.** *On the screen the window
shows* (`NppViewIsOnScreen`): nothing hidden or transparent in the ancestor chain, and the view
**has a window** — because an `NSTabView` keeps only the page it is showing and
`-selectTabViewItemAtIndex:` *detaches* the other, so its controls report `isHidden=NO` with
`window=nil` (measured in a scratch `NSTabView` probe, not a file in this checkout); Win32's dialog manager says the same thing about a
property page that is not displayed. *A control at all* (`NppViewIsAppKitOwnView`): AppKit's shared
field editor (a subview *of the field being edited*, `NSTextView.h:429`) and an `NSTabView`'s own
strip and page holder are machinery — the reference has no line for either, since an `EDITTEXT`
edits itself and its tab strip is one control and therefore one stop. *Takes focus*
(`acceptsFirstResponder`, plus the `AXTable`/`AXOutline` roles that take it through a child), with
the reference's non-stop-ness preserved on the two clickable `URLCtrl`s (`URLCtrl.cpp:33` only ORs
in `SS_NOTIFY`) by `setRefusesFirstResponder:YES`. And the **loop**: `NppInstallDialogKeyLoop`
strings the stops into a closed chain, `NppDialogKeyLoop` walks it and `NppDialogKeyLoopIsClosed`
requires the last link to arrive back at the first — **counting links was the first version's
mistake**, because a chain that leaks out through an `NSTabView`'s internal view is exactly as
long as a closed loop. **30 install sites in 19 dialog files**, and the dump reports `cycle` for
all 20 windows with 0 stops the chain cannot reach and 2 deliberate declines (the two links).

**Five defects, all invisible to a feature test, because in every case the feature worked.**
(1) **Every drawn chrome item answered `AXEnabled=false`**, so VoiceOver refused to press the menu
bar, the toolbar and the tab bar — 55 controls that work. The cause is a method name: AppKit asks
`-isAccessibilityEnabled` (`NSAccessibilityProtocols.h:382`) and a custom `NSView`'s default is
`NO`; measured in `enabledprobe.m`, overriding `-isEnabled` alone answers the attribute not at
all. (2) **No dialog had a Tab order at all**: AppKit's default chain visits everything, chrome
included (the main window has **88** key-view edges), so Tab walked out of the dialog. (3) **The
chain leaked through tab views** — three controls on the UDL dialog's visible page had nothing
pointing at them, so the installer now points the relay and the two tab dialogs re-install on
`didSelectTabViewItem:`. (4) **The loop walked controls on pages nobody had selected** (the UDL's
three keyword edits and their Styler buttons), which is what the window-attachment half of
`NppViewIsOnScreen` names. (5) **The tab strip was two stops** — the `NSTabView` *and* the
`NSTabViewSegmentedControl` inside it — so one Tab press visited the same strip twice and the
harness reported a control the templates have no line for. Two AppKit facts fell out and are
recorded in `PLATFORM_MAPPING.md`: `refusesFirstResponder` is declared on `NSControl`/`NSCell` and
**not** on `NSView`, and a radio made with `setButtonType:NSButtonTypeRadio` on a switch-typed
button keeps `AXCheckBox`, so the type must be set at creation.

**What this phase does not prove, stated in the harness itself.** It does not prove VoiceOver
*speaks well* — it proves what the API answers (role, name, value, enabled, actions) and the order
Tab takes; how a given VoiceOver version phrases that is not the port's code. **Mnemonics are not
ported** (the Phase-72 delta), so the route to the menu bar is macOS's own `Ctrl+F2` and then the
reference's arrow/Return/Escape navigation over the tree this phase exposes. `reach=0` is measured
on what a fresh launch can build — the 20 windows the application can construct without a plugin,
a second document or a saved macro — and `dump` prints its totals so a window that failed to build
is visible rather than silently absent. `kind` parity is per-role, so `AXButton` for a clickable
`LTEXT` is written as a delta and not accepted. And the main window deliberately gets **no** loop:
Win32's main window has no dialog manager, so Tab in the editor types a tab, and the suite pins
both halves of that — the editor's content view is the focus owner and `NppDialogKeyLoopIsClosed`
is *false* for the main window.

**QA:** `qa/phase79/run.sh` — 8 steps (`rc` `dump` `chrome` `join` `stale` `golden` `suite`
`baseline`), green **8/8**: `rc` 61/956/**360** pinned, `dump` 20 dialogs / 496 controls / **165**
stops with `drawn vs vended: 0 rows differ` and 0 unreachable, `chrome` **0 problems** against the
outside tree, `join` **reach=0 missing=0 gap=0** with 65 explained, `stale` 62 of 62 entries still
buying something, `golden` byte-identical (join 20 windows, tree 55 items). Unlike Phase 78 this
phase **does** add an in-app block — 31 assertions in `_runPhase79SelfTests` — for what an outside
client cannot construct: a scratch window with a hidden ancestor, a detached tab page, a field
editor mid-edit, a link that refuses focus and must still fire, the relay through a tab view and
the loop re-installed after the page changes. The suite is therefore **199 / 159 / 3457** with no
corpus and **199 / 159 / 3556** with both, and because the block runs on every launch it belongs
to the **baseline**, not to a corpus: `qa/phase75`…`qa/phase78`'s pinned totals moved by +31
(3426→**3457**, 3471→**3502**, 3480→**3511**, 3525→**3556**), each with a sentence in the pin
comment saying whose 31 checks they are. `qa/phase78` **12/12**, `qa/phase77` **8/8**,
`qa/phase76` **5/5**, `qa/phase75` **5/5**, `qa/phase74` **4/4** and the `qa/phase73` hardening
sweep **8/8** all re-run green against those numbers. Debug and Release rebuilt with **0
warnings**. Every launch is sandboxed (`-settingsDir=` + `NPP_QA_INSTANCE_DIR` +
`NPP_QA_NO_DOCK=1`), the harness refuses to start while a port instance is running (the dump and
the AX read must describe the same launch), and the user's whole settings tree and `session.xml`
are **byte-identical** before and after with the Dock at **23** items — and this phase needed
**zero screenshots**, because an accessibility tree and a dialog template are both data.

**Known gaps:** none of parity. The named deltas are the **superset Tab order** (52 cited rows),
the **role** of a clickable static (`AXButton` where Windows reports static text, 2 rows), the
**6 order** rows where the port builds in reading order and the reference walks declaration order,
and **mnemonics**, which stay the Phase-72 delta. The named limitation is what a fresh launch can
build: `reach=0` covers the 20 windows that need no plugin, no second document and no saved
macro, and `dump` says which windows it saw.

---

## Phase 80 — Documentation completion: user guide, plugin dev guide, phase log ✅ (2026-12-10)

**Scope:** the row promised three documents. What it needed was a way for them to stay
true, because seventy-nine phases of prose had already accumulated eleven statements that
were no longer correct — the `Finder` class attributed to a source file the reference does
not have (it lives in `FindReplaceDlg.cpp`), a `colors.h` in the wrong folder, a
`pluginsAdmin.rc` range that ran past the end of a 41-line file, a line number attributed
to `NppIO.cpp` that belongs to `NppBigSwitch.cpp`, an `IDD_FINDINPROJECTS` that no
resource defines, a `getLocPathFromStr` attributed to `about.xml` when it is in
`Parameters.cpp`. A document nobody can check is a document nobody can trust after the
next refactor, so this phase is **the documents plus the machine that keeps them honest**:
`qa/phase80/` is a documentation gate with the same standing as a behaviour gate.

**The five documents.** `docs/USER_GUIDE.md` (how to use it: the window, the menus one
by one, the files and formats, the keyboard, what differs on macOS, troubleshooting,
and what is not implemented), `docs/SHORTCUTS.md` (every default key), and
`docs/PLUGIN_DEVELOPMENT.md` (writing for the port) join the six that existed;
`docs/PHASE_LOG.md` gained a generated index of all 84 phases with working anchors, and
`README.md`'s table gained the three new doors. `coverage` proves the index and `docs/`
name the same set of files in both directions, and that every harness folder explains
itself — 14 of them do.

**Generated where the data exists; prose where it does not.** Twelve tables now live
between `<!-- BEGIN GENERATED: name -->` and `<!-- END GENERATED: name -->` and are
rewritten from the file that owns the fact: the menu bar and the phase index from Phase
78's derived checklist, the status bar from `NppStatusBarView.h`'s enum, the settings
files from every `.xml` literal `NppCore/src/Parameters.cpp` uses, the key tables from
`kAccels[]` and `scintKeyDefs`, the six exports from the two loaders, the served
messages from the dispatcher's switch, the notification codes from their post sites, the
plugin layout from `bootstrapPlugins`, and the document index from `docs/` on disk.
`guide` compares byte for byte, so a rename, a moved line or a new menu row cannot
leave a table behind. `docs.py` imports Phase 78's `checklist.py` rather than re-parsing
the menu resource — **one fact, one implementation**, because a second parser is a
second chance to be wrong differently.

**`gaps` is the table this phase was for.** Parsing the dispatcher for command cases
whose body is only a comment found three commands that arrive and do nothing:
**Post-It**, **Distraction Free Mode** and **Summary**. `docs/FEATURE_CHECKLIST.md`
could not see them — it measures menu *rows*, and those rows are at parity — and each
dispatch case carried a comment naming a phase that had already shipped something else
(45 and 22, in the re-grouped pipeline). Now the list is generated from the switch: a
row disappears when someone implements the command, and a new one appears the moment
someone defers one. A gap nobody can see is a gap nobody fixes.

**What `cites` refuses to check, and why.** Every `file.ext:NN` citation must resolve to
a real file with a real line — 3,181 do, and that is a gate. Whether the citation's
sentence also *names* something inside the file it cites is **reported**, not demanded
(966 of 1,140 do; 672 of those within five lines of the cited range), failing only if
the number collapses. The reason is the shape of this corpus: a sentence that compares
two products cites one of them, so *"the reference's `AnsiCharPanel`, ported as
`NppAnsiCharPanel` (`ListView.cpp:45`)"* is correct prose whose citation names nothing.
A gate wrong often enough gets switched off, and then nothing is checked at all. The
unproved 174 are printed for a human, twenty at a time, and each one was read.

**Runtime files are excused by derivation, not by a list.** `session.xml` and the rest
of the settings tree are not in the checkout and never will be — they are what the
application writes. The excuse set is the same set the `files` table is generated from,
so the two cannot drift apart and a misspelt file name is still caught: a name nobody
derives is not on the list.

**The constraint that decided the shape of the fix.** The two stale deferral comments
are the phase's only code change, and each was written to keep the file's line count
**identical** — **1,500+ citations point at line numbers inside `NppCommandDispatcher.mm`**,
so an extra comment line would silently move every one of them, and the structural check
(file exists, line in range) would still pass while pointing at the wrong code. Line
numbers are a public interface in this repository's documents; editing a cited file is
editing its citations.

**Numbers that came out of writing the prose rather than going in:** the port's
`winKeyDefs` has **119 keyed rows**, `kAccels[]` renders **110** of them, and the other
**9** are the rows macOS would not let the port take — `Alt+F4`, `Ctrl+Ins`,
`Shift+Ins`, `Ctrl+Q`, `Ctrl+H`, `Ctrl+M`, `Ctrl+Shift+T`, `Ctrl+Shift+R`,
`Ctrl+Shift+P` — each now with its reason on the page instead of in a code comment. The
Encoding menu has **16** character-set families and **46** code pages, not the 17 and 51
this log's earlier entries implied; Preferences has **24** pages, not 19; the Shortcut
Mapper has **five** tabs, not three; the current reference's Encoding menu has no Decode
family, no ASCII↔HEX and no font settings (the font is the Style Configurator's Global
Styles). All four were this phase's own drafts being wrong, caught by the same gate that
caught the older documents.

**QA:** `qa/phase80/run.sh` — 8 steps (`log` `links` `cites` `guide` `plugin` `coverage`
`suite` `baseline`), green **8/8**, and six of them need no build and no launch at all:
a document is data. `links` walks 151 markdown links and 1,101 backticked paths across
13 documents; `cites` the 3,181 citations above; `plugin` proves both loaders resolve
exactly the six documented exports (and that `getInfo`, which the plugin *template*
exports, is resolved by **no** host in either product), that the served/relayed
`NPPM_*` split the guide quotes (49 + 69) is the split the switch makes, that §7.8 lists
no id the switch answers, and that 31 of the reference's 32 declared `NPPN_*` codes fire
here and every one is documented. Unlike every phase from 60 on, this one **adds no
in-app suite block**: the totals are the proof, unmoved at **199 / 159 / 3457** with no
corpus and **3556** with both, which is what "documentation only" means when it is
pinned rather than asserted. Debug and Release rebuilt with **0 warnings**. Every launch
is sandboxed (`-settingsDir=` + `NPP_QA_INSTANCE_DIR` + `NPP_QA_NO_DOCK=1`), the harness
refuses to start while a port instance runs, and the user's settings tree, `session.xml`
and `config.xml` are **byte-identical** before and after with the Dock at **23** items —
and this phase needed **zero screenshots**, because a citation, a menu row and a key
table are all data.

**Known gaps:** the three commands above — **Post-It**, **Distraction Free Mode**,
**Summary** — are the port's only commands that a menu offers and the dispatcher answers
with nothing, and no remaining phase owns them: 81 is packaging, 82 final regression, 83
release polish. They are named in `docs/USER_GUIDE.md`'s generated gap table, in the
dispatch cases themselves, and here, so the decision to ship without them is a decision
somebody makes rather than one nobody noticed. Everything else the guide claims is
covered by a row of `docs/FEATURE_CHECKLIST.md` or by a Tier-4 deferral with a reason.

## Phase 81 — Packaging: signed `.app`, entitlements, DMG ✅ (2026-12-10)

**Scope:** the row promised a signed bundle, its entitlements and a disk image. What
it needed was a way to ask an **artifact** questions, because an artifact is not
source: "the bundle carries what the installer lays down", "the seal is real", "this
entitlement is why plugins load", "the app runs off a read-only image" are not
readable out of a `.cpp`, and none of them can be confirmed by the process they are
about. So the phase's deliverables are a tool (`tools/package.py`), one plist
(`Resources/Notepad.entitlements`), one document (`docs/PACKAGING.md`) and a harness
(`qa/phase81/`) whose every number comes from a program the port does not own —
`codesign`, `spctl`, `hdiutil`, `lipo`, `plutil`, and the reference's own installer
scripts.

**Windows packages with three files** (`installer/packageAll.bat`,
`installer/nppSetup.nsi` + `nsisInclude/*.nsh`, `installer/sign-installers.bat`) and
ships four artifacts, all named `npp.<version>.<kind>.<arch>`. macOS has no installer
and no `signtool`: an application *is* its directory, and installing it is moving it.
The port therefore ships two artifacts, named by the reference's own stem —
`npp.8.9.9.1.Installer.arm64.dmg` (5.7 MB) and `npp.8.9.9.1.portable.arm64.zip`
(5.4 MB) — and the three kinds with no macOS form are named in the plan with the
reason each has none: an MSI has nothing to install, a bundle cannot be shipped
half-empty because its resources are hashed, and an uninstaller exists because
Windows keeps registry keys and a Start-Menu group.

**One version, in four notations.** The reference keeps its version in the
`VERSIONINFO` resource of `notepad++.exe` and spells it four ways
(`resource.h:20-30`): `NOTEPAD_PLUS_VERSION` "Notepad++ v8.9.9.1",
`VERSION_INTERNAL_VALUE` "8.991", `VERSION_PRODUCT_VALUE` "8.9.9.1",
`VERSION_DIGITALVALUE 8, 9, 9, 1`. The port had the same four numbers nowhere: the
bundle said `1.0` while the application reported `8.991`, a disagreement a user finds
by looking at Finder. `NppCore::version()` is now the single source (`{8, 9, 9, 1}`)
and the three strings are **derived** by the rules the reference writes above its own
defines — including the internal notation's odd rule ("if VERSION_DIGITALVALUE == 4,
7, 1, 0, then X = 4, Y = 71"), which is why 8, 9, 9, 1 is `8.991` and not `8.9910`.
`Info.plist` carries `CFBundleShortVersionString` 8.9.9 and `CFBundleVersion` 8.9.9.1,
`qa/phase81`'s `plan` step re-derives all four from the C++ source and fails if the
bundle, the artifact names or the Debug Info dialog's first line disagree.

**The install map: 26 destinations, 12 in the bundle, 14 Tier-4.** `_nppPath` is
`Contents/Resources` (the Phase-35 mapping), so the bundle *is* the install directory
and every file the Windows installer lays beside `notepad++.exe` is a claim the bundle
must answer. `qa/phase81/pkg.py` parses the `SetOutPath`/`File` pairs out of
`nppSetup.nsi`, `mainSectionFuncs.nsh`, `binariesComponents.nsh`, `themes.nsh`,
`langs4Npp.nsh`, `autoCompletion.nsh` and `functionList.nsh` — reading the
**destination**, because the auto-completion files are staged as `APIs` and installed
as `autoCompletion` — and requires a row for each of the 26, failing in both
directions. Each `shipped` row is then checked against the built bundle. Four files
were added to the bundle for this phase and are byte-identical to the reference's:
`LICENSE`, `tabContextMenu_example.xml`, `toolbarButtonsConf_example.xml` and the two
preinstalled Markdown UDLs.

**The one gap is written down rather than skipped.** The reference's *installer*
copies the preinstalled Markdown UDL into the user's `userDefineLangs` directory, so a
fresh Windows install has one user-defined language; the port's fresh launch has an
empty UDL list. Seeding the file is the small half — the reference's application never
writes there, its installer does, and the port has no installer. The large half is
that seeding moves the Language menu's dynamic tail, the one part of that menu
`qa/phase78`'s golden table cannot see (its 568 parity rows have no Markdown row to
compare). It needs its own adjudicated phase, so it is named in `docs/PACKAGING.md`,
in `pkg.py`'s output and here, and the bundle ships the files without seeding them.

**The seal, and the three behaviours it costs.** Windows signs a file; macOS signs a
seal — `codesign` hashes the executable and every resource, and a bundle whose
contents do not match its signature does not launch. `qa/phase81`'s `seal` step proves
the seal is real by **breaking it**, in the two ways a user would: a line appended to
`Contents/Resources/langs.model.xml` fails verification, and so does a new
`Contents/Resources/asNotepad.xml` — against an untouched copy that passes. That third
case is the phase's central fact, because three of the reference's behaviours are "put
a file next to the exe":

| marker | reference | port |
|---|---|---|
| `asNotepad.xml` | install directory (`Parameters.cpp:393-395`) | install directory **or** settings directory |
| `disableNppAutoUpdate.xml` | install directory (`Parameters.cpp:1933-1941`) | install directory **or** settings directory |
| `doLocalConf.xml` | install directory (`Parameters.cpp:1329-1330`) | **Tier-4** — its meaning is "settings live beside the exe", and a sealed bundle has no such place |

The first two keep the reference's **reading rule** and gain a second home
(`nppUserMarkerExists`, appended at the end of `Parameters.cpp`): the install directory
is still tried first, so a build tree and a portable `.app` behave exactly as before,
and the settings directory is only the place a user of an installed bundle can actually
write. The comment that claimed the marker was read "only from there … the user
settings folder is not consulted" was wrong for a packaged app and now says what the
code does. `run.sh`'s `markers` step measures the consequence rather than asserting it:
with the marker in the settings directory a second launch keeps its own window, and
without it the same second launch logs `handed 1 file(s) to the first instance` and
exits.

**Two entitlements, and one of them is load-bearing.** `--options runtime` (the
hardened runtime) is the macOS-only device with no Windows counterpart, and
`Resources/Notepad.entitlements` switches back exactly two capabilities — each key
with the reference's behaviour as its reason, and `pkg.py` fails if either side loses
its half. `com.apple.security.get-task-allow` is `false`, which is the same line the
reference draws in its own code (`verifySignedfile.cpp:33-40` compiles the signature
gate into Release and out of Debug). `com.apple.security.cs.disable-library-validation`
is the plugin ABI: the reference `LoadLibrary`s any DLL in the plugins folder with no
publisher check (`PluginsManager.cpp:141-172`), and the port ships no plugins of its
own, so library validation on would mean the plugin subsystem loads nothing, for
anyone, ever. The `plugins` step signs one staged bundle twice and launches both with
the example plugin installed, and the measurement is **not** what a prediction says:

| arm | the launch |
|---|---|
| with the entitlements file | 42 log lines, `NppPluginsManager: 1 plugin(s) loaded …`, the instance receiver is listening |
| resigned without them | 4 log lines, no window, no receiver, no plugin, and the system's own `sandbox_extension_issue_file_to_process failed … (Operation not permitted)` |

The expectation was a plugin-load error in the log. What actually happens is that the
**application does not start**. That is also why the build tree stays unhardened: the
Debug executable is a launcher for its own `@rpath` dylib, which validation refuses as
an unsigned image, and every `qa/phase*` harness launches the build product and
dlopens its unsigned plugin bundles. The hardened runtime is a property of the
artifact, and the artifact is what `tools/package.py` builds.

**The DMG, and what it proves.** `hdiutil create -format UDZO` gives a compressed
**read-only** image, and read-only is the point: it is the proof that the app never
needs to write inside itself, which is the property a Windows install directory
quietly permits. The volume carries five things — the app, the `/Applications`
symlink, `LICENSE`, and the two `_example.xml` files — and `run` launches the app
**from the mounted volume** with a settings directory that has never existed, reaching
its instance receiver in 2 s and writing five files where it was told to. `zip`
unpacks the portable package and verifies the *extracted* bundle: packing a bundle
with `zip` instead of `ditto` is the classic bug that survives `codesign` before the
archive and fails after it.

**arm64 only, and the measurement is the reason.** AGENTS.md fixes the port to Apple
Silicon, and a second slice is not a build flag: `ARCHS="arm64 x86_64"` fails at the
first Objective-C++ translation unit with `typedef redefinition with different types
('bool' vs 'signed char')`, because the SDK's `BOOL` is `signed char` on x86_64 and
`bool` on arm64 (`OBJC_BOOL_IS_BOOL`) while `NppPluginInterface.h:34` typedefs it as
`bool`. Reconciling the two is an audit of the plugin ABI's `BOOL` usage, which is a
phase with its own measurements, not a packaging phase with a flag. (The tempting
argument that x86_64's `char` is unsigned was measured and is false: `char` is signed
on both slices here.)

**Notarization is reported, never faked.** `notarize` refuses to run without a
`Developer ID Application:` identity and an explicit `--notarize`, and says what is
missing. The reference has no counterpart — `signtool` is local, nobody inspects the
binary — and the trap on this side is `spctl`: with "allow apps from anywhere" set,
`spctl --assess` answers *accepted* for everything and writes `override=security
disabled` in its reason, so the tool reads that string and calls the verdict
inconclusive. A machine with assessment disabled cannot tell a good signature from a
bad one; the seal, the flags and the entitlements are the checks that mean something
there.

**Phase 80's gate gained a document.** `docs/PACKAGING.md` was added to `PROSE` in
`qa/phase80/docs.py`, because a document outside that list is a document nothing
checks: 14 documents, 152 links, 1,127 backticked paths, 1,144 citations, 969 of them
proved and 175 unproved — the floor of 180 holds, so nothing was re-blessed to make a
check pass. Its four tables (`installmap`, `entitlements`, `artifacts`, `arch`) are
generated between the same `BEGIN GENERATED` markers, reusing Phase 80's
`replace_block` rather than re-implementing it, and the `arch` table is checked
against the three `OutFile` lines of `nppSetup.nsi:42-46` so it cannot drift.

**No in-app suite block, deliberately.** Twelve files across `qa/phase75`–`qa/phase80`
pin 3457 and 3556; packaging behaviour is proven by `qa/phase81` instead, so the
totals stay what every earlier harness expects — and the packaged bundle runs them:
`suite` stages the Debug bundle, signs it with the hardened runtime and the
entitlements, places the three test-plugin fixtures **beside** it (the suite dlopens
them from the app's parent directory, and a package ships no fixtures, exactly as the
reference ships no `bin\` build output), and reports **199 / 159 / 3457**; `baseline`
reports the same from the build tree.

**Verified:** `qa/phase81` 12/12 steps green (plan, bundle, docs, sign, seal, dmg,
run, zip, markers, plugins, suite, baseline); `qa/phase80` 8/8 with the new document
in `PROSE`; Phases 79, 78, 77, 76, 75, 74, 73 (and the six harnesses inside it) green;
Debug and Release build with **0 warnings**; every process this phase launched ended
by the harness, the image detached, the user's Dock at its 23 items, the user's
settings tree byte-identical and `session.xml` at `c7183bfac39649792b130de1e5a91988`.
**Next: Phase 82 — Final regression + side-by-side screenshot report.**

## Phase 82 — Final regression + side-by-side screenshot report ✅ (2026-12-10)

**Scope:** the row promised two things — re-run everything, and report the
screenshots side by side. Both turned out to be instruments rather than chores.
Re-running fifteen harnesses is worth doing only if "green" means the same thing for
all fifteen, which it did not: two harnesses exit 0 with a headline that says
`passed`, and a suite whose totals no longer add up is a suite that stopped
reporting. And a side-by-side screenshot report between two operating systems is
worth reading only if the comparison is over something interpretable, which a pixel
diff is not. So the phase's deliverables are three tools (`qa/phase82/sweep.py`,
`shots.py`, `labels.py`), one document (`docs/REGRESSION.md`) with six generated
tables, twenty-one composites in `qa/phase82/evidence/`, and **one fixed 1:1 delta**
that no check in the project could see.

**The delta, and why nothing saw it.** `Preferences ▸ Editing 2` drew its outer
group box with no title. `preference.rc:166` gives it `Non-Printing Characters`, the
Windows original draws it, and at the device row where the reference's capture reads
those three words the port's capture had **zero ink** — an empty frame, correctly
sized, correctly placed. It is fixed (`NppPreferenceDialog.mm:3667`, same line count,
so the 1,500+ citations into that file still land). Not one of the **3,556** suite
checks mentioned it; the page's own parity script had measured its checkboxes, which
were present, and its group box, which was the right size and had no words. A visual
claim needs a visual instrument, and a visual instrument needs the reference as an
oracle rather than an expectation someone typed in.

**`labels.py` is that instrument, and it is a join, not a diff.** The resource says
`GROUPBOX "Non-Printing Characters",IDC_STATIC,11,68,310,121`; the port says
`groupBoxAtX:11 y:68 w:310 h:121 title:@"Non-Printing Characters"`; both are dialog
units, which is the only reason the two sides can be joined at all. It parses every
`GROUPBOX`, `CHECKBOX`, `RADIOBUTTON`, `PUSHBUTTON`, `LTEXT`, `RTEXT`, `CTEXT` and
generic `CONTROL` (whose class has to be read out of its style bits and window class —
`BS_SPLITBUTTON` is a button, and `preference.rc`'s checkboxes are mostly `CONTROL`
lines) across **26 `.rc` files**, and every `groupBoxAtX`/`checkAtX`/`radioAtX`/
`pushAtX`/`labelAtX` call in `Sources/**/*.mm`, joining adjacent ObjC literals because
the port writes a long caption as several. Three normalizations, none of them this
port's invention: `""` and `\"` are one quote, `&&` is one ampersand while a lone `&`
is a mnemonic macOS does not draw (`docs/PLATFORM_MAPPING.md:220`), and an ObjC
`\u2011` is the character the resource writes literally. Result: **all 323 captioned
controls the port draws join to one resource caption at the same rect, and all 323
agree** — 320 of them at the exact rect, 3 at a widened box, which is the documented
font mapping (the resource's `70` DLU for `Windows (CR LF)` is Windows' 8 pt dialog
font; the port's mapping needs `100`, and the radio stays inside its group box,
`NppPreferenceDialog.mm:4439-4442`). 320 of the resources' 753 captioned rects are
reachable through the five helpers; the rest are dialogs built out of views that take
no DLU rect, and the pixel pairs cover those instead.

**`sweep.py` re-runs the family and re-pins its arithmetic.** Nine invocations cover
fifteen harnesses exactly once, because `qa/phase73/run.sh` is itself the family's
regression and re-runs 66, 67, 68, 70, 71 and 72; `plan` proves the coverage and
`show` proves the totals — **199** harnesses, **159** of them shell-or-python,
**3457** checks, **3502** with Phase 76's corpus, **3511** with Phase 77's, **3556**
with both. Every log is kept (`golden/logs/phaseNN.log`), so a row in the report is a
pointer and not an assertion. A row is green only if the exit status is 0 **and** the
log has no `FAIL` line **and** the headline does not say "fail": two of the nine,
`qa/phase74` and `qa/phase75`, exit 0 with a headline that says `passed` rather
than `OK` — **a return code is not a result**, and only the log tells them apart.
And the sweep's first real finding was in the family, not the port: a **bare launch**
started by `qa/phase70`'s Services verb — Launch Services answered the verb by running
a sibling harness's sandbox copy, which that file's build-tree-only kill pattern could
not see — rewrote the user's own `langs.xml` and `stylers.xml` and then took every
later launch of this build, which is what made another harness's suite never finish
twenty minutes later. `qa/phase70` now matches any copy of this build
(`Contents/MacOS/Notepad`, which still cannot match the CrossOver container), ends the
instance it does not track, restores from the pre-verb bytes whatever the bare launch
wrote, and reports it in a `WARN`; `sweep.py` snapshots the user's tree before each
invocation, restores anything that moved and fails that row with the file names in it;
and every harness is invoked with `KEEP=1`, because the first red row had already
deleted the log that explained it. The same hunt found a second hazard, pointing the
other way: every harness ends stray instances with `pkill -9 -f`, matching a substring of
a path, and `pkill -f` tests the expression against a process's whole command line — so
the pattern also matched any process that merely *named* the bundle in its arguments
(measured: `pgrep -f` returned a `python3 ... --watch
/Users/x/Notepad++.app/Contents/MacOS/Notepad++` beside the real instance, and one of this
phase's own monitoring shells was killed by the sweep). All 26 files that carry the
pattern now anchor it at `^[^ ]*/`, so the match must begin at `argv[0]`: wide enough for
a copy of the build in any sandbox, still unable to reach the CrossOver container. And the
failure branches now carry evidence instead of adjectives — `run_suite` (Phases 76-79)
reports whether the suite process was signalled, exited by itself, or was ended by the
harness, and prints the log's last lines that are not `NSEventModifierFlagFunction` noise,
which is what filled every tail they used to print. `docs/REGRESSION.md`'s "What the sweep
found in the harnesses" is the account, and `qa/phase73`'s failure branch — a `<History
/>` inside backticks that zsh ran as a command substitution, in the one path that only
executes when something is wrong — is escaped. And the sweep's last own goal was structural
rather than incidental: `sweep.py run` deleted its own golden table at the start, so for the
length of every sweep the file `docs/REGRESSION.md` cites by path did not exist while
Phase 80's gate was checking that cited files exist — and an interrupted sweep destroyed the
previous sweep's evidence. The table is now never missing and is written by rename, so a
reader sees either the whole old table or the whole new one.

**`shots.py` compares what the two windows say.** Twenty-one pairs, catalogued from
the phases that took them, with the adjudication each phase wrote and the file that
holds it; `catalogue` fails if any reference capture under `qa/` belongs to no pair,
because a capture no report shows is a measurement nobody reads. Only 12 pairs are the
same window at the same scale — the rest are crops, 1x witnesses and title bars — and
of those 12, **all 12 have the same device width to within 2 px**; the heights differ
because CrossOver's title bar is 29 pt of `#303030` that is not the port's to match
(`docs/PLATFORM_MAPPING.md:663`) and the reference's vertical dialog unit is 8% taller
than the port's, which is the documented font mapping, not a drift.

Four rules keep the report honest, and each one exists because the naive version
lied:

| rule | why |
|---|---|
| geometry only where the two halves are the same window | 9 of 21 pairs are crops at different scales; "the widths differ" is a finding only when they were comparable |
| a word folds as Vision noise only if it is a near-miss **at the same place** (32 px across, 48 px down — the two dialogs' measured layout drift), one partner per candidate | a loose threshold folded the port's missing group title away as OCR error: `characters` and `character` are one edit apart, 325 px apart in x |
| a scrollable list is compared by **row count**, not by words | which rows a list shows depends on where it is scrolled and which row of the list beside it was clicked; how many fit is the box, and the box is the same box (the Language list holds 13 rows in both halves; the File Association reference capture's list is empty because nothing was selected, so that count is gated against the archived capture, not the reference) |
| the Windows reference referees every disagreement, in both directions | an archived capture is a witness, not the standard: the Language list was scrolled to `YAML` in the archived half and starts at `ActionScript` in the current build and in the reference, so gating on the archived words would have blessed the wrong behaviour |

**The shipping build, in the states that were adjudicated.** Eleven states are
reproducible from the current sources through the same `NPP_QA_PHASE*` hooks, and
**all 11** match: width identical to the reference and to the archived capture, no
word lost that the reference shows, one state (`editing2`) gaining `non`, `printing`,
`characters` — the three the reference always had and the port had stopped drawing.
The Run dialog's archived half had the fixture's command in its combo where the
current build and the reference are both empty, which is why the referee is the
reference and not the archive.

**One tool was producing evidence-shaped noise, and this is the phase that noticed.**
`tools/nppshot.py port` shot "the largest normal-level window of the pid", which for a
Preferences state is the port's **main window** (1000x672 pt), not its dialog
(870x385 pt): ten dialog states produced ten byte-identical captures of the main
window, the comparisons passed, and they meant nothing. `nppshot port` now takes
`--title` (and `--wait MARKER`, so a later phase can shoot another phase's hook state
sandboxed), and `biggest_named` refuses to guess. A tool that photographs the wrong
window is worse than no tool, because it looks like evidence.

**The live comparison.** `fresh` photographs the running CrossOver reference and the
build from these sources in the same minute and hands both to Phase 75's band model:
**11 OK, 6 adjudicated, 0 FAIL, 0 missing** (`golden/fresh-mainwindow.log`). It is the
report's only pair with no archived half at all, and 21 side-by-side composites land
in `qa/phase82/evidence/` with an `index.tsv` that names both halves of each.

**Known to differ, and unchanged by this phase.** The vertical dialog unit (8%: a
120-DLU list is 179.5 pt here against 194.5 pt there; inside the box the two halves' language lists both hold 13 rows, so the difference is the box's height rather than the row count); the title bar (CrossOver's, 29 pt); mnemonic underlines (Windows
draws them, macOS has no convention); popup geometry (an accelerator gutter and an
icon margin an `NSMenu` does not have); the status bar's line-ending field, which
describes the document each side happens to have open. Each is written where its
subject's mapping table lives, and the `why` column of every table in
`docs/REGRESSION.md` points at the file that says so.

**Verified:** `qa/phase82` 11/11 steps green (plan, sweep, catalogue, measure, labels,
reshoot, compare, fresh, compose, report, evidence); the sweep re-ran all fifteen
harnesses with **199 / 159 / 3457** and **3556** unmoved; `qa/phase81` through
`qa/phase73` (and the six harnesses inside 73) green; `qa/phase80` 6/6 with
`docs/REGRESSION.md` in `PROSE`; Debug and Release build with **0 warnings**; every
process this phase launched ended by the harness, the user's Dock at its 23 items, the
user's settings tree byte-identical and `session.xml` at
`c7183bfac39649792b130de1e5a91988`. **Next: Phase 83 — Release polish + handover.**

---

## Phase 83 — Release polish + handover ✅ (2026-12-10)

**Scope.** The row said *release polish + handover*, and the honest reading of that is
that the phase's subject is not a feature but the project's own prose. Eighty-two
phases had produced a program, a package, and roughly five thousand lines of
documentation that everybody had been believing. So this phase built two documents
whose every number is generated (`docs/RELEASE_NOTES.md`, `docs/HANDOVER.md`), one
harness that fails when a document and a measurement disagree (`qa/phase83/run.sh`,
eleven steps), and one audit of the sentence the whole project has been earning: *is
every piece of the Windows program either ported or replaced by a documented macOS
equivalent?*

**The audit, and the number it got wrong first.** `qa/phase83/audit.py` counts two
ledgers from source. Its first draft reported that the port answered **70** of the
reference's 118 published `NPPM_*` messages. That number was wrong in the most
convincing way available: it counted a message as answered if the port's source
mentioned it *anywhere*, and 21 of those mentions were comments describing what the
port does **instead** of the message — `NppFunctionListPanel.mm:1631` explains
`NPPM_DMMSHOW` to the reader without ever answering it. The real number is **49**, which
is what `docs/PLUGIN_API.md` has always printed, because `qa/phase80` parses the
dispatcher's `switch` instead of grep-ing the tree. The audit now asks Phase 80's parser
(one implementation per fact) and adds the state grep could never express:
**recognised** — a `case` that exists and answers nothing, which is `NPPM_GETMENUHANDLE`
and is the difference between a message that is not implemented and one that *looks*
implemented to the plugin author reading it. Final count: 118 published (plus **114**
`NPPM_INTERNAL_*` in `resource.h`, excluded because a plugin cannot send them), **49
served, 1 recognised, 56 to implement, 6 deprecated, 6 with no counterpart**.

**`🔜` is retired, because ten rows were lying with it.** The mechanism ledger's legend
offered `✅ done` and `🔜 planned (phase)`. Measured, **ten rows carried `🔜` about work
that had shipped**: the `config.xml` bootstrap (Phase 21), the plugin router (62), the
`CRITICAL_SECTION` replacement (6), GDI printing (59), the directory scan (28,47), the
dialogs and controls (25–60). Nobody had read those ten rows in fifty phases, because a
row with a phase number in it looks like a promise rather than an error. The legend now
offers `✅`, `⏳` (partial, **and the missing part is a named open issue**) and `🚫` (no
counterpart, **and that is a documented decision**), and `audit.py mapping` fails the
file if any row still carries `🔜`, carries no marker at all, or carries `⏳`/`🚫`
without naming where its gap is written down. The ledger: **548 rows — 540 ported, 4
partial, 4 with no counterpart, 0 planned.**

**Three more claims that did not survive being checked.** All three were in
`PLATFORM_MAPPING.md`, all three were plausible, and all three had been cited by later
phases:

- line 58 said the updater's publisher gate is **`SecStaticCode`** with a Team-ID check.
  `grep -rn "SecStaticCode" Sources/` is **empty**. `NppUpdater.cpp:252` implements the
  reference's `SecurityGuard::checkModule` as the reference's *Debug* behaviour — the
  Release arm is compiled out under `NDEBUG`, and the pinned identity strings are kept
  in the parameters the helper would check. The row now says which arm is live and why
  the other cannot be exercised on an ad-hoc-signed host.
- line 33 said the plugin-facing docking surface was answered by the router, citing
  `NppCommandDispatcher.mm:16454`. That line is a **comment**; the dispatcher has no
  `case` for any of the four `NPPM_DMM*` messages, and the port's own panels reach the
  docking manager by direct method calls. The row now distinguishes the mechanism, which
  is ported, from the messages, which are not served — the distinction a plugin author
  actually needs.
- the release notes' first draft told a user to verify the download by running the suite
  from the DMG. The Release bundle **cannot run the suite**: it is `#if DEBUG`
  (`AppDelegate.mm:1693-1726`), because its ~30 activations each buy a Dock tile and a
  suite launch must therefore stay an accessory process. The notes now say so as a
  limitation, give the command that works, and `run.sh` runs the suite in a
  **packaged Debug** bundle — staged and signed by the same tool with the same flags as
  the artifact — which is the only honest way to ask the question at all.

**And the audit found a bug in itself, late, by arithmetic.** Its `deprecated` rule asked
whether the word `DEPRECATED` appeared in the message's own description, and reported
**seven** deprecated messages where the reference has six. The seventh was
`NPPM_ADDTOOLBARICON_FORDARKMODE`, whose comment reads *"Use
NPPM_ADDTOOLBARICON_FORDARKMODE instead obsolete NPPM_ADDTOOLBARICON (DEPRECATED) which
doesn't support the dark mode"* — the word is in its description and every syllable of it
describes a different message, so the rule had marked the migration target as deprecated
and quietly taken it out of the gap list. `reference_deprecated` now matches the
reference's own convention (the name ends in `_DEPRECATED`) or a marker attached to that
message's own signature, and the count is **6 deprecated, 56 to implement**. Two things
make it the phase's best example. It is the same failure as the 70-vs-49 — a classifier
reading a comment for fact rather than for meaning — and it hid inside a table whose rows
still summed to 118, so nothing was arithmetically wrong: what exposed it was writing the
same surface out twice, once grouped by what the dispatcher does and once by why, and
watching the two decompositions disagree. A generated number can be self-consistent and
still be false; only a second, independent way of counting the same thing catches that.

**The documents.** Six generated blocks between the two files: the release state
(version, artifact bytes, SHA-256, signing identity and hardened-runtime flag as
`codesign` reports them, architecture as `lipo` reports them, the suite totals as the
packaged bundle reported them), the open issues (every non-`✅` ledger row, in the
ledger's own words), the plugin-API gap (message by message, with the reference's own
comment), the harness ladder (every phase's own `run.sh`, its README's claim, and
which of them ride inside `qa/phase73`), and the limitations. **Nothing is typed**, and
the gate runs both ways: a gap that got fixed and is still advertised fails as hard as
one that grew in silence. The handover states its gaps with their sizes on purpose —
"The port is 1:1 with Windows" is not printed anywhere in this tree, because it is not
true in every corner and a document that flattens that transfers the cost to the reader.

**The harness, and what it measures.** Eleven steps: `plan` (the reference's own
`VERSION_PRODUCT_VALUE` is the version the artifacts are named after — the fifth
notation, and the one outside this tree); `audit`; `manifest`; `provenance` (**the DMG
and the zip carry the same 448 files and the same executable digest**, both verify under
`--strict`, both carry the two entitlements); `docs` (the six blocks, then all six
`qa/phase80` gates over 15 documents); `suite`; `artifact` (the shipped bundle launches
from the mounted read-only image, reaches its instance receiver, and reports the version
its file name claims); `regression` (Phase 82's pinned totals, both report generators,
and its `evidence` step **run by Phase 82's own script** — that script is the only
statement of what its evidence set is, and a second copy of a list is a list that
drifts); `handover`; `evidence`; `clean`.

**An incident, written down because it is the phase's best evidence.** The final
certification failed twice on the night of 2026-12-10, and both failures were true and
neither was a code regression.

The first was the suite: `3454 passed, 3 FAILED`, all three in Phase 45's Shortcut Editor
focus checks. That block makes the application active and its dialog key for 0.6 s, and a
suite launch stays accessory so the user's Dock is never touched — which means it can only
win the foreground when nothing else is holding it. The log said
`p45-suite: modal turn active=0 key=0`, and ninety seconds of sampling the frontmost
process found a third-party application pinned there for every sample. The same build
answered `ALL 3457` once the foreground was free. The suite is not wrong; it cannot prove
itself while another application owns the screen, and `docs/HANDOVER.md` now states the
symptom to look for rather than leaving the next person to rediscover it.

The second failure was mine. To find out whether the focus failure was
packaging-specific I ran the suite binary by hand and pointed it at
`-settingsDir=/tmp/p83-probe/settings` — a directory I had not created. The port ignores
an invalid `-settingsDir`, exactly as the reference does (`Parameters.cpp:1416`: "is not a
valid directory. This argument will be ignored"), and booted into the **user's real
settings tree**, rewriting three of its six files. All six are byte-identical to the
accepted baseline again (`config.xml 0afe245b…`, `langs.xml e8591c2e…`,
`stylers.xml d6513351…`), recovered from the per-phase tree snapshot Phase 82's sweep
keeps in `/tmp/p82-sweep-tree/phaseNN/`; the stray `themes/` fixture the suite had written
there is removed, and `session.xml` never moved. The `mkdir -p` in front of every launch in
this family is load-bearing, and that is now written down where it will be read.

And the incident exposed a bug in the harness I had written that same evening.
`step_clean` diffed `$TREE_BEFORE` against `$TREE_AFTER` and left `$TREE_AFTER` to be
written after the step loop — so it compared the tree with the state the *previous* run had
recorded. A lagging witness: it blamed the current run for damage done before it started,
and it could equally have forgiven damage a run did whenever its predecessor had done the
same. Every other harness in the family snapshots inside the step (`qa/phase74/run.sh:476`,
`qa/phase78/run.sh:477`, `qa/phase81/run.sh:595`, `qa/phase82/run.sh:290`); Phase 83's does
too now. The check that caught my damage caught it by accident, and an accidental witness
is not a witness — the same lesson the audit's `deprecated` rule taught that afternoon,
twice in one day.

**Verified.** `zsh qa/phase83/run.sh` **11/11** — and twice: the accepted run starts from
the end state of a green run and passes unchanged, which is what proves a green run leaves
the documents regenerated from the totals they quote rather than a timestamp behind them;
suite **199 / 159 / 3457** inside the
staged, signed Debug bundle; `qa/phase80` 6/6 with the two new documents in `PROSE` and
`DOC_WHY`; `qa/phase82` `report`/`evidence` green and its pinned totals unchanged at
**199 / 159 / 3457** (3,556 with both corpora); `qa/phase73` sweep **8/8**; both
configurations rebuilt from a **cleaned** derived-data tree on 2026-12-10 — 308 compile
steps each, `** BUILD SUCCEEDED **`, **0 warnings** (reproduce with
`xcodebuild … -derivedDataPath build/DerivedData clean build`, `docs/BUILD.md`); every
process this phase launched ended by the harness; the user's Dock at its 23 items, their
settings tree byte-identical and
`session.xml` at `c7183bfac39649792b130de1e5a91988`; the CrossOver reference untouched
and unactivated — **this phase took no screenshots, because both of its ledgers are
data.**

**One number the next phase should know.** `docs.py cites` now resolves **3,396**
citations, of which **179** name nothing in the file they cite, against
`PROVE_FLOOR = 180`. The 179 are the pre-existing ones — a sentence comparing two
products may cite either side, and the checker is out of its depth there — but the
margin is now one claim wide. Whoever adds a document next should read the printed
notes and move the floor deliberately, which is what the comment above it asks for,
rather than tripping over it by accident.

**The lesson, for whoever reads this next.** Phase 82's was *the least tested code is
the code that runs when something is wrong*. This phase's is its prose twin: **the least
tested artifact in a software project is the document that describes it** — and the
counts in it are the part that rots fastest, because a wrong sentence about a function
gets noticed when the function is read, and a wrong count is read by nobody until it is
quoted. If a number is in a document, generate it; if a gap is in a document, give it a
size and a pointer; and if a legend offers a reader the word "planned", something has to
fail when the plan outlives the pipeline.

**The pipeline is complete: 84 of 84.** `docs/HANDOVER.md` is where the next piece of
work starts.

**Two things that happened after the run was accepted, because a pipeline that ends at
"all green" stops being a pipeline.** The user asked to put the tree under version
control themselves, which turned Phase 83's `git init` advice into a deliverable, and the
first thing that fell out of it was a gate of mine measuring the wrong thing:

- **`clean` asserted the Dock held 23 items.** That was true at the accepted run and
  false 58 minutes later because **the user opened Xcode**: 23 → 24, and the step failed
  a run that had touched nothing of theirs. Every other harness here (`phase73`, `77`,
  `78`, `81`, `82`) measures the Dock as a *delta* across the run, which is the invariant
  the port actually owns — a launch that stays accessory never buys a tile, so a tile
  left behind is exactly a difference. `clean` now measures the same way and prints the
  accepted count as a witness rather than a verdict. An assertion about the state of
  somebody's machine is not a regression test: the number that reads as a baseline is
  usually somebody's Tuesday evening.
- **The project file is now tracked, because "clone it and it builds" is the contract.**
  The first `.gitignore` ignored `NotepadPlusPlus.xcodeproj` on the reasoning that it is
  generated — technically true, and useless to a person who clones the repository and
  presses Build. The rule is reversed, and the reversal was measured rather than
  argued: exactly the tracked set (1,679 files, 47 MB, of 14,035 files and 2.0 GB) was
  copied into an empty directory and built Release with no `xcodegen` and no `build/` —
  **308 compile steps, 0 warnings, BUILD SUCCEEDED**, and the bundle launched and
  reported `8.9.9` / `8.9.9.1`. `project.yml` is still the source of truth, so a new
  source file and a regenerated project now have to travel in one commit; that is the
  price of shipping a generated file, and `docs/BUILD.md` and `docs/HANDOVER.md` say so.
- **The Build button did not build the program this port ships.** The scheme's Run action
  was pinned to `Debug` and the project's `defaultConfigurationName` is `Debug`, so ⌘B and
  ⌘R produced a Debug build — visible in the user's own session, where the 23:44 run wrote
  `Build/Products/Debug/…` and Xcode's DerivedData held no Release product at all. The
  scheme's default is now **Release** in `project.yml`, regenerated with `xcodegen`, and
  the regeneration is itself the evidence that `project.yml` was the only thing that
  changed: `project.pbxproj` came out byte-identical (same MD5) and only the scheme
  differs. `xcodebuild -showBuildSettings` with no `-configuration` — which is what the GUI
  asks — now answers `CONFIGURATION = Release` with `ENABLE_NS_ASSERTIONS = NO`, and the
  explicit Debug flip still answers `CONFIGURATION = Debug` with `DEBUG=1`; both build
  clean. Every harness and tool here names `-configuration` explicitly, which was checked
  *before* the flip rather than discovered after it.
- **And flipping it exposed something the documents had said backwards.** Measuring the
  Release executable to confirm what a production build is found 423 self-test methods
  among its 14,089 code symbols, an upper bound of 0.8 MB of its 4.3 MB of code: only the
  road to the suite is `#if DEBUG`, not the check bodies, so the shipping artifact carries
  the whole 3,457-check suite as unreachable code with its strings attached. The documents
  said "the suite is `#if DEBUG`", which is true of the road and misleading about the
  code; `docs/BUILD.md` and `docs/HANDOVER.md` now say which is which, and name the
  megabyte as work rather than leaving it as a surprise for whoever next looks at a binary.
- **The user found a launch defect, and the port was 1:1 faithful when it showed it.**
  Pressing ⌘R opened no document: it asked, twice, whether to create
  `"/-NSDocumentRevisionsDebugMode"` and `"/YES"`. Those are not the port's invention —
  they are `Notepad_plus::doOpen`'s own `CreateNewFileOrNot` prompt (`NppIO.cpp:363-380`),
  reached because the reference's file list is "whatever a flag did not consume"
  (`winmain.cpp:871-887`) and the Xcode GUI injects `-NSDocumentRevisionsDebugMode YES`
  into every launch of a bundle declaring `CFBundleDocumentTypes`. That pair is in none of
  our launch descriptions — not the scheme, not `project.yml`, not the built `Info.plist` —
  and Windows has nothing like it, so the port was answering a question the Windows program
  is never asked, faithfully, and the answer was unusable. `nppStripAppKitArgumentDomainPairs`
  now drops that pair where every flag has already erased itself, so it sees exactly the
  reference's leftovers and nothing else: `-NSDocumentRevisionsDebugMode YES`/`NO` and no
  arguments both boot to one empty `new 1`, a file argument still opens, a file actually
  *named* `YES` still opens, the pair plus a file opens the file alone — and
  `-NSDocumentRevisionsDebugMode MAYBE` still prompts, which is the proof that the rule is
  narrow and that the diagnosis was right.
- **And the fix crashed before it worked, which is the part worth keeping.** The first
  version erased the pair with `it = params.erase(nextIt); it = params.erase(it);`. Erasing
  the last token on the line returns `end()`, so the second erase was `erase(end())`, and
  libc++'s hardening assertion killed the process before it had a window:
  `__position != end() failed: vector::erase(iterator) called with a non-dereferenceable
  iterator`. The reference's `stripIgnoredParams` (`winmain.cpp:415-427`) does the same job
  by *discarding* the first erase's return value; the loop was copied, and the reason it is
  shaped that way was not read. Copying a shape without its reason turned a pop-up into a
  crash — and it is why the matrix above was run against the rebuilt binary rather than
  against the argument.
- **The Build button now builds inside the repository.** Products used to land in
  `~/Library/Developer/Xcode/DerivedData/NotepadPlusPlus-<hash>/`, a folder keyed by the
  checkout's path and invisible from the project, while `tools/package.py` read
  `build/DerivedData` and every harness passed that same directory as `-derivedDataPath`:
  so a GUI build produced something nothing else could find, and the packager told someone
  who had just pressed Run that the Release bundle "is not built". `project.yml` now pins
  `SYMROOT` and `OBJROOT` to `build/DerivedData`, keeping Xcode's own `Build/Products` and
  `Build/Intermediates.noindex` shape, so the button, `xcodebuild` and the harnesses all
  read and write one tree and "Show Build Folder in Finder" opens a folder inside the
  checkout. Measured: a build with no `-derivedDataPath` at all — the button's own shape —
  compiled 308 steps with 0 warnings into `build/DerivedData/Build/Products/Release/`, and
  `package.py plan` found it there. One consequence worth knowing, because it is the kind
  only a measurement finds: **a project-level `SYMROOT` beats `-derivedDataPath`**
  (verified with `-showBuildSettings`), so `qa/phase77`'s separate
  `build/Release-DerivedData` silently stopped being honoured and its Release bundle began
  landing in the shared tree — which is why that harness now names the shared path. Its
  budgets still hold; it was measured. `build/` is git-ignored, so a clone creates it on
  its first build.
- **The product path lost its `DerivedData/Build` wrapper: products are at
  `build/Products/<Configuration>/`.** The bullet above kept Xcode's own `Build/Products`
  shape inside a root named `build/DerivedData`, which produced a path that said "build"
  twice with an unrelated word between them, and it was only that way because the harnesses
  had once been handed `build/DerivedData` as a `-derivedDataPath` and Xcode always creates
  `Build/Products` inside whatever root it is given. Pinning `SYMROOT` and `OBJROOT`
  directly removes the need for that root, so the products are now `build/Products` and the
  intermediates `build/Intermediates.noindex`. Both still have to be pinned: pointing
  `SYMROOT` at `build/` alone is what produced the loose siblings — `NotepadPlusPlus.build`,
  `XCBuildData`, `EagerLinkingTBDs`, `ExplicitPrecompiledModules`, `build/Debug` — that had
  been sitting in `build/` since November, 100 MB of it, next to 309 MB of
  `build/Release-DerivedData` that no script referenced any more. All of it is deleted;
  `build/` now contains exactly `Products/`, `Intermediates.noindex/` and `pkg/`.
  `-derivedDataPath` is gone from the one script that still passed it, because pointing it
  at `build/` is precisely how those siblings come back; Xcode keeps its logs and index in
  its own `~/Library` DerivedData, which is where they belong and where the Build button had
  already been putting them. 44 lines across 37 files named the old path. Measured after the
  change: the button's own build shape compiled 308 steps with 0 warnings into
  `build/Products/Release/`, the same for Debug, `package.py` found the bundle there, the
  release harness passed 11/11 with the suite at 199 / 159 / 3457, `qa/phase77` measured its
  budgets from the new path, and all six document gates passed.
- **A claim made in the bullet above was wrong, and the correction is the more useful
  finding.** It said the DMG and zip came out byte-identical to the artifacts of record and
  offered that as proof the relocation changed no shipped byte. It was wrong twice. First,
  the artifacts were not rebuilt by that harness run at all — their timestamps were still
  2026-12-10 19:23, so what matched was the previous release's own output, and the manifest
  step had simply re-recorded it. Second, and this is the property worth knowing before
  anyone else reads that golden as a guarantee: **`tools/package.py all` is not
  reproducible.** Two runs minutes apart on an unchanged tree produced 5,961,962 and
  5,960,787-byte images with unrelated digests, because the ad-hoc signature's CDHash and
  the volume's own timestamps are inside the image. The consequence is a rule: the digests
  in `golden/release.tsv` and in the two generated document blocks are a record of ONE
  packaging run, not a reproducibility gate, and `release.py check` therefore fails the
  moment anyone repackages. Doing it properly after this change — `package.py all`, then
  `release.py manifest`, then `release.py docs --write` — is what put the new numbers in
  `HANDOVER.md` and `RELEASE_NOTES.md`. What the relocation actually cannot change is the
  program: `strings` finds no occurrence of the build path in the binary, so no build
  directory name is baked into the product.
- **A path rename turns process patterns into silent no-ops, and that is the dangerous part
  of this change.** Six sites in the Phase 71 and Phase 72 screenshot harnesses killed and
  counted instances with a pattern built from the old path. Against the new path that
  pattern matches nothing: `pkill` returns failure into a `2>/dev/null`, the "instances
  after: 0" line still prints its reassuring zero, and a harness that believes it cleaned up
  after itself leaves windows on the screen and a settings tree half-written. Found by
  grepping for the process patterns rather than the path, because the path grep had already
  reported the tree clean. They now use the same anchored bundle-executable pattern the rest
  of the harness family uses, which is path-agnostic and, per the Phase 70 note, was adopted
  there precisely because a build-tree-only pattern was too narrow. Verified with a regex
  test against a real argv: the new pattern matches the build instance and does not match
  `Contents/MacOS/Menu Helper` or the CrossOver reference's `wine64 notepad++.exe`.
- **A Release build now packages, so the artifacts cannot drift behind the program.**
  `project.yml` adds a final build phase to the app target that runs
  `tools/package.py all` and then re-records the manifest and the two generated document
  blocks. The measurement that made this affordable is that packaging costs **8 seconds**
  against a four-minute build; the measurement that decided its shape is that the obvious
  place to put it does not work. A scheme post-action looks like the natural home — it runs
  after the build, so the bundle is certainly finished — and the first version was written
  that way, guarded on `$CONFIGURATION` and `$SRCROOT`. It did nothing at all, and it took
  reading the `xcodebuild` transcript to see why: Xcode set up the action, dumped the
  environment it was handed, and that environment is **35 shell variables and nothing
  else** — no `SRCROOT`, no `CONFIGURATION`, no `ACTION`, no `PROJECT_DIR`. A scheme script
  action does not know which project it belongs to or what was just built, so every guard
  failed and the script exited quietly, leaving a green build and a stale DMG. A build
  phase inside the target does get the full build settings, and that is where it lives.
  The second dead end was the tidier structure: an aggregate target that depends on the app
  and packages afterwards, which is what a reader would reach for first — `xcodegen` 2.49.1
  rejects both `type: aggregate` and `type: none`, so there is no aggregate target to have.
  The accepted trade-off is that a build phase runs before Xcode signs the bundle, and
  `qa/phase83` proves it is harmless rather than assuming it: the image produced by the
  hook passes `provenance` (same file list and executable digest as the zip,
  `codesign --strict`, both entitlements) and `artifact` (boots from the mounted read-only
  image and reports 8.9.9.1), because `package.py` copies the bundle and signs the copy
  with its own identity, hardened runtime and entitlements.
- **Three guards, each tested rather than reasoned about.** A Release build with the
  artifacts deleted recreated both images and re-recorded the manifest. A Debug build left
  the image byte-for-byte unchanged. `NPP_QA_NO_PACKAGE=1` on a Release build printed the
  skip and left it unchanged. The `CONFIGURATION` guard is the one that matters most:
  `package.py` reads the *Release* bundle, so packaging on a Debug build would re-issue the
  previous Release image and hand it over as fresh — a stale artifact that looks current is
  worse than a missing one. `ACTION` keeps clean and analyze from producing artifacts. The
  escape hatch exists because a scripted Release build must be able to say "build only";
  no harness needs it today, since `tools/build_and_screenshot.sh` is the only script that
  invokes `xcodebuild` and it builds Debug. The nuisance is deliberate and documented in
  `BUILD.md`, `PACKAGING.md` and `HANDOVER.md`: packaging is not reproducible, so every
  Release build dirties `golden/release.tsv` and the two generated documents, and the
  alternative — leaving the release gate red after every build — would train everyone to
  ignore red.
