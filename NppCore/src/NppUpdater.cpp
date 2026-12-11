// NppUpdater.cpp — the auto-update mechanism (Phase 71). See NppUpdater.h for
// the Tier map; the line references below are the reference's.
//
// The shape of the road, from the reference:
//
//   winmain.cpp:978-982    the two paths + `_doesExistUpdater`
//   winmain.cpp:990-994    the startup check (before the window exists)
//   winmain.cpp:1061-1070  the exit check (after the message loop ends)
//   winmain.cpp:430-452    launchUpdater — due-date gate, params, launch, advance
//   Parameters.cpp:9526    buildGupParams — the parameter string
//   NppCommands.cpp:3821   IDM_UPDATE_NPP / IDM_CONFUPDATERPROXY
//   Processus.cpp:22-25    Process::run — one ShellExecute, result dropped
//   verifySignedfile.cpp   SecurityGuard::checkModule — the publisher gate
//   Common.cpp:2544        needsElevation4Access — is the directory writable
//
// Copyright (C)2026 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#include "NppUpdater.h"

#include <mach-o/dyld.h>
#include <spawn.h>
#include <unistd.h>

#include <cstring>
#include <vector>

#include "NppAppDefaults.h"
#include "NppCmdLine.h"
#include "NppCommon.h"
#include "NppFileStatus.h"
#include "Parameters.h"

#ifdef NDEBUG
// The signing gate is the only thing here that talks to Security.framework,
// and it is compiled out of a Debug build — the reference compiles its own
// verification out of Debug too (verifySignedfile.cpp:33-40), so the headers
// and the helpers join it inside the same guard and a Debug build carries
// neither.
#include <CoreFoundation/CoreFoundation.h>
#include <Security/SecBase.h>
#include <Security/SecCode.h>
#include <Security/SecStaticCode.h>
#endif

extern char **environ;

namespace
{

// resource.h:33-34 — verbatim. The first is what the helper queries for the
// download URL of the newest release; the second is the only domain it may
// then follow it to.
constexpr const wchar_t *kInfoUrl =
	L"https://notepad-plus-plus.org/update/getDownloadUrl.php";
constexpr const wchar_t *kForcedDownloadDomain =
	L"https://github.com/notepad-plus-plus/notepad-plus-plus/";

// verifySignedfile.h:75-77 — the three publisher strings the reference hands
// the helper so it can verify the XML answer and the downloaded installer
// against the certificate that signs Notepad++ itself. Tier-4 as a
// *verification target* (that is an Authenticode certificate, and the helper
// that reads them is Windows-only), carried verbatim as the contract text.
constexpr const wchar_t *kSignerDisplayName = L"NOTEPAD++";
constexpr const wchar_t *kSignerSubject =
	// \u00cele, not \xccele: a \x escape consumes every following hex digit,
	// so "\xccele" would be U+0CCE + "le" — the reference's literal is
	// verifySignedfile.h:76's "Île-de-France" (U+00CE).
	L"C=FR, S=\u00cele-de-France, L=Paris, O=\"NOTEPAD++\", "
	L"CN=\"NOTEPAD++\", E=don.h@free.fr";
constexpr const wchar_t *kSignerKeyId =
	L"CC0D94922CDA3A18A7D286138525AF9C3942E9E7"; //=> Should be UPPERCASE

// Parameters.h:1752 `archType()` answers the PE machine constant of the build
// (IMAGE_FILE_MACHINE_AMD64 / IMAGE_FILE_MACHINE_ARM64), and buildGupParams
// turns it into the `-px64`/`-parm64` token the update feed keys on. The
// compiler's own target macros are the same fact on this platform, and the
// tokens stay the reference's: the feed does not know about this port.
const wchar_t *archToken()
{
#if defined(__aarch64__)
	return L" -parm64";
#else
	return L" -px64";
#endif
}

#ifdef NDEBUG

// The two helpers below exist only for the Release-only gate, which is why
// they live inside its `#ifdef`: a Debug build neither calls nor carries
// them.

std::wstring cfString(CFStringRef s)
{
	if (s == nullptr)
		return std::wstring();
	const char *bytes = CFStringGetCStringPtr(s, kCFStringEncodingUTF8);
	if (bytes != nullptr)
		return string2wstring(std::string(bytes));
	const CFIndex len = CFStringGetLength(s);
	const CFIndex max = CFStringGetMaximumSizeForEncoding(len, kCFStringEncodingUTF8) + 1;
	std::vector<char> buf(static_cast<size_t>(max));
	if (CFStringGetCString(s, buf.data(), max, kCFStringEncodingUTF8))
		return string2wstring(std::string(buf.data()));
	return std::wstring();
}

// The Team Identifier of a signed code object, empty when it has none (an
// ad-hoc or unsigned binary reports the empty string, which is exactly the
// answer the gate below needs).
std::wstring signingTeam(SecStaticCodeRef code)
{
	CFDictionaryRef info = nullptr;
	const SecCSFlags flags = static_cast<SecCSFlags>(kSecCSDefaultFlags) |
	                         static_cast<SecCSFlags>(kSecCSSigningInformation);
	std::wstring team;
	if (SecCodeCopySigningInformation(code, flags, &info) == errSecSuccess &&
	    info != nullptr)
	{
		team = cfString(static_cast<CFStringRef>(
			CFDictionaryGetValue(info, kSecCodeInfoTeamIdentifier)));
		CFRelease(info);
	}
	return team;
}

// The host's own Team Identifier, read from the host's own executable through
// the same static-code path the helper is read through, so the two answers are
// comparable. Empty here means "this build is not signed by a team", and the
// gate then has no publisher to compare against.
std::wstring hostTeamIdentifier()
{
	uint32_t size = 0;
	if (_NSGetExecutablePath(nullptr, &size) != 0 || size == 0)
		return std::wstring();
	std::vector<char> real(size);
	if (_NSGetExecutablePath(real.data(), &size) != 0)
		return std::wstring();

	CFURLRef url = CFURLCreateFromFileSystemRepresentation(
		kCFAllocatorDefault, reinterpret_cast<const UInt8 *>(real.data()),
		static_cast<CFIndex>(::strlen(real.data())), false);
	if (url == nullptr)
		return std::wstring();

	SecStaticCodeRef code = nullptr;
	std::wstring team;
	if (SecStaticCodeCreateWithPath(url, kSecCSDefaultFlags, &code) == errSecSuccess)
	{
		team = signingTeam(code);
		CFRelease(code);
	}
	CFRelease(url);
	return team;
}

#endif // NDEBUG

} // namespace

