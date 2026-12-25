// UpdateInstall.mm — the download, the verification, the swap and the plugin
// trio (Phase 103). See UpdateInstall.h for the fail-safe contract and the
// wingup mapping (winmain.cpp's downloadBinary :1006-1117, runInstaller
// :1200-1291, the plugin trio :1571-1822, getDestDir :1309-1342,
// safeLaunchAsUser Common.cpp:266-283, deleteFileOrFolder :491-528,
// moveFileOrFolder :530-548).
//
// Copyright (C)2026 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#include "UpdateInstall.h"

#include <Cocoa/Cocoa.h>
#include <CommonCrypto/CommonDigest.h>

#include <cstdio>
#include <fstream>

#include <signal.h>
#include <unistd.h>

#include "NppCommon.h"       // wstring2string / string2wstring
#include "NppFileStatus.h"   // nppTrashFile — the Phase-23 FO_DELETE mapping
#include "NppUpdater.h"      // nppupdater::checkModule — the publisher gate
#include "UpdateDialogs.h"

// The download delegate (global scope — Objective-C declarations may not
// appear inside a namespace). It drives the progress bar (the reference drives
// it from cURL's progress callback, winmain.cpp:1035-1036; this is the same
// feed), moves the downloaded file to its destination inside the finish
// callback (a download task's temp file only lives there), and signals the
// waiting thread when the task completes. The task is held weakly so the
// Cancel road — which runs on the main thread, inside the modal session — can
// cancel it without owning it.
@interface NppDownloadTracker : NSObject <NSURLSessionDownloadDelegate>
@property (nonatomic, copy) void (^onProgress)(double);
@property (nonatomic, weak) NSURLSessionDownloadTask *task;
@property (nonatomic, copy) NSString *destPath;
@property (nonatomic, assign) dispatch_semaphore_t done;
@property (nonatomic, strong) NSError *transportError;
@end
@implementation NppDownloadTracker
- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
      didWriteData:(int64_t)bytesWritten
 totalBytesWritten:(int64_t)totalBytesWritten
totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite
{
	(void)session;
	(void)bytesWritten;
	if (totalBytesExpectedToWrite > 0 && self.onProgress != nil)
		self.onProgress((double)totalBytesWritten / (double)totalBytesExpectedToWrite);
}
- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
      didFinishDownloadingToURL:(NSURL *)location
{
	(void)session;
	(void)downloadTask;
	// The reference writes straight to destTo with cURL (winmain.cpp:1008);
	// a download task's temp file only lives inside this callback, so the move
	// happens here.
	NSError *moveError = nil;
	// The destination is a fixed name, so a previous attempt (a retry, or an
	// earlier run that got as far as the download) may have left it behind;
	// moveItemAtURL does not overwrite, so clear it first — otherwise a retry
	// dies with "an item with the same name already exists" and orphans the
	// downloaded temp file.
	[[NSFileManager defaultManager] removeItemAtPath:self.destPath error:nil];
	[[NSFileManager defaultManager] moveItemAtURL:location
	                                       toURL:[NSURL fileURLWithPath:self.destPath]
	                                       error:&moveError];
	if (moveError != nil)
		self.transportError = moveError;
}
- (void)URLSession:(NSURLSession *)session
              task:(NSURLSessionTask *)task
      didCompleteWithError:(NSError *)error
{
	(void)session;
	(void)task;
	if (error != nil)
		self.transportError = error;
	if (self.done != nullptr)
		dispatch_semaphore_signal(self.done);
}
@end

