// NppUpdaterSign.cpp — the updater helper's publisher gate, in its own
// translation unit (Phase 103).
//
// Why this file exists beside NppUpdater.cpp: the gate is the one thing the
// updater helper (Sources/Updater) needs from NppCore, and the helper is a
// separate executable that must NOT drag in the parameters object. NppUpdater.o
// carries NppParameters::buildGupParams next to checkModule, so a helper that
// referenced checkModule there would pull the whole NppParameters chain in with
// it (FileManager, Buffer, the engines, the app seams). A static library
// contributes object files on demand, so giving the gate its own object file
// is what lets the helper link `checkModule` alone — Security.framework and
// nothing else.
//
// The code is NppUpdater.cpp's, moved verbatim: verifySignedfile.cpp:28-41's
// `SecurityGuard::checkModule`, including its debug escape (the reference's own
// comment: "Do not check integrity if npp is running in debug mode"), and the
// two Team Identifier helpers the Release-only gate reads. Tier map unchanged:
// Tier-2 asks the publisher question of SecStaticCode; Tier-4 is the pinned
// Authenticode identity NppUpdater.cpp still hands out as contract text.
//
// Copyright (C)2026 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#include "NppUpdater.h"

#include "NppCommon.h"   // string2wstring

#include <cstring>
#include <vector>

#ifdef NDEBUG
// The gate is the only thing in this file that talks to Security.framework,
// and it is compiled out of a Debug build — the reference compiles its own
// verification out of Debug too (verifySignedfile.cpp:33-40), so the headers
// and the helpers join it inside the same guard and a Debug build carries
// neither.
#include <CoreFoundation/CoreFoundation.h>
#include <Security/SecBase.h>
#include <Security/SecCode.h>
#include <Security/SecStaticCode.h>
#include <mach-o/dyld.h>
#endif

namespace
{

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

namespace nppupdater
{

// verifySignedfile.cpp:28-41 — `SecurityGuard::checkModule`, including its
// debug escape. Tier-2: the publisher question is asked of SecStaticCode — a
// valid signature, and the same Team Identifier as the host when both sides
// have one. Tier-4: the pinned certificate identity NppUpdater.cpp hands out,
// which has no macOS counterpart (an Apple signing chain carries a Team
// Identifier, not an X.509 subject with a country name).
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

} // namespace nppupdater
