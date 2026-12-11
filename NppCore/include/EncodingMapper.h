// EncodingMapper.h — port of PowerEditor/src/EncodingMapper.h (8.991).
// Charset-name alias ↔ code-page map used by FileManager::detectCodepage
// (uchardet result → code page) and getHtmlXmlEncoding (xml/html header →
// code page). The table itself is byte-identical to the reference
// (EncodingMapper.cpp:23-73); see the .cpp for the Windows-ID comments.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string.h>

struct EncodingUnit
{
	int _codePage;
	const char* _aliasList;
};

// reference: EncodingMapper.h:26 (the class is stateless — the singleton is
// the reference's shape, kept for call-site identity).
class EncodingMapper
{
public:
	static EncodingMapper& getInstance()
	{
		static EncodingMapper em;
		return em;
	}

	// the returned encoding is -1 while the corresponding menu item is not there
	int getEncodingFromIndex(int index) const;
	int getIndexFromEncoding(int encoding) const;

	// the returned encoding is -1 for unknown aliases; SC_CP_UTF8 for "utf-8"/"utf8"
	int getEncodingFromString(const char *encodingAlias) const;

private:
	EncodingMapper() = default;
	~EncodingMapper() = default;

	EncodingMapper(EncodingMapper const&) = delete;
	EncodingMapper(EncodingMapper&&) = delete;
	EncodingMapper& operator=(EncodingMapper const&) = delete;
	EncodingMapper& operator=(EncodingMapper&&) = delete;
};

// reference: EncodingMapper.cpp:75 — case-insensitive token membership in a
// space-separated alias list.
bool isInListA(const char *token, const char *list);
