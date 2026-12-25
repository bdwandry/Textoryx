// main.mm — the updater helper's entry (Phase 103), the counterpart of
// wingup's wWinMain (wingup/src/winmain.cpp:1401-2061) re-cast for this port:
// the same road order (options, then the plugin trio, then the app-update
// tail), the same parameter contract the app hands out (NppUpdater.cpp's
// buildGupParams), and the same answer shapes — with the three Tier-2 swaps
// the phase log records: the feed is this repository's GitHub releases API
// instead of getDownloadUrl.php, the Never/quit answers reach the app through
// the request files its watcher answers instead of window messages, and the
// installer is a bundle swap instead of an NSIS wizard.
//
// The helper is a plain executable shipped at <bundle>/Contents/Resources/
// updater/gup — the path NppUpdater's pathsFrom already computes
// (winmain.cpp:978-982's two lines, the port's mapping). Its own bundle is
// derived from the executable path, four levels up, because a bare tool's
// [NSBundle mainBundle] does not promise the enclosing .app.
//
// Copyright (C)2026 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#include <Cocoa/Cocoa.h>

#include <mach-o/dyld.h>

#include <string>
#include <vector>

#include "NppCommon.h"        // wstring2string / string2wstring
#include "UpdateDialogs.h"
#include "UpdateFeed.h"
#include "UpdateInstall.h"

using namespace nppupdaterhelper;

