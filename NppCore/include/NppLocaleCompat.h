// NppLocaleCompat.h — MSVC locale API → POSIX newlocale family.
//
// The byte-identical vendored MISC/Common/Sorters.h (Tier 1) uses the MSVC
// locale trio `_locale_t` / `_create_locale(category, "en-US")` /
// `_free_locale` in its numeric sorters (fixed en-US number parsing so a
// decimal dot means the same on every machine). macOS provides the POSIX
// equivalents; this shim maps them so Sorters.h itself stays untouched
// (documented Tier-3 mechanism mapping, same style as NppBaseTypes.h).
//
// Include this header BEFORE "Sorters.h" (NppCommon.h declares stodLocale,
// stringTakeWhileAdmissable and stringReplace used by the numeric sorters).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <locale.h>

#include <cassert>
#include <cerrno>
#include <ctime>
#include <stdexcept>
#include <string>

// MSVC `_locale_t` (the vendored file names the type directly).
typedef locale_t _locale_t;

// MSVC `_create_locale(int category, const char* name)` — POSIX newlocale.
// The category constants (LC_NUMERIC …) share the POSIX values; the name is
// BCP-47 style on Windows ("en-US") — POSIX wants "en_US", so map '-' to
// '_'. Falls back to the C locale (same numeric semantics: dot decimal).
static inline locale_t _create_locale(int category, const char* name)
{
	int mask = LC_ALL_MASK;
	switch (category)
	{
		case LC_COLLATE: mask = LC_COLLATE_MASK; break;
		case LC_CTYPE:   mask = LC_CTYPE_MASK;   break;
		case LC_MONETARY: mask = LC_MONETARY_MASK; break;
		case LC_NUMERIC: mask = LC_NUMERIC_MASK; break;
		case LC_TIME:    mask = LC_TIME_MASK;    break;
		default: break;
	}

	std::string posixName(name);
	for (char& c : posixName)
		if (c == '-')
			c = '_';

	locale_t loc = newlocale(mask, posixName.c_str(), (locale_t)0);
	if (!loc)
		loc = newlocale(mask, "C", (locale_t)0);
	return loc;
}

// MSVC `_free_locale(locale_t)`.
static inline void _free_locale(locale_t loc)
{
	if (loc)
		freelocale(loc);
}