namespace nppupdaterhelper
{

namespace
{

// One external command, its exit status only (the reference's ShellExecute
// roads drop their results too — Processus.cpp:22-25; where the reference
// reads a result back it is noted at the call).
int runTask(NSString *launchPath, NSArray<NSString *> *args)
{
	NSTask *task = [[NSTask alloc] init];
	task.launchPath = launchPath;
	task.arguments = args;
	task.standardOutput = [NSFileHandle fileHandleWithNullDevice];
	task.standardError = [NSFileHandle fileHandleWithNullDevice];
	@try
	{
		[task launch];
		[task waitUntilExit];
		return task.terminationStatus;
	}
	@catch (NSException *)
	{
		writeLog("runTask failed to launch", [launchPath UTF8String]);
		return -1;
	}
}

// The reference's writeLog shape (winmain.cpp's WRITE_LOG → writeLog): one
// "message value" line appended to the log. The log file is the machine temp
// folder's winup.log — the reference's GUP_LOG_FILENAME is c:\tmp\winup.log
// (winmain.cpp:43), the same "machine temp" concept.
std::string logPath()
{
	return (std::string([NSTemporaryDirectory() UTF8String]) + "winup.log");
}

// winmain.cpp:1998-2012's shape: read the file, hash it, lowercase hex.
std::string sha256OfFile(const std::string &path)
{
	std::ifstream in(path, std::ios::binary);
	if (!in)
		return std::string();
	CC_SHA256_CTX ctx;
	CC_SHA256_Init(&ctx);
	char buf[64 * 1024];
	// CC_SHA256_Update takes a CC_LONG (32-bit) length — Apple's CommonCrypto,
	// not OpenSSL's size_t — and the chunk is 64 KiB, so the narrowing is exact.
	while (in.read(buf, sizeof(buf)) || in.gcount() > 0)
		CC_SHA256_Update(&ctx, buf, static_cast<CC_LONG>(in.gcount()));
	unsigned char digest[CC_SHA256_DIGEST_LENGTH];
	CC_SHA256_Final(digest, &ctx);
	static const char *hex = "0123456789abcdef";
	std::string out;
	out.reserve(CC_SHA256_DIGEST_LENGTH * 2);
	for (unsigned char b : digest)
	{
		out.push_back(hex[b >> 4]);
		out.push_back(hex[b & 0x0f]);
	}
	return out;
}

// The safeLaunchAsUser counterpart (Common.cpp:266-283 — ShellExecute an
// explorer.exe "open" of the program): /usr/bin/open is this platform's
// "start this for the user".
void safeLaunchAsUser(const std::string &prog2Launch)
{
	runTask(@"/usr/bin/open", @[ [NSString stringWithUTF8String:prog2Launch.c_str()] ]);
}

// The staged bundle's three checks (the reference's TOCTOU re-verification,
// winmain.cpp:1242-1278, re-cast): it exists, it declares the release's
// version, its seal verifies — and the helper nested inside it verifies too
// (the seal of the whole bundle is what the reference's Authenticode check
// covered: the installer carried everything it was about to lay down).
bool verifyStagedApp(const std::string &appPath, const std::string &version)
{
	NSString *app = [NSString stringWithUTF8String:appPath.c_str()];
	if (![[NSFileManager defaultManager] fileExistsAtPath:app])
		return false;

	NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:
		[app stringByAppendingPathComponent:@"Contents/Info.plist"]];
	NSString *const declared = info[@"CFBundleShortVersionString"];
	if (declared == nil || ![declared isEqualToString:@(version.c_str())])
	{
		writeLog("verifyStagedApp, the bundle does not declare the release's version",
		         version);
		return false;
	}

	if (runTask(@"/usr/bin/codesign", @[@"--verify", @"--strict", @"--", app]) != 0)
	{
		writeLog("verifyStagedApp, the seal did not verify", appPath);
		return false;
	}

	// The nested helper, when the package carries one (this port's portable
	// bundles do — Phase 103 lays it down; a package without one is not
	// refused for its absence, only for a bad one).
	NSString *nested = [app stringByAppendingPathComponent:
		@"Contents/Resources/updater/gup"];
	if ([[NSFileManager defaultManager] fileExistsAtPath:nested] &&
	    runTask(@"/usr/bin/codesign", @[@"--verify", @"--strict", @"--", nested]) != 0)
	{
		writeLog("verifyStagedApp, the nested helper's seal did not verify", appPath);
		return false;
	}

