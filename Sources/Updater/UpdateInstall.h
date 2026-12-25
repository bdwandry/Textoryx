// UpdateInstall.h — the download, the verification, the swap and the plugin
// trio (Phase 103). See UpdateInstall.mm for the wingup mapping.
//
// The fail-safe contract, in one paragraph: nothing that touches the running
// application happens before the update package is downloaded AND verified
// (digest, extracted bundle's version, codesign seal); the running application
// is asked to quit only through the file the app watches, never killed; the
// old bundle is renamed to a backup before the new one lands and is put back
// if anything between the two fails; and the whole swap runs in the helper
// process, so a failure here cannot take the application down with it — the
// application is either still running (nothing was touched) or is being
// replaced by a verified bundle whose predecessor is one rename away.
//
// Copyright (C)2026 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <functional>
#include <string>
#include <vector>

namespace nppupdaterhelper
{

// The facts the install road works from. Everything the app's parameter line
// carries that this road consumes, plus the two paths it derives.
struct InstallParams
{
	std::string downloadUrl;    // the asset's browser_download_url
	std::string digest;         // "sha256:<hex>" when the API carries one
	std::string version;        // the release's version (the staged bundle must declare it)
	std::string settingsDir;    // derived from -errLogPath; empty → no IPC road
	std::string errLogPath;     // the -errLogPath file (security refusals land here)
	std::string targetBundle;   // the helper's own bundle — the thing being updated
	std::string messageBoxTitle;// the reference's gup.xml MessageBoxTitle
	std::string softwareName;   // the reference's gup.xml SoftwareName
	bool silent = false;        // the Yes (Silent) road: no progress box, no question
	long pid = 0;               // the launching process (-pid=), for a precise quit-wait
};

// winmain.cpp:1309-1342's getDestDir counterpart — the machine temp folder
// (the reference's %TEMP%, the download's home on every road here).
std::string downloadDestDir();

// The settings folder behind a -errLogPath: the app hands out
// "<settings>/log/securityError.log" (NppUpdater.cpp:216-218), so the folder
// is its grandparent. The helper learns the settings folder this way and the
// app learns nothing new — the two stay in sync under any -settingsDir.
std::string settingsDirFromErrLogPath(const std::string &errLogPath);

// The two request files the app's watcher answers (AppDelegate's
// nppHandleUpdaterRequests): "update-never.request" is NPPM_DISABLEAUTOUPDATE
// (NppBigSwitch.cpp:807-812) in file form, "update-quit.request" is the
// WM_CLOSE loop (winmain.cpp:1231-1236) in file form. Written atomically
// (temp + rename) so the watcher can never see a half-written file.
bool writeNeverRequest(const std::string &settingsDir);
bool writeQuitRequest(const std::string &settingsDir);

// Whether a process is running from the given bundle (the FindWindowEx
// counterpart, winmain.cpp:1219/:1828 — NSRunningApplication is this
// platform's window finder).
bool isAppRunning(const std::string &bundlePath);

// downloadFile — the byte transfer itself (wingup's downloadBinary minus its
// hash check, which each road does its own way): fetch to destPath, with the
// IDD_PROGRESS_DLG box running modal on the main thread while the transfer
// runs on a background queue when showProgress is set (the reference's split:
// the dialog on its own thread, cURL on the main one — winmain.cpp
// :1000-1004, :1023); the box's Cancel cancels the task (the reference's
// doAbort, :794-800), and without the box the transfer runs synchronously on
// the caller's thread with no way to stop it (the reference's silent road has
// no abort UI either). showProgress requires the main thread. Returns false
// with failReason set on cancel or transport failure; the reference's
// stopped/error boxes belong to the caller.
bool downloadFile(const std::string &url, const std::string &destPath,
                  bool showProgress, std::string &failReason);

// downloadAndStagePackage — wingup's downloadBinary (:1006-1117) + the
// signature check (:1990-2028) + the unzip, in the reference's order: fetch
// to the temp folder, check the digest (the reference checks Authenticode;
// this feed's trust anchor is the API's sha256 digest over TLS — a mismatch
// is refused, logged to the security error log in the reference's own line
// shapes and the download deleted), extract with ditto, then verify the
// staged bundle the way the reference re-verifies the installer before
// running it (:1242-1278, the TOCTOU re-check): it exists, it declares the
// release's version, its seal verifies, and its nested helper verifies.
// Any failure returns false with the reason set.
//
// `showProgress` runs the progress box (the Yes road); the silent road and
// the QA dry-run pass false.
bool downloadAndStagePackage(const InstallParams &params,
                             const std::string &destPath,
                             bool showProgress,
                             std::string &stagedAppPath,
                             std::string &failReason);

// runInstallSwap — wingup's runInstaller (:1200-1291) re-cast for a bundle:
// the question ("…Updater will close it in order to process the installation.
// Continue?", MSGID_CLOSEAPP), the quit request, the wait for the app to be
// gone, the rename-to-backup (wingup's ".backup4RestoreInCaseOfFailed"
// suffix, :1750), the swap, the re-verify, the relaunch (safeLaunchAsUser,
// Common.cpp:266-283, via /usr/bin/open) — and the restore-if-failed road the
// reference's plugin update carries (:1786-1815). Returns 0 on success.
//
// NPP_QA_UPDATER_DRYRUN=1 stops this road at its first side effect: the plan
// is logged and nothing is written, renamed or quit (the harness's stand-in
// for the reference's debug escape).
int runInstallSwap(const InstallParams &params, const std::string &stagedAppPath);

// The plugin trio (wingup winmain.cpp:1571-1822) — the roads the app's
// Plugins Admin stages when the helper exists (NppPluginsAdminDialog.mm's
// updaterPaths.exists branches). Each takes the staged argv tail (prog2Launch
// first) and returns the road's exit code; each relaunches prog2Launch at the
// end (safeLaunchAsUser), the reference's shape.
int pluginCleanRoad(const std::vector<std::string> &args);
int pluginMoveRoad(const std::vector<std::string> &args);
int pluginUnzipRoad(const std::vector<std::string> &args);

// The two file operations the trio needs, in the reference's shapes:
// deleteFileOrFolder (:491-528, SHFileOperation FO_DELETE|FOF_ALLOWUNDO —
// the port's nppTrashFile, the Phase-23 mapping) and moveFileOrFolder
// (:530-548, remove-then-rename when overwriting).
bool deleteFileOrFolder(const std::string &path);
bool moveFileOrFolder(const std::string &from, const std::string &to, bool overwriteIfExists);

// The log roads: writeLog (winup.log — wingup's GUP_LOG_FILENAME,
// winmain.cpp:43, is c:\tmp\winup.log; this port's is the machine temp
// folder's winup.log) and writeSecurityError (the -errLogPath file, the
// reference's securityError.log shape: the URL and the file's SHA-256 on a
// refusal, winmain.cpp:2014-2021). Tier-2 note: the reference's general log
// is compiled out of release builds (WRITE_LOG, winmain.cpp:46-49); this
// port's helper keeps it on in every build, because an update that silently
// did nothing is otherwise invisible — a fail-safes requirement, not a
// behaviour of the reference.
void writeLog(const std::string &message, const std::string &value);
void writeSecurityError(const std::string &errLogPath, const std::string &message,
                        const std::string &value);

} // namespace nppupdaterhelper
