// NppAutoCompletion.h — macOS port of PowerEditor/src/ScintillaComponent/
// AutoCompletion.h (136 lines). The class surface, the member set and the
// nested types are verbatim; the Win32-only plumbing inside the .cpp is
// mapped to its macOS equivalent (docs/PLATFORM_MAPPING.md, Phase 40):
//
//   * the view is the port's abstract ScintillaEditView seam
//     (NppScintillaEditView.h) instead of the concrete Win32 wrapper;
//   * the autocompletion list itself is Scintilla's own (SCI_AUTOCSHOW via
//     showAutoCompletion, the XPM FUNC/BOX images through SCI_REGISTERIMAGE —
//     the vendored Cocoa list box parses the same XPM text);
//   * the path completion (showPathCompletion) keeps the reference's
//     algorithm, with the drive-letter path grammar mapped to POSIX paths
//     (Tier-2, see the .cpp);
//   * the two instances (Notepad_plus::_autoCompleteMain / _autoCompleteSub)
//     live per editor view in the App layer;
//   * the calltip half is the sibling `FunctionCallTip` class
//     (NppFunctionCallTip.{h,cpp}, ✅42) — the <Environment> attributes it
//     consumes are fed here, verbatim.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>
#include <vector>

#include "NppBaseTypes.h"   // size_t/UINT aliases
#include "NppColors.h"      // COLORREF
#include "NppConstants.h"   // LangType
#include "NppFunctionCallTip.h"
#include "NppXml.h"

class ScintillaEditView;
struct MatchedPairConf;

// AutoCompletion.h:33-38 — verbatim.
struct MatchedCharInserted {
	MatchedCharInserted() = delete;
	char _c;
	size_t _pos;
	MatchedCharInserted(char c, size_t pos) : _c(c), _pos(pos) {}
};

// AutoCompletion.h:40-51 — verbatim.
class InsertedMatchedChars {
public:
	void init(ScintillaEditView* pEditView) { _pEditView = pEditView; }
	void removeInvalidElements(MatchedCharInserted mci);
	void add(MatchedCharInserted mci);
	bool isEmpty() const { return _insertedMatchedChars.size() == 0; }
	intptr_t search(char startChar, char endChar, size_t posToDetect);

private:
	std::vector<MatchedCharInserted> _insertedMatchedChars;
	ScintillaEditView* _pEditView = nullptr;
};

// AutoCompletion.h:53-136 — verbatim surface.
class AutoCompletion {
public:
	explicit AutoCompletion(ScintillaEditView* pEditView) : _pEditView(pEditView), _funcCalltip(pEditView) {
		// Do not load any language yet
		_insertedMatchedChars.init(_pEditView);
	}

	~AutoCompletion() {
		delete _pXmlFile;
	}

	// AutoCompletion.h:64-72 — the element/calltip colour slots.
	enum class AutocompleteColorIndex {
		autocompleteText,
		autocompleteBg,
		selectedText,
		selectedBg,
		calltipBg,
		calltipText,
		calltipHighlight
	};

	bool setLanguage(LangType language);

	// AutoComplete from the list
	bool showApiComplete();
	// WordCompletion from the current file
	bool showWordComplete(bool autoInsert);   // autoInsert true if completion should fill in the word on a single match
	// AutoComplete from both the list and the current file
	bool showApiAndWordComplete();
	// Parameter display from the list
	bool showFunctionComplete();
	// Autocomplete from path.
	void showPathCompletion();

	void insertMatchedChars(int character, const MatchedPairConf& matchedPairConf);
	void update(int character);
	void callTipClick(size_t direction);
	void getCloseTag(char* closeTag, size_t closeTagLen, size_t caretPos, bool isHTML) const;

	static void setColour(COLORREF colour2Set, AutocompleteColorIndex i);
	static void drawAutocomplete(const ScintillaEditView* pEditView);

protected:
	// AutoCompletion.cpp:1262-1268 — the static defaults, verbatim.
	static COLORREF _autocompleteBg;
	static COLORREF _autocompleteText;
	static COLORREF _selectedBg;
	static COLORREF _selectedText;
	static COLORREF _calltipBg;
	static COLORREF _calltipText;
	static COLORREF _calltipHighlight;

private:
	bool _funcCompletionActive = false;
	ScintillaEditView* _pEditView = nullptr;
	LangType _curLang = L_TEXT;
	NppXml::Document _pXmlFile = nullptr;
	NppXml::Element _xmlKeyword{};
	bool _isFxImageRegistered = false;
	bool _isFxImageRegisteredDark = false;

	InsertedMatchedChars _insertedMatchedChars;

	bool _ignoreCase = true;

	std::vector<std::string> _keyWordArray;
	std::string _keyWords;
	size_t _keyWordMaxLen = 0;

	FunctionCallTip _funcCalltip;

	const wchar_t* getApiFileName();
	void getWordArray(std::vector<std::string>& wordArray, const char* beginChars, const char* excludeChars) const;

	// Type of autocomplete function (AutoCompletion.h:127-132).
	enum AutocompleteType {
		autocFunc,
		autocFuncAndWord,
		autocFuncBrief,
		autocWord
	};

	// AutoComplete code merged into 1 function (AutoCompletion.h:135).
	bool showAutoComplete(AutocompleteType autocType, bool autoInsert);

	// NppDarkMode::isThemeDark() (AutoCompletion.cpp:423) — live since Phase 55:
	// the tree-view style resolved from the theme's Default Style picks the dark
	// or the light auto-completion XPM set.
	static bool isThemeDark();
};