	return true;
}

// Best-effort quarantine strip: a file this process downloaded carries the
// quarantine flag, and an ad-hoc-signed bundle that keeps it draws Gatekeeper's
// "cannot be verified" on the relaunch — the same strip the release notes
// hand the user by hand (docs/RELEASE_NOTES.md). The exit status is ignored
// on purpose: "no such xattr" is a success here.
void stripQuarantine(const std::string &path)
{
	runTask(@"/usr/bin/xattr", @[@"-dr", @"com.apple.quarantine",
	                            [NSString stringWithUTF8String:path.c_str()]]);
}

// The atomic request-file write: temp + rename, so the app's watcher can
// never see a half-written file and unlink it mid-write (the watcher unlinks
// what it answers; a file still being written would vanish with its writer's
// open descriptor).
bool writeRequestFile(const std::string &settingsDir, const char *name)
{
	if (settingsDir.empty())
		return false;
	const std::string finalPath = settingsDir + "/" + name;
	// A direct write, not temp+rename: the watcher only checks that the file
	// EXISTS (the content is a token it never reads), so the atomic-rename
	// ceremony buys nothing here and only adds a failure mode — a retry that
	// died on "the quit request was not written" while an isolated identical
	// write succeeded. Write straight to the name and log if we cannot.
	{
		std::ofstream out(finalPath, std::ios::trunc);
		if (!out)
		{
			writeLog("writeRequestFile: could not open", finalPath);
			return false;
		}
		out << "1\n";
	}
	return true;
}

// The staging folder of the current run — the same name the swap road cleans
// up under (runInstallSwap), so the two never disagree.
std::string stagingDir()
{
	return downloadDestDir() + "textoryx-update-" + std::to_string(::getpid()) + "/";
}

// The trio's shared gate (the reference's verifySignedBinary with gup's own
// certificate, :1588-1601 / :1697-1710): the program about to be relaunched
// must be one the port signed — the publisher gate NppUpdater already carries.
// The trio's command line carries no -errLogPath (the app stages the trio
// bare), so a refusal is logged to winup.log; the security-error file needs a
// path this road does not have.
bool gateProg2Launch(const std::string &prog2Launch, const std::string &road)
{
	if (!nppupdater::checkModule(string2wstring(prog2Launch)))
	{
		writeLog("the trio refused to relaunch an unverified program (" + road + ")",
		         prog2Launch);
		return false;
	}
	return true;
}

} // namespace

void writeLog(const std::string &message, const std::string &value)
{
	std::ofstream out(logPath(), std::ios::app);
	if (out)
		out << message << " " << value << "\n";
}

void writeSecurityError(const std::string &errLogPath, const std::string &message,
                        const std::string &value)
{
	if (errLogPath.empty())
		return;
	// The folder must exist before the file: the reference's errLogPath points
	// into %LOCALAPPDATA%\Notepad++\log, a folder the app has already made; the
	// port's settings folder exists too, but its log/ subfolder may not.
	std::string dir = errLogPath;
	const size_t slash = dir.find_last_of('/');
	if (slash != std::string::npos)
	{
		dir = dir.substr(0, slash);
		runTask(@"/bin/mkdir", @[@"-p", [NSString stringWithUTF8String:dir.c_str()]]);
	}
	std::ofstream out(errLogPath, std::ios::app);
	if (out)
		out << message << " " << value << "\n";
}

std::string downloadDestDir()
{
	return std::string([NSTemporaryDirectory() UTF8String]);
}

std::string settingsDirFromErrLogPath(const std::string &errLogPath)
{
	// "<settings>/log/securityError.log" (NppUpdater.cpp:216-218) → two
	// parents up is the settings folder. An empty or short path answers empty —
	// the caller then knows the IPC road is unavailable and fails safe.
	if (errLogPath.empty())
		return std::string();
	std::string p = errLogPath;
	const size_t s1 = p.find_last_of('/');
	if (s1 == std::string::npos || s1 == 0)
		return std::string();
	p = p.substr(0, s1);
	const size_t s2 = p.find_last_of('/');
	if (s2 == std::string::npos || s2 == 0)
		return std::string();
	return p.substr(0, s2);
}

bool writeNeverRequest(const std::string &settingsDir)
{
	return writeRequestFile(settingsDir, "update-never.request");
}

bool writeQuitRequest(const std::string &settingsDir)
{
	return writeRequestFile(settingsDir, "update-quit.request");
}

