// NppUpdater.h — the auto-update mechanism (Phase 71).
//
// Windows reference: PowerEditor/src/winmain.cpp:430-452 (launchUpdater) and
// :978-994 + :1061-1070 (its two automatic call sites),
// PowerEditor/src/NppCommands.cpp:3821-3878 (the two Help-menu commands),
// PowerEditor/src/Parameters.cpp:9526-9561 (buildGupParams),
// PowerEditor/src/MISC/Process/Processus.cpp:22-25 (Process::run),
// PowerEditor/src/MISC/Common/verifySignedfile.cpp (SecurityGuard::checkModule),
// PowerEditor/src/MISC/Common/Common.cpp:2544-2570 (needsElevation4Access).
//
// What the reference actually does, in its own words: Notepad++ does not
// update itself. It finds a helper program that lives beside it
// (`<install>\updater\gup.exe`), decides whether a check is due
// (`_nextUpdateDate`), and hands that helper one command line that says both
// what to download and how the download must be verified. The helper does the
// rest, and Notepad++ is gone by the time the new bits land.
//
// The port implements exactly that — the discovery, the due-date gate, the
// command line, the launch and the date advance — and it is honest about the
// one part it cannot ship:
//
//   Tier-2  the helper's location. `<nppPath>\updater\gup.exe` becomes
//           `<nppPath>/updater/gup`: the same `updater` directory, the same
//           base name, the Windows `.exe` dropped the way the port drops it
//           for its own executable. `<nppPath>` is already the port's install
//           directory (the bundle's Resources folder — the same mapping
//           langs.model.xml, themes\ and autoCompletion\ use, Phase 35).
//   Tier-2  the launch. `ShellExecute(NULL, "open", …, cwd, SW_SHOWNORMAL)`
//           becomes a detached `posix_spawn` with the arguments tokenized by
//           `parseCommandLine` — the reference's own tokenizer, so the helper
//           sees the same argv it would see on Windows — and with the child's
//           working directory set to the `updater` folder, which is what
//           `lpDirectory` does there.
//   Tier-2  the signature gate. `SecurityGuard::checkModule` asks Windows
//           whether the file is signed by Notepad++; the port asks the same
//           question of the same file through `SecStaticCode` (a valid
//           signature, and — when both sides have one — the same Team
//           Identifier as the host app). The reference's own debug escape
//           (`checkModule` returns true when NDEBUG is undefined,
//           verifySignedfile.cpp:33-40) is kept verbatim, so a Debug build of
//           the port skips the gate exactly where the reference's Debug build
//           skips it.
//   Tier-4  everything the helper does: the download, the XML signature
//           check, the installer, the elevated write into the install
//           directory, and the restart. There is no macOS build of that
//           helper (it lives in its own repository, not in this one), a
//           macOS app cannot replace its own bundle without a second
//           process, and the pinned publisher identity in buildGupParams is a
//           Windows Authenticode certificate. The `-chkCert*` parameters are
//           still emitted verbatim — they are part of the contract the app
//           hands out, and a future helper consumes them.
//   Tier-4  `needsElevation4Access`'s answer has no consequence here (no
//           UAC), but the flag is still computed and stored, because the
//           reference stores it (`setElevationRequired`) and the staged
//           exit-time run reads it back (`shouldDoUAC`).
//
// The updater's preferences (`_autoUpdateOpt`, `_doesExistUpdater`, the
// `disableNppAutoUpdate.xml` marker) and the staged exit run (`_wingup*`) all
// live on NppParameters, exactly where the reference keeps them; this file is
// the behaviour half.
//
// Copyright (C)2026 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>

