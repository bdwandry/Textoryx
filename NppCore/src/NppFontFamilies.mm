// This file is part of the Notepad++ macOS port.
//
// NppParameters::prepareFontsFamilies — the macOS equivalent of the
// Windows GDI font-family enumeration (Parameters.cpp:1058-1090: CreateFont
// + EnumFontFamiliesEx over the default charset, names collected into
// NppParameters::_fontlist). Tier-2 mapping (docs/PLATFORM_MAPPING.md):
// CTFontManagerCopyAvailableFontFamilyNames returns the same sorted
// family-name list the Windows combo feeds; the GDI charset filter has no
// macOS counterpart (the list is system-wide, like the reference's default
// charset pass). Declared in Parameters.cpp as an extern free function;
// lives here so the rest of NppCore stays pure C++.

#include "Parameters.h"

#include <cstring>

#include "NppCommon.h"    // string2wstring

#import <CoreText/CoreText.h>
#import <Foundation/Foundation.h>

std::vector<std::wstring> nppEnumerateFontFamilies()
{
	std::vector<std::wstring> families;

	CFArrayRef names = CTFontManagerCopyAvailableFontFamilyNames();
	if (!names)
		return families;

	const CFIndex count = CFArrayGetCount(names);
	families.reserve(static_cast<size_t>(count));
	for (CFIndex i = 0; i < count; ++i)
	{
		CFStringRef name = static_cast<CFStringRef>(CFArrayGetValueAtIndex(names, i));
		const char* utf8 = CFStringGetCStringPtr(name, kCFStringEncodingUTF8);
		if (utf8)
		{
			families.emplace_back(string2wstring(utf8));
			continue;
		}
		const CFIndex len = CFStringGetLength(name);
		const CFIndex max = CFStringGetMaximumSizeForEncoding(len, kCFStringEncodingUTF8) + 1;
		std::string buf(static_cast<size_t>(max), '\0');
		if (CFStringGetCString(name, buf.data(), max, kCFStringEncodingUTF8))
		{
			buf.resize(std::strlen(buf.c_str()));
			families.emplace_back(string2wstring(buf));
		}
	}
	CFRelease(names);

	return families;
}