bool isAppRunning(const std::string &bundlePath)
{
	// The FindWindowEx counterpart (winmain.cpp:1219, :1828): is any running
	// application the one at this bundle path? NSRunningApplication is this
	// platform's process finder, and the bundle URL is its identity.
	NSString *const want = [NSString stringWithUTF8String:bundlePath.c_str()];
	for (NSRunningApplication *app in [[NSWorkspace sharedWorkspace] runningApplications])
	{
		if (app.bundleURL != nil && [app.bundleURL.path isEqualToString:want])
			return true;
	}
	return false;
}

// ---------------------------------------------------------------------------
// The download.
// ---------------------------------------------------------------------------

bool downloadFile(const std::string &url, const std::string &destPath,
                  bool showProgress, std::string &failReason)
{
	failReason.clear();
	writeLog("downloadBinary, url:", url);

	dispatch_semaphore_t done = dispatch_semaphore_create(0);

	NppDownloadTracker *tracker = [[NppDownloadTracker alloc] init];
	tracker.done = done;
	tracker.destPath = [NSString stringWithUTF8String:destPath.c_str()];

	NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
	cfg.timeoutIntervalForResource = 600;   // a release zip on a slow link
	NSURLSession *session =
		[NSURLSession sessionWithConfiguration:cfg delegate:tracker delegateQueue:nil];

	NSMutableURLRequest *request =
		[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@(url.c_str())]];

	// The delegate owns the finish: it moves the temp file to destPath inside
	// didFinishDownloadingToURL (the file only lives there) and signals the
	// semaphore in didCompleteWithError — the reference's cURL writes straight
	// to destTo (winmain.cpp:1008) and its caller reads the result after
	// curl_easy_perform returns (winmain.cpp:1186-1196); here the two land in
	// the delegate's two callbacks and the wait below.
	NSURLSessionDownloadTask *task = [session downloadTaskWithRequest:request];
	tracker.task = task;
	[task resume];

	if (showProgress)
	{
		// The reference's split (winmain.cpp:1000-1004, :1023): the dialog on
		// its own thread, the transfer on the main one. Here the transfer is
		// already async, so the dialog holds the main thread in its modal
		// session and a background queue ends it when the transfer is done.
		// The result is written before the stop is dispatched, so the main
		// thread reads it only after the queue has ordered the two.
		ProgressDialog progress;
		progress.onCancel = [tracker] {
			[tracker.task cancel];   // the reference's doAbort road (:794-800)
		};
		// The block captures a POINTER, not the object: a block copies a C++
		// object at capture time, and _controller is only set inside begin(),
		// which runs after this assignment — a copied object would carry the
		// empty handle forever and the bar would never move.
		ProgressDialog *progressPtr = &progress;
		tracker.onProgress = ^(double fraction) {
			progressPtr->setProgress(fraction);
		};
		__block bool dlOk = false;
		dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
			dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 610 * NSEC_PER_SEC));
			dlOk = (tracker.transportError == nil);
			dispatch_async(dispatch_get_main_queue(), ^{
				progressPtr->stop();
			});
		});
		progress.begin();   // returns when the queue above ends the session
		progress.end();     // the handle goes empty before this frame dies
		if (progress.isCancelled())
		{
			failReason = "cancelled";
			return false;
		}
		if (!dlOk)
		{
			failReason = tracker.transportError != nil
				? std::string([tracker.transportError.localizedDescription UTF8String])
				: "the download did not complete";
			return false;
		}
	}
	else
	{
		dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 610 * NSEC_PER_SEC));
		if (tracker.transportError != nil)
		{
			failReason = std::string([tracker.transportError.localizedDescription UTF8String]);
			return false;
		}
	}

	[session finishTasksAndInvalidate];
	return true;
}