namespace nppupdater
{

// The two paths the reference builds in three places (winmain.cpp:978-981,
// NppCommands.cpp:3847-3852, pluginsAdmin.cpp:266-269) — always the same two
// lines from the same starting point. `exists` is the answer the reference
// stores straight into NppGUI::_doesExistUpdater (winmain.cpp:982); everything
// else about the updater (the Help menu's two rows, the Backup page's
// Auto-updater row, the Debug Info line, the automatic checks) hangs off it.
struct Paths
{
	std::wstring dir;       // <nppPath>/updater/
	std::wstring fullPath;  // <nppPath>/updater/gup
	bool exists = false;
};

// winmain.cpp:978-982 — the two path lines and the existence test. `nppPath`
// is the reference's `getNppPath()` (the port's install directory).
Paths pathsFrom(const std::wstring &nppPath);

// Common.cpp:2544-2570 — `needsElevation4Access(path2check, bWriteAccess)`.
// The reference asks whether the ACL of that directory forces a `runas`; the
// port asks whether this process may write it at all (`access(2)` W_OK),
// which is the same question with the same answer for the only case the
// reference cares about: an install directory owned by somebody else.
bool needsElevation4Access(const std::wstring &path2check, bool bWriteAccess);

// verifySignedfile.cpp:28-41 — `SecurityGuard::checkModule(filePath,
// nm_gup)`. Verbatim structure, including the debug escape and the
// "anything unknown is not trusted" default.
bool checkModule(const std::wstring &filePath);

// Processus.cpp:22-25 — `Process::run(isElevationRequired)`, which is one
// ShellExecute call and no error handling: "open", or "runas" when the
// caller decided elevation is needed, `SW_SHOWNORMAL`, and the result is
// dropped. The port's detached posix_spawn is the same one-way request; the
// bool is for the port's own log, since the reference has nothing to log.
// `isElevationRequired` is Tier-4 (no UAC): the port always launches as
// itself, and records the flag on NppParameters the way the reference does.
bool runProcess(const std::wstring &command, const std::wstring &args,
                const std::wstring &curDir, bool isElevationRequired);

// winmain.cpp:430-452 — `launchUpdater(updaterFullPath, updaterDir)`, the
// automatic road, verbatim: the due-date gate, `buildGupParams`, the launch,
// then the interval made positive and `_nextUpdateDate` moved on by it. The
// reference's two extra conditions (`isGtXP`, and the `SecurityGuard` check)
// are the caller's, exactly as they are there. Returns whether the helper was
// started — the exit road re-saves config.xml only when it was
// (winmain.cpp:1064-1069).
bool launchUpdater(const Paths &paths, const std::wstring &appearanceToken,
                   bool forceCheck = false);

// Phase 103: the startup road's guard is evaluated at the boot (main.mm 8b)
// but the spawn waits for the theme's appearance to be applied (AppDelegate),
// so the helper can be handed the app's current appearance. The boot records
// that a check is due here; AppDelegate spends it once the theme is live.
void setStartupUpdaterDue(bool due);
bool startupUpdaterDue();

// The reference's `-verbose`-suffixed manual road (NppCommands.cpp:3866-3869)
// and the proxy road's `-options` (:3861-3865) are built at the call site
// there; this is the shared tail of both: verify the helper, then run it.
// Returns false when the signature gate refuses (the reference simply does
// nothing in that case — NppCommands.cpp:3853).
bool runManual(const Paths &paths, const std::wstring &params,
               bool isElevationRequired);

// winmain.cpp:1061-1070 — the exit-time road's facts. The reference computes
// them once before the message loop (the two paths, the existence answer,
// the signature check, the single-instance flag) and reads them again after
// it, next to the refreshed mode pair. Tier-2 placement: the reference's
// "after the message loop" is `return wWinMain`'s tail, where the process
// still lives; here AppKit ends the process inside the terminate: reply
// (measured: the code after [NSApp run] never runs, qa/phase71 exitlaunch),
// so the port keeps the boot facts here and AppDelegate's
// applicationWillTerminate: — the last application code before that exit() —
// runs `exitRoad`. `isException` (winmain.cpp:1063) is Tier-2 by
// construction: the crash handlers (NppCrashRecovery) abort inside the run
// loop, so the terminate tail is never reached after a crash.
struct ExitFacts
{
	Paths paths;
	bool firstOne = false;
	bool signatureOK = false;
};

// The boot records the facts (main.mm, section 8b).
void setExitFacts(const ExitFacts &facts);

// The reference's post-loop block, factor for factor: refresh the mode pair,
// the guard (without the marker's factor — the reference's kept asymmetry,
// winmain.cpp:1063 reads no isNppAutoUpdateDisabled), the launch, and on a
// launch the "for updating the nextUpdateDate in the already saved
// config.xml" re-save (the reference's createXmlTreeFromGUIParams +
// saveConfig_xml; the port's targeted writer is writeNoUpdateConfig +
// saveConfig_xml). Answers whether the helper ran.
bool exitRoad(const std::wstring &appearanceToken);

} // namespace nppupdater
