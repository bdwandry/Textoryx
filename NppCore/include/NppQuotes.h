// NppQuotes.h — the ghost-typing easter eggs' data and lookup (Phase 102).
//
// The reference carries the whole quote mechanism in Notepad_plus.cpp: the
// QuoteParams type (Notepad_plus.h:134-157), the 281-row table
// (Notepad_plus.cpp:8039-8322), the trolling constants (:8326-8345), the
// lookup getQuoteIndexFrom (:8640-8661) and the two statics it calls
// (getRandomAction :8348-8351, getRandomNumber Notepad_plus.h:679-684). The
// port keeps the same split the reference has: the DATA and the LOOKUP are
// platform-independent and live here in NppCore; the typing player that
// consumes them (threadTextPlayer/threadTextTroller, :8365-8597) drives
// Scintilla and menu commands, so it lives in the App layer
// (Sources/App/NppGhostTyping.mm).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>

#include "NppConstants.h"   // LangType
#include <Scintilla.h>      // SC_CP_UTF8 (QuoteParams::_encoding's factory value)

// Notepad_plus.h:134-157 — verbatim, including the reset() the boot road
// (Notepad_plus_Window.cpp:374/400) calls before it fills a user quote.
struct QuoteParams
{
	enum Speed { slow = 0, rapid, speedOfLight };

	QuoteParams() {}
	QuoteParams(const wchar_t* quoter, Speed speed, bool shouldBeTrolling, int encoding, LangType lang, const wchar_t* quote) :
		_quoter(quoter), _speed(speed), _shouldBeTrolling(shouldBeTrolling), _encoding(encoding), _lang(lang), _quote(quote) {}

	void reset() {
		_quoter = nullptr;
		_speed = rapid;
		_shouldBeTrolling = false;
		_encoding = SC_CP_UTF8;
		_lang = L_TEXT;
		_quote = nullptr;
	}

	const wchar_t* _quoter = nullptr;
	Speed _speed = rapid;
	bool _shouldBeTrolling = false;
	int _encoding = SC_CP_UTF8;
	LangType _lang = L_TEXT;
	const wchar_t* _quote = nullptr;
};

// Notepad_plus.cpp:8039-8322 — the table. `quotes[]` is file-static there and
// stays file-static here; these two are the accessors the App layer needs
// (the reference reaches the array directly because the lookup and the player
// are members of the same class).
size_t nppQuotesCount();
const QuoteParams* nppQuoteAt(size_t index);

// Notepad_plus.cpp:8640-8661 getQuoteIndexFrom — verbatim, including the two
// sentinel answers: -1 (null input, or no row carries the name — a near-miss
// of the trigger word, or "Anonymous #103" which the table skips, :8183-8184)
// and -2
// ("Get them all!!!", which the reference answers with the empty
// showAllQuotes, :8664-8666). The match is _wcsicmp on both sides — the
// trigger word is "random" in any case, and so is every author name.
// "random" re-seeds with time(NULL) like :8651 and answers a row index.
int nppGetQuoteIndexFrom(const wchar_t* quoter);

// NppCommands.cpp:3769-3771/3777-3779 — the noEasterEggs.xml marker: the
// reference asks doesFileExist(getNppPath() + "\\noEasterEggs.xml") on the
// selection road. The port's install directory is the bundle's Resources
// (Phase 35's _nppPath mapping), and — the Phase-81 pattern every other
// install-directory marker follows — the user's settings directory is the
// second home, because a signed bundle seals Contents/Resources.
bool nppNoEasterEggsMarkerExists();

// Notepad_plus.cpp:8326-8345 — the trolling constants, verbatim. The
// reference declares them at namespace scope in the .cpp; the port names them
// because the player that reads them lives in another file. actionArray is
// the reference's: 30 slots, one of them act_trolling (:8344), so a
// qualifying character trolls with probability 1/30.
extern const int nppNbWtf;
extern const wchar_t* const nppWtf[];
extern const int nppNbIntervalTime;
extern const int nppIntervalTime[];
extern const int nppNbPauseTime;
extern const int nppPauseTime[];
extern const int nppActDoNothing;
extern const int nppActTrolling;
extern const int nppNbAct;
extern const int nppActionArray[];
extern const int nppMaxRange;

// Notepad_plus.cpp:8348-8351 getRandomAction — verbatim.
int nppGetRandomAction(int ranNum);

// Notepad_plus.h:679-684 getRandomNumber — verbatim, default argument
// included. The reference seeds with srand(time(NULL)) at the head of both
// player threads (Notepad_plus.cpp:8368/:8523) and again on every "random"
// lookup (:8651); the port seeds at the head of the player the same way, so
// two quotes started in the same second draw the same sequence here exactly
// as they do on Windows.
int nppGetRandomNumber(int rangeMax = -1);