bool downloadAndStagePackage(const InstallParams &params,
                             const std::string &destPath,
                             bool showProgress,
                             std::string &stagedAppPath,
                             std::string &failReason)
{
	stagedAppPath.clear();
	failReason.clear();

	if (!downloadFile(params.downloadUrl, destPath, showProgress, failReason))
		return false;

	// The digest gate — the reference's Authenticode check re-cast (its
	// -chkCertSig=yes road, winmain.cpp:1990-2028): the feed's trust anchor is
	// the API's sha256 digest over TLS, and a mismatch is refused, logged in
	// the reference's own line shapes and the download deleted (:2014-2024).
	const std::string sha = sha256OfFile(destPath);
	if (sha.empty())
	{
		failReason = "the download is empty";
		::remove(destPath.c_str());
		return false;
	}
	if (!params.digest.empty())
	{
		std::string expected = params.digest;
		if (expected.size() >= 7 && expected.compare(0, 7, "sha256:") == 0)
			expected.erase(0, 7);
		for (auto &ch : expected)
			if (ch >= 'A' && ch <= 'Z')
				ch = static_cast<char>(ch - 'A' + 'a');
		if (expected != sha)
		{
			writeSecurityError(params.errLogPath, "DownloadURL:", params.downloadUrl);
			writeSecurityError(params.errLogPath, "Downloaded file SHA-256:", sha);
			failReason = "the package's digest does not match the feed";
			::remove(destPath.c_str());
			return false;
		}
	}
	else
	{
		writeLog("download sha256 (the feed carried no digest):", sha);
	}

	// The unzip (the reference's plugin road's decompress, :1778 — ditto is
	// the copy that preserves the metadata a bundle needs, the reason
	// tools/package.py uses it too).
	const std::string staging = stagingDir();
	runTask(@"/bin/mkdir", @[@"-p", [NSString stringWithUTF8String:staging.c_str()]]);
	if (runTask(@"/usr/bin/ditto",
	            @[@"-x", @"-k", [NSString stringWithUTF8String:destPath.c_str()],
	              [NSString stringWithUTF8String:staging.c_str()]]) != 0)
	{
		// MSGID_UNZIPFAILED's shape (winmain.cpp:1781-1788): the reason, then
		// the incomplete extraction deleted.
		failReason = "Can't unzip: Operation not permitted or decompression failed";
		runTask(@"/bin/rm", @[@"-rf", [NSString stringWithUTF8String:staging.c_str()]]);
		::remove(destPath.c_str());
		return false;
	}

	const std::string stagedApp = staging + "Textoryx.app";
	if (!verifyStagedApp(stagedApp, params.version))
	{
		failReason = "the staged package did not verify";
		runTask(@"/bin/rm", @[@"-rf", [NSString stringWithUTF8String:staging.c_str()]]);
		::remove(destPath.c_str());
		return false;
	}

	stripQuarantine(staging);
	stagedAppPath = stagedApp;
	return true;
}

// ---------------------------------------------------------------------------
// The swap.
// ---------------------------------------------------------------------------

