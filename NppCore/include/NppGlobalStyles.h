// NppGlobalStyles.h — global (widget) style model, ported from
// PowerEditor/src/Parameters.h:334-492 (struct Style / StyleArray /
// GlobalOverride / LexerStyler / SortLexersInAlphabeticalOrder /
// LexerStylerArray, Windows reference, GPL-3.0).
//
// Scope split vs. the Windows singleton:
//   • Phase 7 (this file): the struct definitions + the factory style table
//     that the Windows build seeds from stylers.model.xml <GlobalStyles>.
//   • Phase 37 (this file's second half): the LexerStylerArray the load()
//     chapter feeds from the user stylers.xml (Parameters.cpp:1520-1563
//     loadStylersXml → 2183 getUserStylersFromXmlTree → 5278 feedStylerArray,
//     all in Parameters.cpp). The live arrays are NppParameters members
//     (_widgetStyleArray / _lexerStylerVect, Parameters.h:1855-1856); the
//     editor reads them through NppParameters::getGlobalStylers()/
//     getLStylerArray() exactly where the Windows code calls
//     nppParams.getMiscStylerArray()/getLStylerArray(). The Phase-7 factory
//     seed (nppDefaultGlobalStyles) is retired — the XML chain is its source.
//
// Type adaptations (documented, PORTING_CONVENTIONS §3):
//   • std::wstring names → std::string, always UTF-8 (macOS port rule: the
//     document code page is SC_CP_UTF8; Windows wstring names are ASCII here).
//     Exception: the LexerStyler name/desc/ext stay std::wstring — they are
//     matched against _langNameInfoArray._langName (wchar_t) with std::wcscmp,
//     verbatim like the reference.
//   • COLORREF → NppColors.h uint32_t (same 0x00BBGGRR layout).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <algorithm>
#include <stdexcept>
#include <cassert>
#include <cstdint>
#include <cstring>
#include <string>
#include <vector>

#include "NppColors.h"     // COLORREF, RGB()
#include "NppConstants.h"  // STYLE_NOT_USED, COLORSTYLE_*, FONTSTYLE_*
#include "NppXml.h"        // Element (StyleArray::addStyler XML feed, Phase 37)

// Windows Parameters.h:334 struct Style — field names and semantics
// identical; _styleDesc/_fontName are UTF-8 std::string (see header note).
struct NppStyle final
{
	int _styleID = STYLE_NOT_USED;
	std::string _styleDesc;

	COLORREF _fgColor = static_cast<COLORREF>(STYLE_NOT_USED);
	COLORREF _bgColor = static_cast<COLORREF>(STYLE_NOT_USED);
	int _colorStyle = COLORSTYLE_ALL;

	bool _isFontEnabled = false;
	std::string _fontName;
	int _fontStyle = STYLE_NOT_USED;
	int _fontSize = STYLE_NOT_USED;

	int _nesting = FONTSTYLE_NONE;

	int _keywordClass = STYLE_NOT_USED;
	std::string _keywords;
};

// Windows Parameters.h:355 struct GlobalOverride — verbatim.
struct NppGlobalOverride final
{
	bool isEnable() const {return (enableFg || enableBg || enableFont || enableFontSize || enableBold || enableItalic || enableUnderLine);}
	bool enableFg = false;
	bool enableBg = false;
	bool enableFont = false;
	bool enableFontSize = false;
	bool enableBold = false;
	bool enableItalic = false;
	bool enableUnderLine = false;
};

// Windows Parameters.h:369 struct StyleArray — the lookup subset used by the
// editor configuration code (findByName/findByID; iteration via begin/end).
struct NppStyleArray
{
	auto begin() const { return _styleVect.begin(); }
	auto end() const { return _styleVect.end(); }
	auto begin() { return _styleVect.begin(); }
	auto end() { return _styleVect.end(); }
	void clear() { _styleVect.clear(); }

	NppStyle* findByID(int id) {
		auto it = std::find_if(_styleVect.begin(), _styleVect.end(),
			[&id](const NppStyle& s) { return s._styleID == id; });

		return (it != _styleVect.end()) ? &(*it) : nullptr;
	}

	// Windows Parameters.h:378 StyleArray::addStyler(styleID, styleName) —
	// the plain-entry overload (black-on-white) the UDL feed uses
	// (Parameters.cpp:4402). Joins the UDL chapter (Phase 39).
	void addStyler(int styleID, const std::string& styleName) {
		_styleVect.emplace_back();
		NppStyle& s = _styleVect.back();
		s._styleID = styleID;
		s._styleDesc = styleName;
		s._fgColor = black;
		s._bgColor = white;
	}

	// Windows Parameters.h:373 StyleArray::addStyler(styleID, styleNode) —
	// the XML attribute feed. Parameters.cpp:5465 (Phase 37): the L_USER
	// substyle remap, the hexToColorref colour attrs, the colorStyle/
	// fontName/fontStyle/fontSize/nesting/keywordClass fields and the
	// keywords text node.
	void addStyler(int styleID, const NppXml::Element& styleNode);

	NppStyle* findByName(const std::string& name) {
		auto it = std::find_if(_styleVect.begin(), _styleVect.end(),
			[&name](const NppStyle& s) { return s._styleDesc == name; });

		return (it != _styleVect.end()) ? &(*it) : nullptr;
	}