// Parameters.h:1794 / Parameters.cpp:9526-9561 — the reference's static
// member, ported verbatim (the reference builds it in Parameters.cpp; the
// port keeps it beside the mechanism that consumes it). Every token is the
// reference's, including the `-chkCert*` family, whose *meaning* is Tier-4
// (see the header): the helper is told to verify the XML answer and the
// installer against the Notepad++ certificate, and to log a refusal to the
// security error log.
void NppParameters::buildGupParams(std::wstring& params)
{
	params = L"-v";
	// VERSION_INTERNAL_VALUE (resource.h:26) — the port reports the
	// reference's version for the same reason the plugin API does
	// (NppAppDefaults.h:300-311): the feed must answer for 8.991.
	params += nppReportedVersionString();
	params += archToken();

	params += L" -infoUrl=";
	params += kInfoUrl;

	params += L" -forceDomain=";
	params += kForcedDownloadDomain;

	//
	// Verify integrity & authenticiy of server-returned XML (XMLDsig)
	// (reference comment, verbatim)
	//
	params += L" -chkCert4InfoXML";

	params += L" -chkCertKeyId4XML=";
	params += kSignerKeyId;

	//
	// Verify integrity & authenticiy of the downloaded installer
	// (reference comment, verbatim)
	//
	params += L" -chkCertSig=yes";

	params += L" -chkCertRevoc";
	params += L" -chkCertTrustChain";

	params += L" -chkCertName=";
	params += kSignerDisplayName;

	params += L" -chkCertSubject=\"";
	params += stringReplace(kSignerSubject, L"\"", L"{QUOTE}");
	params += L"\"";

	params += L" -chkCertKeyId=";
	params += kSignerKeyId;

	// -errLogPath="\"%LOCALAPPDATA%\\Notepad++\\log\\securityError.log\"" —
	// Tier-2: the reference hands the child the unexpanded %LOCALAPPDATA%
	// form and lets the helper expand it; the port hands the path it already
	// knows (the local settings folder, the reference's %LOCALAPPDATA%\
	// Notepad++ counterpart), quoted the same way.
	params += L" -errLogPath=\"";
	params += NppParameters::getInstance().localSettingsFolder();
	params += L"/log/securityError.log\"";
}