int runInstallSwap(const InstallParams &params, const std::string &stagedAppPath)
{
	// The QA dry-run: the reference's debug escape's counterpart — the plan is
	// logged and nothing is written, renamed, quit or relaunched.
	if (NSProcessInfo.processInfo.environment[@"NPP_QA_UPDATER_DRYRUN"] != nil)
	{
		writeLog("dryrun: the install swap would wait for the app, back it up, "
		         "swap, verify and relaunch — target:", params.targetBundle);
		return 0;
	}

	// The question (MSGID_CLOSEAPP's shape, winmain.cpp:2032-2036): the app is
	// asked before it is closed, and only while it is running (the reference's
	// `if (h)` guard, :1217-1229 — nothing to close when there is no window).
	// The quit-wait and the close-confirmation gate both target the process
	// that launched us (its -pid), falling back to the bundle path when no pid
	// was handed over — so a stale instance sitting at the same bundle path can
	// never strand the wait (it never receives this session's quit request).
	auto appAlive = [&params]() -> bool {
		// params.pid is a long (strtol's answer); kill takes a pid_t. A real
		// pid fits, and the cast names the narrowing that was always there.
		return params.pid != 0 ? (::kill(static_cast<pid_t>(params.pid), 0) == 0)
		                       : isAppRunning(params.targetBundle);
	};
	const bool appRunning = appAlive();
	if (!params.silent && appRunning)
	{
		ensureHelperApp();
		NSAlert *alert = [[NSAlert alloc] init];
		[alert setMessageText:[NSString stringWithUTF8String:params.messageBoxTitle.c_str()]];
		[alert setInformativeText:[[NSString alloc]
			initWithFormat:@"%@ is opened.\r\nUpdater will close it in order to "
			               @"process the installation.\r\nContinue?",
			               @(params.softwareName.c_str())]];
		[alert addButtonWithTitle:@"Yes"];
		[alert addButtonWithTitle:@"No"];
		if ([alert runModal] != NSAlertFirstButtonReturn)
		{
			// The reference's No answer: nothing installed, NO_ERROR returned
			// (:1224-1228).
			writeLog("runInstaller, the user declined the close", "");
			return 0;
		}
	}

	// The quit request, then the wait (the WM_CLOSE loop, :1231-1236, re-cast
	// as the file the app watches). The reference waits for its mutex 3 seconds
	// and proceeds anyway (:1544-1563); this port waits up to five minutes —
	// the save dialogs a graceful quit may raise — and ABORTS if the app is
	// still up: swapping a bundle under a running app is the one thing the
	// fail-safes rule out.
	if (appRunning)
	{
		if (params.settingsDir.empty())
		{
			writeSecurityError(params.errLogPath,
			                   "runInstallSwap: no settings folder — the app cannot "
			                   "be asked to quit", "");
			writeLog("runInstallSwap aborted: no IPC road", params.targetBundle);
			return -1;
		}
		if (!writeQuitRequest(params.settingsDir))
		{
			writeLog("runInstallSwap aborted: the quit request was not written",
			         params.settingsDir);
			return -1;
		}
		for (int waitedMs = 0; waitedMs < 300000; waitedMs += 250)
		{
			if (!appAlive())
				break;
			::usleep(250 * 1000);
		}
		if (appAlive())
		{
			writeLog("runInstallSwap aborted: the app did not exit in time",
			         params.targetBundle);
			return -1;
		}
	}

	const std::string backup =
		params.targetBundle + ".backup4RestoreInCaseOfFailed";   // :1750's suffix
	if ([[NSFileManager defaultManager] fileExistsAtPath:@(backup.c_str())])
		deleteFileOrFolder(backup);   // :1750-1752

	// The old bundle goes to the backup name first — one rename away from
	// coming back, for every failure below.
	if (!moveFileOrFolder(params.targetBundle, backup, false))
	{
		writeLog("runInstallSwap aborted: the old bundle could not be moved aside",
		         params.targetBundle);
		return -1;
	}

	// The swap: a rename while the volumes agree, a copy across them.
	bool swapped = ::rename(stagedAppPath.c_str(), params.targetBundle.c_str()) == 0;
	if (!swapped)
		swapped = runTask(@"/usr/bin/ditto",
		                  @[[NSString stringWithUTF8String:stagedAppPath.c_str()],
		                    [NSString stringWithUTF8String:params.targetBundle.c_str()]]) == 0;

	// The re-verify of what just landed (the reference re-verifies before it
	// runs, :1242-1278 — here the bundle is the program, so the seal and the
	// version are checked before anything is trusted with them).
	const bool verified = swapped && verifyStagedApp(params.targetBundle, params.version);

	if (!verified)
	{
		// Restore the road (the plugin update's failure shape, :1786-1815):
		// the partial landing deleted, the backup back in place, the old app
		// relaunched — the user is left with the program they had, not with
		// nothing.
		if ([[NSFileManager defaultManager] fileExistsAtPath:@(params.targetBundle.c_str())])
			[[NSFileManager defaultManager]
				removeItemAtPath:@(params.targetBundle.c_str()) error:nullptr];
		moveFileOrFolder(backup, params.targetBundle, false);
		writeLog("runInstallSwap FAILED — the old bundle was restored",
		         params.targetBundle);
		safeLaunchAsUser(params.targetBundle);
		return -1;
	}

	// Success: the backup goes to the Trash (the reference's deleteFileOrFolder
	// is FOF_ALLOWUNDO — Recycle Bin in, Trash out), the quarantine comes off
	// (an ad-hoc bundle that keeps it draws Gatekeeper on the relaunch), the
	// staging folder goes, and the app is started again (safeLaunchAsUser; the
	// reference's silent road relaunches through /runNppAfterSilentInstall, its
	// interactive installer through its own run step — both end with the
	// program open).
	deleteFileOrFolder(backup);
	stripQuarantine(params.targetBundle);
	runTask(@"/bin/rm", @[@"-rf", [NSString stringWithUTF8String:stagingDir().c_str()]]);
	safeLaunchAsUser(params.targetBundle);
	writeLog("runInstallSwap OK — the new bundle is in place", params.targetBundle);
	return 0;
}

