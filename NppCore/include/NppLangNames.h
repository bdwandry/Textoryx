// NppLangNames.h — the macOS counterpart of the static language-name table
// `ScintillaEditView::_langNameInfoArray` (ScintillaEditView.cpp:99-206) and
// the data half of `Notepad_plus::getLangDesc` (Notepad_plus.cpp:3012-3040).
// Windows keeps the table on ScintillaEditView; the macOS view seam has no
// static data, so the table lives in NppCore next to the LangType enum —
// the Phase-16 status bar (DOC_TYPE part = long name, e.g. "C++ source file")
// and the later NPPM_GETLANGUAGENAME/DESC plugin messages (Phase 59+) share
// it. The full per-language definitions (keywords/comment dicts) arrive with
// the langs.model.xml loader (Phase 35); this table is the name half only.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>

#include "NppConstants.h"   // LangType

// ScintillaEditView.h:231-237 LanguageNameInfo — verbatim.
struct LanguageNameInfo
{
	const wchar_t* _langName = nullptr;
	const wchar_t* _shortName = nullptr;
	const wchar_t* _longName = nullptr;
	LangType _langID = L_TEXT;
	const char* _lexerID = nullptr;
};

// ScintillaEditView.cpp:99 — the table, indexed by LangType (its order must
// respect the enum; the _langID column is the 1:1 guard).
extern LanguageNameInfo nppLangNameInfoArray[L_EXTERNAL + 1];

// Notepad_plus::getLangDesc (:3012) — the built-in half, split into its two
// answers: getName == true is _shortName, getName == false is _longName. The
// external-language branch (L_EXTERNAL..L_END → ExternalLangContainer::_name)
// joins with the user-defined-language loader (Phase 39); until then those ids
// fall back to L_TEXT exactly like the reference's out-of-range clamp.
//
// The L_USER " - <udl>" suffix (:3031-3038) applies to BOTH answers —
// NPPM_GETLANGUAGENAME calls getLangDesc with getName == true and still gets it —
// and it needs the current buffer's UDL name, so the caller passes it in (the
// reference reads the current buffer inside the method). An empty name is the
// reference's "isUserDefineLangExt() is false" state: no suffix.
std::wstring nppGetLangName(LangType langType,
                            const std::wstring& userDefineLangName = std::wstring());  // _shortName
std::wstring nppGetLangDesc(LangType langType,
                            const std::wstring& userDefineLangName = std::wstring()); // _longName
