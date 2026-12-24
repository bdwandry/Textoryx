// NppGhostTyping.h — the ghost-typing player (Phase 102), the macOS counterpart
// of Notepad_plus::showQuote / showQuoteFromIndex / showAllQuotes
// (Notepad_plus.cpp:8664-8686) and of the two threads those spawn
// (threadTextPlayer :8365-8514, threadTextTroller :8517-8597).
//
// The reference spawns a Win32 thread per quote; the thread sends the menu
// commands (IDM_FILE_NEW, the encoding, the language) and then types the quote
// one character at a time, Sleep()ing between characters and stopping the
// moment the typed-into buffer stops being the view's current buffer. A quote
// whose row says `shouldBeTrolling` pauses now and then for a second thread
// (threadTextTroller) that types one of the five wtf texts and deletes it
// again in one of four ways, all of it serialized against the player by a
// mutex named "nppTextWriter" — observationally the troll runs to completion
// before the quote continues.
//
// Tier-2 adaptation, documented here because it is the one structural change:
// the port drives the same state machine from the main queue instead of a
// dedicated thread. Every character is a scheduled main-queue block, so every
// Scintilla call stays on the thread AppKit requires and there is no window
// between the buffer check and the append. The observable behaviour — the
// characters, the order, the delays' shapes, the buffer-switch abort, the
// troll-then-resume serialization — is the reference's; the mechanism that
// delivers it is GCD's. The reference's own quirks are kept where they are
// not defects (the un-checked "\n- " append at :8489, the stale-read races in
// deleteBack/deleteForward/selectBack are made atomic — see the .mm).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include "NppQuotes.h"   // QuoteParams

@class NppCommandDispatcher;

NS_ASSUME_NONNULL_BEGIN

@interface NppGhostTyping : NSObject

// Notepad_plus::showQuote (Notepad_plus.cpp:8676-8686). `quote` is copied by
// value into the player at this call — the reference stores a pointer to the
// caller's QuoteParams in a function-static TextPlayerParams and reads the
// pointed-to strings from the player thread afterwards (a latent lifetime bug
// when the caller's buffer dies first); the port owns the strings, so the
// pointer never outlives the call. Returns immediately, like CreateThread.
+ (void)showQuote:(const QuoteParams &)quote dispatcher:(NppCommandDispatcher *)dispatcher;

// Notepad_plus::showQuoteFromIndex (Notepad_plus.cpp:8669-8674) — the index
// gate is the reference's (`index < 0 || index >= nbQuote` → return).
+ (void)showQuoteFromIndex:(int)index dispatcher:(NppCommandDispatcher *)dispatcher;

// Notepad_plus::showAllQuotes (Notepad_plus.cpp:8664-8666) — the reference's
// body is empty ("Get them all!!!" answers -2 and does nothing visible). The
// port keeps it empty, for the same reason: it is the reference's behaviour.
+ (void)showAllQuotes;

@end

NS_ASSUME_NONNULL_END