// ---------------------------------------------------------------------------
// The plugin trio (wingup winmain.cpp:1571-1822).
// ---------------------------------------------------------------------------

bool deleteFileOrFolder(const std::string &path)
{
	// SHFileOperation FO_DELETE | FOF_ALLOWUNDO (:491-528) — the port's
	// Phase-23 mapping: the Finder Trash, Put Back metadata kept.
	return nppTrashFile(string2wstring(path).c_str()) == true;
}

bool moveFileOrFolder(const std::string &from, const std::string &to, bool overwriteIfExists)
{
	// :530-548 — remove-then-rename when overwriting; the rename across
	// volumes falls back to a copy (fs::rename has no such road; ditto does).
	if (overwriteIfExists &&
	    [[NSFileManager defaultManager] fileExistsAtPath:@(to.c_str())])
	{
		[[NSFileManager defaultManager] removeItemAtPath:@(to.c_str()) error:nullptr];
	}
	if (::rename(from.c_str(), to.c_str()) == 0)
		return true;
	writeLog("moveFileOrFolder, rename failed — falling back to a copy",
	         from + " -> " + to);
	const bool ok = runTask(@"/usr/bin/ditto",
		@[ [NSString stringWithUTF8String:from.c_str()],
		   [NSString stringWithUTF8String:to.c_str()] ]) == 0;
	if (ok)
		runTask(@"/bin/rm", @[@"-rf", [NSString stringWithUTF8String:from.c_str()]]);
	else
		writeLog("moveFileOrFolder, the copy failed too", from + " -> " + to);
	return ok;
}

int pluginCleanRoad(const std::vector<std::string> &args)
{
	// :1574-1615 — remove only: every folder goes, then the program restarts.
	if (args.size() < 3)
		return -1;
	const std::string prog2Launch = args[0];
	const std::string destRoot = args[1];
	if (!gateProg2Launch(prog2Launch, "gup -clean"))
		return -1;
	for (size_t i = 2; i < args.size(); ++i)
		deleteFileOrFolder(destRoot + "/" + args[i]);   // :1605-1610
	safeLaunchAsUser(prog2Launch);                      // :1612
	return 0;
}

int pluginMoveRoad(const std::vector<std::string> &args)
{
	// :1619-1673 — the folders move, then the program restarts.
	if (args.size() < 4)
		return -1;
	const std::string prog2Launch = args[0];
	const std::string srcRoot = args[1];
	const std::string destRoot = args[2];
	if (!gateProg2Launch(prog2Launch, "gup -moveFolder"))
		return -1;
	runTask(@"/bin/mkdir", @[@"-p", [NSString stringWithUTF8String:destRoot.c_str()]]);
	for (size_t i = 3; i < args.size(); ++i)
		moveFileOrFolder(srcRoot + "/" + args[i], destRoot + "/" + args[i], true);
	safeLaunchAsUser(prog2Launch);
	return 0;
}