namespace
{

// ---------------------------------------------------------------------------
// The parameter line (winmain.cpp:1416-1508's parse, re-cast: the app's
// runProcess hands over an already-tokenized argv, so the parse is a walk).
// ---------------------------------------------------------------------------

struct HelperArgs
{
	std::string version;        // -v — the version the feed answers for
	std::string infoUrl;        // -infoUrl= — the feed (overrides gup.xml)
	std::string forceDomain;    // -forceDomain= — the download URL's gate
	std::string errLogPath;     // -errLogPath= — the security log + the settings folder
	bool verbose = false;       // -verbose — the manual road: no silent mode
	bool chkCertSig = false;    // -chkCertSig=yes — verify what was downloaded
	std::string appearance;     // -appearance= — the host app's AppKit palette
	long pid = 0;               // -pid= — the launching process, for a precise quit-wait
	// The -px64/-parm64 arch tokens and the rest of the -chkCert* family are
	// consumed where they mean something here: the arch is arm64-only on this
	// platform, and the certificate family's question — "is what you downloaded
	// the one we shipped?" — is the digest + codesign gate in UpdateInstall.
	// They are parsed and dropped, never rejected, the way the reference's
	// helper drops what it does not use.
};

// The app quotes -errLogPath on the parameter line (the reference's own
// quoting, winmain.cpp's buildGupParams); the token arrives with those quotes
// attached, and a settings folder derived from a quoted path does not exist —
// every write under it failed ("could not open \"/tmp/..."). Strip the
// surrounding quotes at the intake so the derived folder is real.
std::string stripSurroundingQuotes(const std::string &s)
{
	if (s.size() >= 2 && s.front() == '"' && s.back() == '"')
		return s.substr(1, s.size() - 2);
	return s;
}

HelperArgs parseArgs(const std::vector<std::string> &args)
{
	HelperArgs a;
	for (const std::string &arg : args)
	{
		// The exact tokens first: "-verbose" starts with "-v", so the prefix
		// walk below would otherwise read it as version "erbose".
		if (arg == "-verbose")
			a.verbose = true;
		else if (arg.size() > 2 && arg.compare(0, 2, "-v") == 0)
			a.version = arg.substr(2);
		else if (arg.compare(0, 9, "-infoUrl=") == 0)
			a.infoUrl = arg.substr(9);
		else if (arg.compare(0, 14, "-forceDomain=") == 0)
			a.forceDomain = arg.substr(14);
		else if (arg.compare(0, 12, "-errLogPath=") == 0)
			a.errLogPath = stripSurroundingQuotes(arg.substr(12));
		else if (arg.compare(0, 12, "-chkCertSig=") == 0)
			a.chkCertSig = (arg.substr(12) == "yes");
		else if (arg.compare(0, 12, "-appearance=") == 0)
			a.appearance = arg.substr(12);
		else if (arg.compare(0, 5, "-pid=") == 0)
			a.pid = strtol(arg.substr(5).c_str(), nullptr, 10);
	}
	return a;
}

// ---------------------------------------------------------------------------
// gup.xml (wingup's GupParameters, xmlTools.cpp:30-90 — read from the helper's
// working directory, which the app's spawn sets to the updater folder).
// ---------------------------------------------------------------------------

struct GupXml
{
	std::string version = "1.0.3";
	std::string infoUrl;
	std::string softwareName = "Textoryx";
	std::string className = "Textoryx";
	std::string messageBoxTitle = "Textoryx update";
	std::string silentMode = "yes";
};

GupXml loadGupXml()
{
	GupXml xml;
	// cwd first (the reference's shape — GupParameters gupParams(L"gup.xml")),
	// then the folder beside the executable (a hand-run from anywhere else).
	std::vector<std::string> candidates;
	candidates.push_back("gup.xml");
	char exePath[4096];
	uint32_t size = sizeof(exePath);
	if (_NSGetExecutablePath(exePath, &size) == 0)
	{
		std::string p(exePath);
		const size_t slash = p.find_last_of('/');
		if (slash != std::string::npos)
			candidates.push_back(p.substr(0, slash) + "/gup.xml");
	}

	for (const std::string &path : candidates)
	{
		@autoreleasepool
		{
			NSString *nsPath = [NSString stringWithUTF8String:path.c_str()];
			NSXMLDocument *doc =
				[[NSXMLDocument alloc] initWithContentsOfURL:[NSURL fileURLWithPath:nsPath]
													  options:0 error:nullptr];
			if (doc == nil)
				continue;
			// The schema is wingup's <GUPInput> with flat children
			// (xmlTools.cpp:30-90's GupParameters read).
			for (NSXMLNode *child in [doc.rootElement children])
			{
				if (![child isKindOfClass:[NSXMLElement class]])
					continue;
				NSXMLElement *element = (NSXMLElement *)child;
				NSString *name = element.name;
				NSString *text = element.stringValue;
				if (text == nil)
					continue;
				const std::string value([text UTF8String]);
				if ([name isEqualToString:@"Version"]) xml.version = value;
				else if ([name isEqualToString:@"InfoUrl"]) xml.infoUrl = value;
				else if ([name isEqualToString:@"SoftwareName"]) xml.softwareName = value;
				else if ([name isEqualToString:@"ClassName2Close"]) xml.className = value;
				else if ([name isEqualToString:@"MessageBoxTitle"]) xml.messageBoxTitle = value;
				else if ([name isEqualToString:@"SilentMode"]) xml.silentMode = value;
			}
			break;
		}
	}
	return xml;
}

// ---------------------------------------------------------------------------
// The bundle being updated: the helper's own, four levels up from its
// executable (updater → Resources → Contents → the .app).
// ---------------------------------------------------------------------------

std::string hostBundlePath()
{
	char exePath[4096];
	uint32_t size = sizeof(exePath);
	if (_NSGetExecutablePath(exePath, &size) != 0)
		return std::string();
	std::string p(exePath);
	// Four levels up: gup → updater → Resources → Contents → <Name>.app
	for (int up = 0; up < 4; ++up)
	{
		const size_t slash = p.find_last_of('/');
		if (slash == std::string::npos)
			break;
		p = p.substr(0, slash);
	}
	if (p.size() > 4 && p.compare(p.size() - 4, 4, ".app") == 0 &&
	    [[NSFileManager defaultManager] fileExistsAtPath:@(p.c_str())])
		return p;
	// The shape changed under us — fall back to whatever AppKit says the
	// bundle is, rather than swapping something we cannot name.
	NSString *bundle = [NSBundle mainBundle].bundleURL.path;
	return bundle != nil ? std::string([bundle UTF8String]) : std::string();
}

// The destination file name (winmain.cpp:1966-1970 — the URL's file name,
// with the extension made right when it is not).
std::string destFileName(const std::string &url)
{
	const size_t slash = url.find_last_of('/');
	std::string name = (slash == std::string::npos) ? url : url.substr(slash + 1);
	if (name.empty())
		name = "update.zip";
	if (name.find('.') == std::string::npos)
		name += ".zip";
	return name;
}

// ---------------------------------------------------------------------------
// The app-update road (wingup's wWinMain tail, :1824-2038).
// ---------------------------------------------------------------------------

int appUpdateRoad(const HelperArgs &args, const GupXml &xml)
{
	// Silent mode: gup.xml answers yes by default, and -verbose turns it off
	// (winmain.cpp:1857-1861 — the manual road's marker).
	bool silent = (xml.silentMode != "no");
	if (args.verbose)
		silent = false;

	const std::string currentVersion =
		args.version.empty() ? xml.version : args.version;
	const std::string infoUrl = args.infoUrl.empty() ? xml.infoUrl : args.infoUrl;

	// Get update info (winmain.cpp:1849-1874): a failure is logged, and shown
	// only when not silent — the reference's "curl error" box keeps its shape,
	// its title naming this port's transport.
	writeLog("the helper started with version:", currentVersion);
	FeedInfo feed = fetchFeedInfo(infoUrl, currentVersion, xml.softwareName);
	if (!feed.fetched)
	{
		writeLog("getUpdateInfo failed:", feed.error);
		if (!silent)
			showDownloadErrorBox("Update check failed", feed.error);
		return -1;
	}

	if (!feed.needUpdate)
	{
		writeLog("the feed answers: nothing newer than", currentVersion);
		// The manual road's "No update" box (winmain.cpp:1879-1888); the
		// silent road stays quiet, the way the reference's does.
		if (!silent)
			showNoUpdateDialog(xml.messageBoxTitle);
		return 0;
	}

	// The domain gate (winmain.cpp:1891-1901, verbatim shape): the download
	// must live under the forced domain or the helper refuses before asking.
	if (!args.forceDomain.empty())
	{
		if (feed.downloadUrl.size() <= args.forceDomain.size() ||
		    feed.downloadUrl.compare(0, args.forceDomain.size(), args.forceDomain) != 0)
		{
			writeSecurityError(args.errLogPath,
			                   "Download URL does not match the expected domain:",
			                   feed.downloadUrl);
			return -1;
		}
	}

	// The question (winmain.cpp:1909-1938). The message carries the two
	// version lines the reference appends; the current version is shown as the
	// product states it (1.0.3 — the reference's productVersionToFileVersion
	// pads Notepad++'s four-component internal version, and this product's
	// version is three components, the shape the About dialog shows).
	UpdateDialogTexts texts;
	texts.title = "Textoryx Update Available";
	texts.message = std::string("An update package is available, do you want to download it?")
	                + "\n\nCurrent version is   : " + currentVersion
	                + "\nAvailable version is : " + feed.version;

	const UpdateAnswer answer = showUpdateAvailableDialog(texts);
	writeLog("the question was answered:", answer == UpdateAnswerYes ? "Yes" :
	        answer == UpdateAnswerYesSilent ? "Yes (Silent)" :
	        answer == UpdateAnswerNever ? "Never" : "No");

	const std::string settingsDir = settingsDirFromErrLogPath(args.errLogPath);
	const std::string targetBundle = hostBundlePath();

	if (answer == UpdateAnswerNo)
		return 0;

	if (answer == UpdateAnswerNever)
	{
		// NPPM_DISABLEAUTOUPDATE in file form (NppBigSwitch.cpp:807-812): the
		// app's watcher sets the mode off and persists it at once — the
		// reference's in-memory disable saved at exit, made durable where it
		// is asked for.
		if (!writeNeverRequest(settingsDir))
			writeLog("the never request was not written — no settings folder?",
			         settingsDir);
		return 0;
	}

	// Yes / Yes (Silent) — download, verify, stage (winmain.cpp:1959-1985).
	InstallParams params;
	params.downloadUrl = feed.downloadUrl;
	params.digest = feed.digest;
	params.version = feed.version;
	params.settingsDir = settingsDir;
	params.errLogPath = args.errLogPath;
	params.targetBundle = targetBundle;
	params.messageBoxTitle = xml.messageBoxTitle;
	params.softwareName = xml.softwareName;
	params.silent = (answer == UpdateAnswerYesSilent);
	params.pid = args.pid;

	if (targetBundle.empty())
	{
		writeLog("the helper could not name the bundle to update", "");
		if (!silent)
			showDownloadErrorBox("Update failed",
			                     "The updater could not work out which application "
			                     "it is updating.");
		return -1;
	}

	const std::string dest = downloadDestDir() + "/" + destFileName(feed.downloadUrl);
	std::string staged;
	std::string failReason;
	if (!downloadAndStagePackage(params, dest, !params.silent, staged, failReason))
	{
		if (failReason == "cancelled")
		{
			// MSGID_DOWNLOADSTOPPED's shape (winmain.cpp:1055-1058).
			if (!params.silent)
				showDownloadStoppedBox(params.messageBoxTitle,
					"Download is stopped by user. Update is aborted.");
		}
		else
		{
			writeLog("the download or staging failed:", failReason);
			if (!params.silent)
				showDownloadErrorBox(
					"Update download failed",
					"A fail occurred while trying to download: \n" +
						params.downloadUrl + "\n\n" + failReason);
		}
		::remove(dest.c_str());
		return -1;
	}

	// Install (winmain.cpp:2029-2038 → runInstaller, re-cast as the swap).
	return runInstallSwap(params, staged);
}

// ---------------------------------------------------------------------------
// The options road (IDM_CONFUPDATERPROXY → gup -options, winmain.cpp:1830-
// 1841). wingup edits gupOptions.xml — the cURL proxy document. This port's
// NSURLSession follows the system proxy on its own, so there is nothing for
// the updater to configure: the road says so and offers the system's own
// network settings, the honest counterpart of a dialog with nothing to edit.
// ---------------------------------------------------------------------------

int optionsRoad()
{
	ensureHelperApp();
	NSAlert *alert = [[NSAlert alloc] init];
	[alert setMessageText:@"Updater proxy"];
	[alert setInformativeText:
		@"Textoryx's updater follows the system's proxy settings — there is "
		 @"nothing for it to configure separately.\n\nThe proxy lives in "
		 @"System Settings ▸ Network."];
	[alert addButtonWithTitle:@"Close"];
	[alert addButtonWithTitle:@"Open Network Settings"];
	if ([alert runModal] == NSAlertSecondButtonReturn)
		[[NSWorkspace sharedWorkspace]
			openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.network"]];
	return 0;
}

} // namespace

// ---------------------------------------------------------------------------
// main — the road dispatch (wingup's wWinMain order: options, the plugin
// trio, the app-update tail).
// ---------------------------------------------------------------------------

int main(int argc, const char *argv[])
{
	return [argc, argv]() -> int {
		@autoreleasepool
		{
			std::vector<std::string> args;
			for (int i = 1; i < argc; ++i)
				args.emplace_back(argv[i]);

			// Phase 103: match the host app's palette. The app hands its current
			// AppKit appearance as -appearance=; set it before any window so every
			// dialog, alert and progress box draws in the app's palette instead of
			// the system's (a light theme on a dark system must not split them).
			{
				const HelperArgs parsed = parseArgs(args);
				if (!parsed.appearance.empty())
				{
					ensureHelperApp();
					[NSApp setAppearance:[NSAppearance appearanceNamed:
						parsed.appearance == "darkaqua" ? NSAppearanceNameDarkAqua
						                                : NSAppearanceNameAqua]];
				}
			}

			if (args.empty())
			{
				// The reference with no parameters still checks (its gup.xml
				// carries the version and the feed) — same here.
				return appUpdateRoad(parseArgs(args), loadGupXml());
			}

			const std::string road = args[0];
			const std::vector<std::string> tail(args.begin() + 1, args.end());

			if (road == "-options")
				return optionsRoad();
			if (road == "-clean")
				return pluginCleanRoad(tail);
			if (road == "-moveFolder")
				return pluginMoveRoad(tail);
			if (road == "-unzip")
				return pluginUnzipRoad(tail);

			return appUpdateRoad(parseArgs(args), loadGupXml());
		}
	}();
}
