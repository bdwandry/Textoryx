// NppHmac.cpp — see NppHmac.h. Objective-C++-free: the two primitives are plain
// C API calls, so the file is a .cpp (the frameworks it needs, IOKit +
// CoreFoundation, are linked by the app target).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#include "NppHmac.h"

#include <cstdio>	// snprintf (hmac.h:52)

#include <CommonCrypto/CommonHMAC.h>
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>

// hmac.h:11-21 — the Windows registry read of HKLM\SOFTWARE\Microsoft\
// Cryptography\MachineGuid. Tier-3 native equivalent: the I/O Kit registry
// property IOPlatformUUID of IOPlatformExpertDevice, the macOS machine
// identifier with the same lifetime guarantees (factory-installed, stable
// across reboots and OS reinstalls, same 36-character UUID shape as the
// Windows MachineGuid, so the derived HMAC has the same entropy).
std::string getMachineGUID()
{
	// IOMainPort is the current name of the deprecated IOMasterPort (macOS 12+);
	// the port's deployment target is macOS 15, so no availability guard is
	// needed. Note the shape of the call: the *out* parameter is the port and
	// the return value is the kern_return_t, and a null out pointer is not
	// checked (it faults inside host_get_io_main).
	mach_port_t mainPort = MACH_PORT_NULL;
	if (IOMainPort(MACH_PORT_NULL, &mainPort) != KERN_SUCCESS)
		return "";	// hmac.h:15 — the registry key could not be opened

	io_iterator_t iterator = IO_OBJECT_NULL;
	// IOServiceGetMatchingServices consumes the matching dictionary.
	if (IOServiceGetMatchingServices(mainPort, IOServiceMatching("IOPlatformExpertDevice"), &iterator) != KERN_SUCCESS)
		return "";

	const io_service_t platform = IOIteratorNext(iterator);
	IOObjectRelease(iterator);
	if (platform == IO_OBJECT_NULL)
		return "";

	const CFTypeRef uuid = IORegistryEntryCreateCFProperty(platform, CFSTR("IOPlatformUUID"), kCFAllocatorDefault, 0);
	IOObjectRelease(platform);
	if (!uuid)
		return "";

	// The reference's char guid[64] buffer, same cap.
	char guid[64]{};
	const bool readable = CFStringGetCString(static_cast<CFStringRef>(uuid), guid, sizeof(guid), kCFStringEncodingUTF8);
	CFRelease(uuid);
	if (!readable)
		return "";

	return std::string(guid);
}

// hmac.h:24-58 — BCrypt SHA256 in HMAC mode → CCHmac(kCCHmacAlgSHA256). The
// 32-byte digest is identical on both platforms for the same key + data; the
// lowercase %02x concatenation is reproduced byte for byte, because this string
// is what config.xml stores and what the integrity comparison compares.
std::string computeHMAC(const std::string& key, const std::string& data)
{
	unsigned char digest[CC_SHA256_DIGEST_LENGTH];
	CCHmac(kCCHmacAlgSHA256,
	       key.data(), key.size(),
	       data.data(), data.size(),
	       digest);

	std::string result;
	char hex[3];
	for (unsigned char b : digest)
	{
		snprintf(hex, sizeof(hex), "%02x", b);
		result += hex;
	}
	return result;
}
