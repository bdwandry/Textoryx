// NppAppDefaults.cpp — see NppAppDefaults.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#include "NppAppDefaults.h"

#include "NppCommon.h"        // wstring2string (the localization id hop, Phase 61)
#include "Parameters.h"      // NppParameters language + stylers tables (Phase 35/37)
#include "Scintilla.h" // SC_MOD_* / SC_PERFORMED_* (vendored, header search path)

NppAppDefaults& nppAppDefaults()
{
	static NppAppDefaults singleton;
	return singleton;
}

// NppParameters::_sintillaModEventMask (Parameters.h:2010 member initializer).
// Phase 21 (config.xml) / 43 (Preferences) update it the way Windows'
// addScintillaModEventMask() does; the factory default below is what every
// view creation and activateBuffer() document swap uses until then.
unsigned long nppScintillaModEventMask()
{
	static unsigned long mask = SC_MOD_DELETETEXT | SC_MOD_INSERTTEXT |
	                            SC_PERFORMED_UNDO | SC_PERFORMED_REDO |
	                            SC_MOD_CHANGEINDICATOR;
	return mask;
}

// macOS has no ANSI codepage selection — the text system is UTF-8 end to
// end, so the port reports the Windows "UTF-8 system codepage" (beta) state
// permanently. Notepad_plus.cpp:727-731 then keeps IDM_FORMAT_ANSI and
// IDM_FORMAT_CONV2_ANSI disabled; the View-menu/Encoding ports read this
// single flag instead of a system-codepage query.
bool nppIsCurrentSystemCodepageUTF8()
{
	return true;
}

// --- Language-resolution seam ------------------------------------------------
// Phase 35: these delegate to the NppParameters language table (the
// langs.xml/langs.model.xml chapter, Parameters.cpp — the Windows
// NppParameters::getLangFromExt/getLangFromIndex/getLangFromID trio the
// Buffer/WindowsDlg/undoStreamComment consumers read through here).

LangType nppLangFromExt(const wchar_t* ext)
{
	return NppParameters::getInstance().getLangFromExt(ext);
}

// Buffer.cpp:325 — the file-open ext match goes through the live UDL
// containers (Phase 39 real; NppParameters::getUserDefinedLangNameFromExt,
// Parameters.cpp:2020-2054).
const wchar_t* nppUserDefinedLangNameFromExt(const wchar_t* ext, const wchar_t* fileName)
{
	return NppParameters::getInstance().getUserDefinedLangNameFromExt(ext, fileName);
}

Lang* nppGetLangFromIndex(int idx)
{
	return NppParameters::getInstance().getLangFromIndex(idx);
}

// NppParameters::getLangFromID (Parameters.h:1458) — table scan.
Lang* nppGetLangFromID(LangType langID)
{
	return NppParameters::getInstance().getLangFromID(langID);
}

// --- Lexer-styler seam ---------------------------------------------------------
// The stylers.xml array arrives with Phase 37; the empty array below is the
// reference's state before feedStylerArray runs (getLangFromExt's first loop
// then never matches, exactly like a fresh install without stylers entries).
size_t nppGetNbLexerStylers()
{
	return NppParameters::getInstance().getLStylerArray().getNbLexer();
}

const wchar_t* nppGetLexerStylerUserExt(size_t idx)
{
	NppLexerStylerArray& stylers = NppParameters::getInstance().getLStylerArray();
	return idx < stylers.getNbLexer() ? stylers.getLexerFromIndex(idx).getLexerUserExt() : nullptr;
}

const wchar_t* nppGetLexerStylerName(size_t idx)
{
	NppLexerStylerArray& stylers = NppParameters::getInstance().getLStylerArray();
	return idx < stylers.getNbLexer() ? stylers.getLexerFromIndex(idx).getLexerName() : nullptr;
}

// makeStyle's per-language style table (see the header note) — the live
// LexerStylerArray::getLexerStylerByName (Parameters.h:477).
const NppStyleArray* nppGetLexerStylerByName(const wchar_t* langName)
{
	return NppParameters::getInstance().getLStylerArray().getLexerStylerByName(langName);
}

// The live global widget table (Windows getMiscStylerArray/getGlobalStylers
// — the two aliases of NppParameters::_widgetStyleArray).
NppStyleArray& nppGlobalStylerArray()
{
	return NppParameters::getInstance().getGlobalStylers();
}

// --- User-defined-language seam ----------------------------------------------
// Windows: NppParameters::_userLangs (userDefine.lang.xml, Phase 39). Zero
// entries is the Windows state on a fresh install, so newEmptyDocument's UDL
// validation takes its fallback path (reset _udl, use L_TEXT).
size_t nppGetNbUserLang()
{
	return 0; // Phase 39: UDL containers
}

const wchar_t* nppUserLangNameFromIndex(size_t)
{
	return nullptr; // Phase 39: UDL containers
}

// The UDL substyle names (addStyler's L_USER branch, Parameters.cpp:5487 —
// globalMappper().styleNameMapper[styleID], Phase 39 real).
std::string nppGetUdlStyleName(int styleID)
{
	return globalMappper().styleNameMapper[styleID];
}

// --- Localization seam --------------------------------------------------------
// Windows: NativeLangSpeaker::getLocalizedStrFromID(id, default) — looks the
// id up in the loaded localization.xml dictionary (localization.cpp:314-338).
// Phase 61: the registered speaker answers from the loaded pack's MiscStrings
// section; with no pack (or the disabled English pack) it answers the default,
// which is also the Windows result when no language pack is loaded. The id is
// the reference's char* XML attribute name; the seam's wchar_t* is the ASCII
// MiscStrings key, so the wide→narrow hop is the CP_UTF8 one.
std::wstring nppLocalizedStr(const wchar_t* id, const std::wstring& defaultValue)
{
	NativeLangSpeaker* spk = NppParameters::getInstance().getNativeLangSpeaker();
	if (!spk || !id)
		return defaultValue;
	return spk->getLocalizedStrFromID(wstring2string(id).c_str(), defaultValue);
}