namespace nppupdater
{

// winmain.cpp:978-982 (also NppCommands.cpp:3847-3852 and
// pluginsAdmin.cpp:266-269 — the same three lines).
Paths pathsFrom(const std::wstring &nppPath)
{
	Paths p;
	p.dir = nppPath;
	pathAppend(p.dir, L"updater");
	p.dir += L"/";
	p.fullPath = p.dir;
	pathAppend(p.fullPath, L"gup");
	p.exists = nppDoesFileExist(p.fullPath.c_str());
	return p;
}

// Common.cpp:2544-2570 — the reference asks the ACL for write (or read)
// access and, when the caller is not an administrator, whether the entry is
// even readable; the answer decides `runas` vs `open`. Tier-2: `access(2)`
// is the same question on this platform, and the Tier-4 half is what the
// answer is used for — there is no `runas` here, so `runProcess` records the
// flag and launches as itself.
bool needsElevation4Access(const std::wstring &path2check, bool bWriteAccess)
{
	const std::string path = wstring2string(path2check);
	if (path.empty())
		return false;
	return ::access(path.c_str(), bWriteAccess ? W_OK : R_OK) != 0;
}

// verifySignedfile.cpp:28-41 — `SecurityGuard::checkModule`, including its
// debug escape (the reference's own comment: "Do not check integrity if npp
// is running in debug mode"). Tier-2: the publisher question is asked of
// SecStaticCode — a valid signature, and the same Team Identifier as the
// host when both sides have one. Tier-4: the pinned certificate identity
// above, which has no macOS counterpart (an Apple signing chain carries a
// Team Identifier, not an X.509 subject with a country name).
bool checkModule(const std::wstring &filePath)
{
#ifdef NDEBUG
	const std::string path = wstring2string(filePath);
	if (path.empty())
		return false;

	CFURLRef url = CFURLCreateFromFileSystemRepresentation(
		kCFAllocatorDefault, reinterpret_cast<const UInt8 *>(path.c_str()),
		static_cast<CFIndex>(path.length()), false);
	if (url == nullptr)
		return false;

	SecStaticCodeRef code = nullptr;
	const bool created = SecStaticCodeCreateWithPath(url, kSecCSDefaultFlags,
	                                                 &code) == errSecSuccess;
	CFRelease(url);
	if (!created)
		return false;

	// The signature must be valid. No requirement string is passed: the
	// requirement the reference pins is "signed by the NOTEPAD++ Authenticode
	// certificate", and this platform's form of that question is the team
	// test below.
	bool ok = SecStaticCodeCheckValidityWithErrors(code, kSecCSDefaultFlags,
	                                               nullptr, nullptr) == errSecSuccess;
	if (ok)
	{
		const std::wstring hostTeam = hostTeamIdentifier();
		if (!hostTeam.empty())
		{
			// A helper without the host's team is not one we shipped — the
			// reference's "not our module" answer.
			ok = (signingTeam(code) == hostTeam);
		}
	}
	CFRelease(code);
	return ok;
#else
	// Do not check integrity if npp is running in debug mode (reference
	// comment, verbatim — verifySignedfile.cpp:37-39)
	return true;
#endif
}

// Processus.cpp:22-25 — `Process::run`: one ShellExecute, no wait, no result
// handling. Tier-2: a detached posix_spawn of the same command line, tokenized
// by the reference's own `parseCommandLine` (NppCmdLine.cpp) so the helper
// receives the argv Windows would have handed it; its `-z` extension is inert
// here because no updater parameter is ever that token. SETSID is what makes
// the child survive this process: the updater's whole job is to finish after
// Notepad++ is gone, and a child left in our session would take our hangup.
bool runProcess(const std::wstring &command, const std::wstring &args,
                const std::wstring &curDir, bool isElevationRequired)
{
	// ShellExecute builds the child's command line as `"file" parameters`.
	std::wstring line = L"\"";
	line += command;
	line += L"\" ";
	line += args;

	ParamVector tokens;
	parseCommandLine(line.c_str(), tokens);
	if (tokens.empty())
		return false;

	std::vector<std::string> owned;
	owned.reserve(tokens.size());
	for (const std::wstring &t : tokens)
		owned.push_back(wstring2string(t));
	std::vector<char *> argv;
	argv.reserve(owned.size() + 1);
	for (std::string &t : owned)
		argv.push_back(const_cast<char *>(t.c_str()));
	argv.push_back(nullptr);

	posix_spawn_file_actions_t actions;
	bool haveActions = (::posix_spawn_file_actions_init(&actions) == 0);
	bool haveDir = false;
	if (haveActions && !curDir.empty())
	{
		// The replacement `posix_spawn_file_actions_addchdir` is macOS 26+;
		// the deployment target is 15, so the _np spelling stays (same
		// pragma-block pattern as the port's other deprecated API uses).
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
		haveDir = (::posix_spawn_file_actions_addchdir_np(
			&actions, wstring2string(curDir).c_str()) == 0);
#pragma clang diagnostic pop
	}

	posix_spawnattr_t attr;
	bool haveAttr = (::posix_spawnattr_init(&attr) == 0);
	if (haveAttr)
	{
		short flags = 0;
		::posix_spawnattr_getflags(&attr, &flags);
		::posix_spawnattr_setflags(&attr, flags | POSIX_SPAWN_SETSID);
	}

	pid_t pid = 0;
	const int rc = ::posix_spawn(&pid, owned[0].c_str(),
	                             haveDir ? &actions : nullptr,
	                             haveAttr ? &attr : nullptr,
	                             argv.data(), environ);

	if (haveAttr)
		::posix_spawnattr_destroy(&attr);
	if (haveActions)
		::posix_spawn_file_actions_destroy(&actions);

	// Tier-4: `isElevationRequired` is what chose ShellExecute's "runas" verb.
	// There is no elevation on this road here — the flag is still recorded (the
	// reference records it too, and `shouldDoUAC()` reads it back at exit),
	// and a helper that needs a privileged write must ask for it itself.
	(void)isElevationRequired;

	return rc == 0;
}

// winmain.cpp:430-452 — `launchUpdater`, verbatim including the order: the
// due-date gate is consulted BEFORE the parameters are built, and the date is
// advanced after the launch is merely requested (the reference never learns
// whether the helper succeeded, and it moves the next check on regardless).
bool launchUpdater(const Paths &paths)
{
	NppParameters& nppParameters = NppParameters::getInstance();
	NppGUI& nppGui = nppParameters.getNppGUI();

	// check if update interval elapsed (reference comment, verbatim)
	Date today(0);
	if (today < nppGui._autoUpdateOpt._nextUpdateDate)
		return false;

	std::wstring updaterParams;
	nppParameters.buildGupParams(updaterParams);

	runProcess(paths.fullPath, updaterParams, paths.dir, false);

	// Update next update date (reference comment, verbatim)
	if (nppGui._autoUpdateOpt._intervalDays < 0) // Make sure interval days value is positive
		nppGui._autoUpdateOpt._intervalDays = 0 - nppGui._autoUpdateOpt._intervalDays;
	nppGui._autoUpdateOpt._nextUpdateDate = Date(nppGui._autoUpdateOpt._intervalDays);

	return true;
}

// NppCommands.cpp:3853-3877 — the manual road's shared tail: verify the
// helper, and only then run it with the parameters the caller built
// (`-options` for the proxy, `buildGupParams + " -verbose"` for a check).
// When the gate refuses, the reference does nothing at all, and so does this.
bool runManual(const Paths &paths, const std::wstring &params,
               bool isElevationRequired)
{
	if (!checkModule(paths.fullPath))
		return false;
	return runProcess(paths.fullPath, params, paths.dir, isElevationRequired);
}

namespace
{
// winmain.cpp:977-990's values, recorded at the boot next to the startup
// road (main.mm 8b) and read again by the exit road.
ExitFacts g_exitFacts;
}

void setExitFacts(const ExitFacts &facts)
{
	g_exitFacts = facts;
}

bool exitRoad()
{
	NppParameters& nppParameters = NppParameters::getInstance();
	NppGUI& nppGui = nppParameters.getNppGUI();

	// winmain.cpp:1061-1062, verbatim: refresh, maybe user activated these
	// opts in Preferences.
	const bool doUpdateNpp = nppGui._autoUpdateOpt._doAutoUpdate != NppGUI::autoupdate_disabled;
	const bool updateAtExit = nppGui._autoUpdateOpt._doAutoUpdate == NppGUI::autoupdate_on_exit;

	// winmain.cpp:1063 — the guard, factor for factor: !isException (Tier-2
	// by construction, see NppUpdater.h), !isEndSessionCritical() (live: the
	// SIGTERM/power-off roads mark the session critical before their silent
	// quit — a machine going down must not start an installer), TheFirstOne,
	// isUpExist, isGtXP (Tier-4, always true here), isSignatureOK,
	// doUpdateNpp, updateAtExit. The marker's factor is deliberately absent:
	// winmain.cpp:991 gates the startup road with isNppAutoUpdateDisabled(),
	// :1063 does not gate this one — the reference's asymmetry, kept.
	if (nppParameters.isEndSessionCritical() || !g_exitFacts.firstOne ||
		!g_exitFacts.paths.exists || !g_exitFacts.signatureOK ||
		!doUpdateNpp || !updateAtExit)
		return false;

	if (!launchUpdater(g_exitFacts.paths))
		return false;

	// winmain.cpp:1065-1068 — "for updating the nextUpdateDate in the
	// already saved config.xml" (reference comment, verbatim). The reference
	// rebuilds the whole GUIConfig family; the port's established pattern is
	// the targeted writer for the one entry that changed.
	nppParameters.writeNoUpdateConfig();
	nppParameters.saveConfig_xml();
	return true;
}

} // namespace nppupdater