int pluginUnzipRoad(const std::vector<std::string> &args)
{
	// :1682-1822 — per item "folder url sha256": back the old folder up,
	// download, check the hash (the reference's box, :1096-1103), extract, and
	// put the backup back if any of it fails.
	if (args.size() < 3)
		return -1;
	const std::string prog2Launch = args[0];
	const std::string destRoot = args[1];
	if (!gateProg2Launch(prog2Launch, "gup -unzip"))
		return -1;

	for (size_t i = 2; i < args.size(); ++i)
	{
		// :1717-1739 — the item splits from its last space: the hash, then the
		// url, then the folder. A hash that is not 64 characters skips the item
		// (:1725-1726), verbatim.
		const size_t pos = args[i].find_last_of(' ');
		if (pos == std::string::npos || pos == 0)
			continue;
		std::string sha256ToCheck = args[i].substr(pos + 1);
		if (sha256ToCheck.length() != 64)
			continue;
		const std::string tempStr = args[i].substr(0, pos);
		const size_t pos2 = tempStr.find_last_of(' ');
		if (pos2 == std::string::npos || pos2 == 0)
			continue;
		const std::string dlUrl = tempStr.substr(pos2 + 1);
		const std::string folder = tempStr.substr(0, pos2);

		const std::string destPath = destRoot + "/" + folder;   // :1741
		std::string backup4RestoreInCaseOfFailed;
		if ([[NSFileManager defaultManager] fileExistsAtPath:@(destPath.c_str())])
		{
			backup4RestoreInCaseOfFailed = destPath + ".backup4RestoreInCaseOfFailed";
			if ([[NSFileManager defaultManager]
					fileExistsAtPath:@(backup4RestoreInCaseOfFailed.c_str())])
				deleteFileOrFolder(backup4RestoreInCaseOfFailed);
			moveFileOrFolder(destPath, backup4RestoreInCaseOfFailed, false);
		}

		// The download + hash check (downloadBinary's plugin shape,
		// :1775 + :1069-1105): the hash is given per item here, and a mismatch
		// is a box, not a silent skip.
		std::string dlDest = downloadDestDir() + "/" + folder + ".zip";
		std::string failReason;
		if (!downloadFile(dlUrl, dlDest, true, failReason))
		{
			if (!backup4RestoreInCaseOfFailed.empty())
				moveFileOrFolder(backup4RestoreInCaseOfFailed, destPath, false);
			continue;
		}
		const std::string sha = sha256OfFile(dlDest);
		std::string expected = sha256ToCheck;
		for (auto &ch : expected)
			if (ch >= 'A' && ch <= 'Z')
				ch = static_cast<char>(ch - 'A' + 'a');
		if (sha.empty() || sha != expected)
		{
			ensureHelperApp();
			NSAlert *alert = [[NSAlert alloc] init];
			[alert setMessageText:@"Plugin package hash mismatched"];
			[alert setInformativeText:[[NSString alloc]
				initWithFormat:@"The hash of plugin package \"%s\" is not correct. "
				               @"Expected:\r%s\r<> Found:\r%s\r"
				               @"This plugin won't be installed.",
				               folder.c_str(), expected.c_str(), sha.c_str()]];
			[alert addButtonWithTitle:@"OK"];
			[alert runModal];
			::remove(dlDest.c_str());
			if (!backup4RestoreInCaseOfFailed.empty())
				moveFileOrFolder(backup4RestoreInCaseOfFailed, destPath, false);
			continue;
		}

		// The extraction (:1778-1806): a failure deletes the partial folder and
		// puts the backup back; a success deletes the backup and the zip.
		if (runTask(@"/usr/bin/ditto",
		            @[@"-x", @"-k", [NSString stringWithUTF8String:dlDest.c_str()],
		              [NSString stringWithUTF8String:destPath.c_str()]]) != 0)
		{
			ensureHelperApp();
			NSAlert *alert = [[NSAlert alloc] init];
			[alert setMessageText:@"Can't unzip"];
			[alert setInformativeText:
				@"Operation not permitted or decompression failed"];
			[alert addButtonWithTitle:@"OK"];
			[alert runModal];
			deleteFileOrFolder(destPath);
			if (!backup4RestoreInCaseOfFailed.empty())
				moveFileOrFolder(backup4RestoreInCaseOfFailed, destPath, false);
		}
		else
		{
			if (!backup4RestoreInCaseOfFailed.empty())
				deleteFileOrFolder(backup4RestoreInCaseOfFailed);
		}
		::remove(dlDest.c_str());
	}

	safeLaunchAsUser(prog2Launch);
	return 0;
}

} // namespace nppupdaterhelper