	// Windows Parameters.h:375 StyleArray::getStyler — verbatim, out_of_range
	// throw included (the Style Configurator's getCurrentStyler catches it,
	// WordStyleDlg.cpp:1452-1473).
	NppStyle& getStyler(size_t index) {
		if (index >=  _styleVect.size())
			throw std::out_of_range("Styler index out of range");
		return _styleVect[index];
	}

	size_t size() const { return _styleVect.size(); }

	const NppStyle* findByID(int id) const {
		auto it = std::find_if(_styleVect.begin(), _styleVect.end(),
			[&id](const NppStyle& s) { return s._styleID == id; });

		return (it != _styleVect.end()) ? &(*it) : nullptr;
	}

	const NppStyle* findByName(const std::string& name) const {
		auto it = std::find_if(_styleVect.begin(), _styleVect.end(),
			[&name](const NppStyle& s) { return s._styleDesc == name; });

		return (it != _styleVect.end()) ? &(*it) : nullptr;
	}

protected:
	std::vector<NppStyle> _styleVect;
};

// Windows Parameters.cpp:5496 — hex "RRGGBB" → COLORREF (channel swap into
// the 0x00BBGGRR layout Scintilla colours messages expect).
inline constexpr COLORREF hexToColorref(uint32_t result)
{
	return (RGB((result >> 16) & 0xFF, (result >> 8) & 0xFF, result & 0xFF)) | (result & 0xFF000000);
}

// Windows Parameters.h:412 struct LexerStyler — one <LexerType> of the
// stylers XML: the StyleArray of its <WordsStyle> entries plus the
// name/desc/ext identity (std::wstring like the reference — the names are
// matched against _langNameInfoArray._langName with std::wcscmp).
struct NppLexerStyler : public NppStyleArray
{
public:
	NppLexerStyler() noexcept = default;
	NppLexerStyler(const NppLexerStyler& ls) noexcept = default;
	NppLexerStyler& operator=(const NppLexerStyler& ls)
	{
		if (this != &ls)
		{
			this->_styleVect = ls._styleVect;
			this->_lexerName = ls._lexerName;
			this->_lexerDesc = ls._lexerDesc;
			this->_lexerUserExt = ls._lexerUserExt;
		}
		return *this;
	}

	void setLexerName(const wchar_t *lexerName)
	{
		_lexerName = lexerName;
	}

	void setLexerDesc(const wchar_t *lexerDesc)
	{
		_lexerDesc = lexerDesc;
	}

	void setLexerUserExt(const wchar_t *lexerUserExt) {
		_lexerUserExt = lexerUserExt;
	}

	const wchar_t* getLexerName() const { return _lexerName.c_str(); }
	const wchar_t* getLexerDesc() const { return _lexerDesc.c_str(); }
	const wchar_t* getLexerUserExt() const { return _lexerUserExt.c_str(); }

private :
	std::wstring _lexerName;
	std::wstring _lexerDesc;
	std::wstring _lexerUserExt;
};

// Windows Parameters.h:453 SortLexersInAlphabeticalOrder — verbatim, the
// "Search result" entry pinned to the front (Style Configurator order).
struct SortLexersInAlphabeticalOrder {
	bool operator() (const NppLexerStyler& l, const NppLexerStyler& r) const {
		if (std::wcscmp(l.getLexerDesc(), L"Search result") == 0)
			return false;
		if (std::wcscmp(r.getLexerDesc(), L"Search result") == 0)
			return true;
		return std::wcscmp(l.getLexerDesc(), r.getLexerDesc()) < 0;
	}
};

// Windows Parameters.h:463 struct LexerStylerArray — verbatim. Fed by
// NppParameters::feedStylerArray (Parameters.cpp:5278); read by makeStyle
// (getLexerStylerByName), getLangFromExt (the user-ext loop) and the
// Style Configurator language list (Phase 38, sort()).
struct NppLexerStylerArray
{
	size_t getNbLexer() const { return _lexerStylerVect.size(); }
	void clear() { _lexerStylerVect.clear(); }

	NppLexerStyler & getLexerFromIndex(size_t index)
	{
		assert(index < _lexerStylerVect.size());
		return _lexerStylerVect[index];
	}

	const wchar_t * getLexerNameFromIndex(size_t index) const { return _lexerStylerVect[index].getLexerName(); }
	const wchar_t * getLexerDescFromIndex(size_t index) const { return _lexerStylerVect[index].getLexerDesc(); }

	NppLexerStyler* getLexerStylerByName(const wchar_t* lexerName) {
		if (!lexerName) return nullptr;
		auto it = std::find_if(_lexerStylerVect.begin(), _lexerStylerVect.end(),
			[&lexerName](const NppLexerStyler& ls) { return std::wcscmp(ls.getLexerName(), lexerName) == 0; });

		return (it != _lexerStylerVect.end()) ? &(*it) : nullptr;
	}

	// Windows Parameters.cpp:5439 — Parameters.h:485 declaration.
	void addLexerStyler(const char* lexerName, const char* lexerDesc, const char* lexerUserExt, const NppXml::Element& lexerNode);

	void sort() {
		std::sort(_lexerStylerVect.begin(), _lexerStylerVect.end(), SortLexersInAlphabeticalOrder());
	}

private :
	std::vector<NppLexerStyler> _lexerStylerVect;
};

// The factory GlobalOverride: all toggles false (Windows default — the
// "Global override" style's colours exist but nothing is enabled until the
// Preferences dialog (Phase 43) turns a toggle on).
const NppGlobalOverride& nppDefaultGlobalOverride();
