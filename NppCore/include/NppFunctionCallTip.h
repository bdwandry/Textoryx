// NppFunctionCallTip.h — macOS port of PowerEditor/src/ScintillaComponent/
// FunctionCallTip.h (97 lines) + FunctionCallTip.cpp (470 lines): the
// parameter-calltip engine AutoCompletion owns. It resolves the function the
// caret sits inside (`getCursorFunction`), finds that name in the language's
// API file (`loadFunction`), and renders the calltip text with the current
// parameter highlighted (`showCalltip`), including the overload carousel
// (`showNextOverload`/`showPrevOverload`, driven by SCN_CALLTIPCLICK).
//
// The class surface, the member set and the algorithm are verbatim; the
// Win32-only plumbing is mapped to its macOS equivalent
// (docs/PLATFORM_MAPPING.md, Phase 42):
//
//   * the view is the port's abstract ScintillaEditView seam
//     (NppScintillaEditView.h) instead of the concrete Win32 wrapper — the
//     calltip itself is Scintilla's own (SCI_CALLTIPSHOW / CALLTIPSETHLT /
//     CALLTIPACTIVE / CALLTIPCANCEL; the vendored Cocoa frontend draws it in
//     a borderless panel window and routes its mouse clicks to
//     SCN_CALLTIPCLICK, like the Win32 calltip window);
//   * `::strcpy_s(dst, len, src)` → the bounded copy of the same contract
//     (Tier-2 — the allocation is exactly `length + 1`, so the copy cannot
//     overrun; see the .cpp);
//   * `execute(...) == TRUE` → `!= 0` (Tier-2 — TRUE is 1 and Scintilla
//     answers its boolean messages with 0/1).
//
// Phase 40 shipped this header as the seam (the data surface AutoCompletion
// feeds: the <Environment> attributes + the <KeyWord> element) with the
// bodies stubbed; Phase 42 fills them in.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <locale>
#include <memory>
#include <string>
#include <vector>

#include "Scintilla.h"

#include "NppXml.h"
#include "NppScintillaEditView.h"

// FunctionCallTip.h:29 — the parameter/return-value/description string vectors
// below. The pointers are the API document's own attribute strings (the
// document lives in AutoCompletion::_pXmlFile for as long as the language is
// loaded, which is why setLanguageXML drops every cache when it is replaced).
using stringVec = std::vector<const char*>;

// FunctionCallTip.h:31-97 — verbatim.
class FunctionCallTip {
	friend class AutoCompletion;
public:
	explicit FunctionCallTip(ScintillaEditView* pEditView) : _pEditView(pEditView) {}
	~FunctionCallTip() {/* cleanup(); */}
	// FunctionCallTip.cpp:77-88 — set calltip keyword node.
	void setLanguageXML(NppXml::Element xmlKeyword);
	// FunctionCallTip.cpp:90-106 — ch is the character typed, or 0 when
	// another event occurred; needShown forces the attempt. Returns true if
	// the calltip was made visible.
	bool updateCalltip(int ch, bool needShown = false);
	void showNextOverload();
	void showPrevOverload();
	// FunctionCallTip.h:43 — SCI_CALLTIPACTIVE (the `== TRUE` of the Windows
	// build reads `!= 0` here, Tier-2).
	bool isVisible() const { return _pEditView ? _pEditView->execute(SCI_CALLTIPACTIVE) != 0 : false; }
	void close();

private:
	ScintillaEditView* _pEditView = nullptr;	//Scintilla to display calltip in
	NppXml::Element _xmlKeyword{}; //current keyword node (first one)

	intptr_t _curPos = 0;					//cursor position
	intptr_t _startPos = 0;					//display start position

	NppXml::Element _curFunction{}; //current function element
	//cache some XML values n stuff
	std::unique_ptr<char[]> _funcName = nullptr; //name of function
	stringVec _retVals;				//vector of overload return values/types
	std::vector<stringVec> _overloads;	//vector of overload params (=vector)
	stringVec _descriptions;		//vecotr of function descriptions
	size_t _currentNbOverloads = 0;		//current amount of overloads
	size_t _currentOverload = 0;			//current chosen overload
	size_t _currentParam = 0;				//current highlighted param

	char _start = '(';
	char _stop = ')';
	char _param = ',';
	char _terminal = ';';
	std::string _additionalWordChar;
	bool _ignoreCase = true;
	bool _selfActivated = false;

	bool getCursorFunction();		//retrieve data about function at cursor. Returns true if a function was found. Calls loaddata if needed
	bool loadFunction();			//returns true if the function can be found
	void showCalltip();				//display calltip based on current variables
	void reset();					//reset all vars in case function is invalidated
	void cleanup();					//delete any leftovers
	// FunctionCallTip.h:83-86 — the identifier characters of the API grammar
	// (the classic locale, so the C/POSIX alnum table is used everywhere).
	static bool isBasicWordChar(char ch) {
		static const auto& loc = std::locale::classic();
		return std::isalnum(ch, loc) || ch == '_';
	}
	bool isAdditionalWordChar(char ch) const {
		return _additionalWordChar.find(ch) != std::string::npos;
	}

	//lineData[i] is the opening quote; returns the index of its matching closing quote
	//(or of "offset", if the string is left unterminated up to that point)
	static int skipStringLiteral(const char* lineData, int i, intptr_t offset) {
		char quote = lineData[i];
		++i;
		while (i < offset && lineData[i] != quote)
		{
			if (lineData[i] == '\\' && i + 1 < offset)
				++i; //skip escaped character, e.g. the quote in "\""
			++i;
		}
		return i;
	}
};
