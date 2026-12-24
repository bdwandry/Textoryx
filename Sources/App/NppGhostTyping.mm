// NppGhostTyping.mm — the ghost-typing player (Phase 102).
//
// The state machine is the reference's threadTextPlayer (Notepad_plus.cpp:
// 8365-8514) and threadTextTroller (:8517-8597), line by line; the delivery
// mechanism is the main queue instead of a Win32 thread (the Tier-2 note in
// the header). Every reference quirk that is not a defect is kept: the troll
// gate (i > 20, previous character a space, one troll per quote), the reused
// random draw after a troll, the pause-table split on ' ' and '.', the
// author loop's interval-only timing, the un-checked "\n- " append, and the
// "contains Anonymous" (not "starts with") suffix skip that is what makes the
// boot quotes' "Anonymous #999" author silent.
//
// Three races in the reference are closed rather than ported, each because
// the race deletes or stalls real work and no observable behaviour depends on
// it: deleteBack/deleteForward/selectBack read the buffer id before their
// Sleep and check the stale value after (:8603/:8615/:8628), so a tab switch
// during the sleep deletes a character from the document the user switched
// to — the port checks the live value on the main thread, which is the same
// check at the same point in the sequence; method 2's final DELETEBACK runs
// even when its select loop broke on a buffer change (:8576-8581) — the port
// checks like every other step; and method 3's buffer-mismatch return (:8588-
// 8589) leaks the mutex hold, stalling the player thread forever — the port
// releases (resumes the quote, which then aborts on its own check).
//
// The chain's blocks capture the player strongly on purpose: the reference's
// thread owns the typing for as long as it runs, and a weak capture would let
// the player die between two characters. Nothing cycles — each block is
// released after it runs, and the last one (finish/abort) is what releases
// the player.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppGhostTyping.h"

#import "NppCommandDispatcher.h"
#import "NppEditorView.h"
#import "NppViewManager.h"

#include <dispatch/dispatch.h>
#include <algorithm>
#include <chrono>
#include <ctime>
#include <string>
#include <vector>

#include <Scintilla.h>      // SCI_APPENDTEXT & co — the messages the reference sends
#include "NppCommon.h"      // wstring2string (the reference's per-character WideCharToMultiByte)

// The per-launch player counter the QA document files are named by (qa/
// phase102). Every writer here is on the main thread (showQuote is reached
// from the menu command and the boot road, both main), so a plain counter is
// the whole synchronization.
static int s_ghostPlayerSeq = 0;

static uint64_t nppGhostNowMs()
{
	return std::chrono::duration_cast<std::chrono::milliseconds>(
		std::chrono::steady_clock::now().time_since_epoch()).count();
}

// The reference's loops run to lstrlen (:8419, :8493), so a NUL inside the
// text ends it; the port's wstrings carry every code point, so the first NUL
// is cut here instead — the same stopping point for a -qf file that contains
// one.
static void nppGhostCutAtNul(std::wstring& s)
{
	const size_t pos = s.find(L'\0');
	if (pos != std::wstring::npos)
		s.resize(pos);
}

// ---------------------------------------------------------------------------
// The player — one object per showQuote, alive for the length of the typing.
// ---------------------------------------------------------------------------
@interface NppGhostTypingPlayer : NSObject
{
@public
	NppCommandDispatcher *_dispatcher;
	NppEditorView *_view;             // Notepad_plus.cpp:8681 — _pEditView at spawn
	BufferID _targetBufID;            // :8407 — read after the setup commands
	QuoteParams _params;              // the by-value copy
	std::wstring _quoteText;          // owned copies of the two pointers above
	std::wstring _quoterText;
	int _x, _y;                       // the speed scaling (Notepad_plus.cpp:8388-8403)
	size_t _i;                        // the quote character index
	wchar_t _previousChar;
	int _nbTrolling;
	std::vector<int> _generatedRans;
	int _pendingRanNum;               // the draw the reference reuses after a troll
	std::wstring _trollText;
	size_t _trollI;
	int _delMethod, _delI;
	uint64_t _trollStartMs;
	int _trollGateMs;                 // the reference's 1000/x*y head start (:8446)
	size_t _authorI;
	int _seq;
	// QA seams (qa/phase102) — read once, at init, like every NPP_QA_* here.
	BOOL _qa;
	BOOL _qaQuick;
	BOOL _qaForceTroll;
	NSString *_qaDir;
}
- (instancetype)initWithQuote:(const QuoteParams &)quote dispatcher:(NppCommandDispatcher *)dispatcher;
- (void)start;
@end

@implementation NppGhostTypingPlayer

- (instancetype)initWithQuote:(const QuoteParams &)quote dispatcher:(NppCommandDispatcher *)dispatcher
{
	self = [super init];
	if (self)
	{
		_dispatcher = dispatcher;
		_view = [dispatcher viewManager].editView;
		_params = quote;
		_quoteText = quote._quote ? std::wstring(quote._quote) : std::wstring();
		_quoterText = quote._quoter ? std::wstring(quote._quoter) : std::wstring();
		nppGhostCutAtNul(_quoteText);
		nppGhostCutAtNul(_quoterText);

		// Notepad_plus.cpp:8388-8403 — the speed pairs, verbatim.
		switch (quote._speed)
		{
			case QuoteParams::slow:         _x = 1; _y = 1; break;
			case QuoteParams::rapid:        _x = 2; _y = 1; break;
			case QuoteParams::speedOfLight: _x = 1; _y = 0; break;
		}

		_targetBufID = BUFFER_INVALID;
		_i = 0;
		_previousChar = L'\0';
		_nbTrolling = 0;
		_pendingRanNum = 0;
		_trollI = 0;
		_delMethod = -1;
		_delI = 0;
		_trollGateMs = 0;
		_authorI = 0;
		_seq = s_ghostPlayerSeq++;

		NSDictionary *env = NSProcessInfo.processInfo.environment;
		_qa = env[@"NPP_QA_PHASE102"] != nil;
		_qaQuick = env[@"NPP_QA_PHASE102_QUICK"] != nil;
		_qaForceTroll = env[@"NPP_QA_PHASE102_TROLL"] != nil;
		_qaDir = env[@"NPP_QA_PHASE102_DIR"];
	}
	return self;
}

// One log line per event the harness reads (qa/phase102/run.sh). The format
// is the house one: `p102: name=value`, one value per line.
- (void)qaLog:(NSString *)line
{
	if (_qa)
		NSLog(@"p102: %@", line);
}

// The reference's Sleep(), as a scheduled main-queue block. NPP_QA_PHASE102_-
// QUICK collapses every delay to zero — the transport of the timing, not its
// shape: the same draws, the same tables, the same order, at harness speed.
- (void)afterMs:(int)ms block:(dispatch_block_t)block
{
	NSTimeInterval seconds = _qaQuick ? 0.0 : (NSTimeInterval)ms / 1000.0;
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)),
	               dispatch_get_main_queue(), block);
}

// One code point of the text being typed, appended the way the reference
// appends it: WideCharToMultiByte(CP_UTF8, one wchar) then SCI_APPENDTEXT of
// strlen bytes, then the caret to the end (:8472-8475). wstring2string is the
// port's UTF-32→UTF-8, the same conversion for a code point.
- (void)appendOneChar:(wchar_t)ch
{
	const std::wstring one(1, ch);
	const std::string utf8 = wstring2string(one);
	[_view execute:SCI_APPENDTEXT withW:(uptr_t)utf8.size() withL:(sptr_t)utf8.c_str()];
	[_view execute:SCI_GOTOPOS withW:(uptr_t)[_view execute:SCI_GETLENGTH]];
}

// The QA document dump: what the typed-into document holds when the player
// stops, done or aborted. The harness reads these files instead of waiting
// for a long quote to finish at real speed.
- (void)qaWriteDocument:(NSString *)state
{
	if (_qaDir.length == 0)
		return;
	[[NSFileManager defaultManager] createDirectoryAtPath:_qaDir
	                       withIntermediateDirectories:YES attributes:nil error:nil];
	NSString *path = [NSString stringWithFormat:@"%@/p102-quote-%d-%@.txt", _qaDir, _seq, state];
	[[_view getText] writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
	[self qaLog:[NSString stringWithFormat:@"quote-file=%@", path]];
}

// ---------------------------------------------------------------------------
// The setup (Notepad_plus.cpp:8377-8413) — the menu commands the reference's
// player thread sends, then the target buffer id it captures after them.
// ---------------------------------------------------------------------------
- (void)start
{
	[_dispatcher command:IDM_FILE_NEW];

	if (_params._encoding == SC_CP_UTF8)
		[_dispatcher command:IDM_FORMAT_AS_UTF_8];
	else if (_params._encoding >= 0)
		[_view execute:SCI_SETCODEPAGE withW:(uptr_t)_params._encoding];

	NSInteger langMenuId = [_dispatcher commandIdForLangType:_params._lang];
	[_dispatcher command:langMenuId];

	// :8407 — the buffer the quote belongs to, read after the commands.
	_targetBufID = [_view getCurrentBufferID];

	[self qaLog:[NSString stringWithFormat:@"quote-start seq=%d", _seq]];
	[self qaLog:[NSString stringWithFormat:@"quote-speed=%d", (int)_params._speed]];
	[self qaLog:[NSString stringWithFormat:@"quote-lang=%d", (int)_params._lang]];
	[self qaLog:[NSString stringWithFormat:@"quote-trolling=%d", _params._shouldBeTrolling ? 1 : 0]];

	if (_i < _quoteText.size())
		[self advance];
	else
		[self startSuffix];   // the empty-quote shape: the reference's loop body never runs
}

// ---------------------------------------------------------------------------
// The quote loop (:8419-8481)
// ---------------------------------------------------------------------------
- (void)advance
{
	// :8421-8430 — the draw and the troll gate. The gate is the reference's:
	// past character 20, the previous character a space, and the quote's row
	// says it trolls; the action draw then lands on act_trolling 1 time in 30
	// (actionArray, :8344). NPP_QA_PHASE102_TROLL makes the gate's first
	// qualifying character take the troll, so the harness can prove the troll action
	// without waiting on a 1/30 draw.
	int ranNum = nppGetRandomNumber(nppMaxRange);
	int action = nppActDoNothing;

	if (_params._shouldBeTrolling && (_i > 20 && _previousChar == L' ') && _nbTrolling < 1)
	{
		action = _qaForceTroll ? nppActTrolling : nppGetRandomAction(ranNum);
	}

	if (action == nppActTrolling)
	{
		int wtfIndex = nppGetRandomNumber() % nppNbWtf;
		if (std::find(_generatedRans.begin(), _generatedRans.end(), wtfIndex)
			== _generatedRans.end())
		{
			_generatedRans.push_back(wtfIndex);
			++_nbTrolling;
			_trollText = nppWtf[wtfIndex];
			_trollI = 0;
			// :8446 — the player's head start while the troller runs; the
			// resume waits for both it and the troll to be done.
			_trollGateMs = 1000 / _x * _y;
			_trollStartMs = nppGhostNowMs();
			// The reference reuses this draw for the sleep after the troll
			// (:8459-8465 runs with the same ranNum), so the port carries it.
			_pendingRanNum = ranNum;

			[self qaLog:[NSString stringWithFormat:@"troll-fired idx=%d", wtfIndex]];
			[self advanceTrollChar];
			return;   // the quote pauses here; the troll chain resumes it
		}
	}

	[self scheduleCommit:ranNum];
}

// :8457-8466 — the sleep before the character: the pause table on ' ' and
// '.', the interval table on everything else, then the speed scaling. The
// reference's integer shape — divide by x, multiply by y — is kept, which is
// what makes speedOfLight (y = 0) instantaneous.
- (void)scheduleCommit:(int)ranNum
{
	const wchar_t ch = _quoteText[_i];
	const int base = (ch == L' ' || ch == L'.')
		? nppPauseTime[ranNum % nppNbPauseTime]
		: nppIntervalTime[ranNum % nppNbIntervalTime];
	const int sleepTime = base / _x * _y;

	[self afterMs:sleepTime block:^{ [self commitChar]; }];
}

- (void)commitChar
{
	// :8468-8470 — the abort: the view is no longer showing the buffer the
	// quote belongs to, so the typing stops where it stands.
	if ([_view getCurrentBufferID] != _targetBufID)
	{
		[self abortAt:_i];
		return;
	}

	[self appendOneChar:_quoteText[_i]];

	_previousChar = _quoteText[_i];
	++_i;

	if (_i < _quoteText.size())
		[self advance];
	else
		[self startSuffix];
}

// ---------------------------------------------------------------------------
// The author suffix (:8484-8511)
// ---------------------------------------------------------------------------
- (void)startSuffix
{
	// The suffix test is the reference's: the quoter CONTAINS "Anonymous"
	// (find, not a prefix test) — which is what makes the boot quotes'
	// "Anonymous #999" author silent (:8486). Note there is no buffer check
	// before the "\n- " append: the reference has none here either (:8489),
	// and the port keeps that.
	const size_t pos = _quoterText.find(L"Anonymous");
	if (pos == std::wstring::npos)
	{
		static const char suffix[] = "\n- ";
		[_view execute:SCI_APPENDTEXT withW:3 withL:(sptr_t)suffix];
		[_view execute:SCI_GOTOPOS withW:(uptr_t)[_view execute:SCI_GETLENGTH]];

		_authorI = 0;
		[self advanceAuthor];
	}
	else
		[self finish];
}

- (void)advanceAuthor
{
	// :8495-8498 — the author loop always uses the interval table (no pause
	// branch, unlike the quote loop) and the same speed scaling.
	const int ranNum = nppGetRandomNumber(nppMaxRange);
	const int sleepTime = (ranNum + nppIntervalTime[ranNum % nppNbIntervalTime]) / _x * _y;

	[self afterMs:sleepTime block:^{ [self commitAuthorChar]; }];
}

- (void)commitAuthorChar
{
	// :8500-8502 — the same abort, and the same silence: the reference
	// answers ERROR_SUCCESS here without a word.
	if ([_view getCurrentBufferID] != _targetBufID)
	{
		[self abortAt:_i];
		return;
	}

	[self appendOneChar:_quoterText[_authorI]];
	++_authorI;

	if (_authorI < _quoterText.size())
		[self advanceAuthor];
	else
		[self finish];
}

// ---------------------------------------------------------------------------
// The troll (:8517-8597) — type the wtf text, then delete it one of four ways
// ---------------------------------------------------------------------------
- (void)advanceTrollChar
{
	// :8530-8536 — the troller's own delays: the same tables, but NOT scaled
	// by the quote's speed (the reference's troller thread never reads x/y).
	const int ranNum = nppGetRandomNumber(nppMaxRange);
	const wchar_t ch = _trollText[_trollI];
	const int base = (ch == L' ' || ch == L'.')
		? nppPauseTime[ranNum % nppNbPauseTime]
		: nppIntervalTime[ranNum % nppNbIntervalTime];

	[self afterMs:base block:^{ [self commitTrollChar]; }];
}

- (void)commitTrollChar
{
	// :8538-8543 — buffer gone: the reference releases the mutex and stops;
	// the partially typed troll text stays where it was typed, and the player's next
	// check stops it too. The port resumes the quote, which aborts on its own
	// check — the same two stops, in the same order.
	if ([_view getCurrentBufferID] != _targetBufID)
	{
		[self trollFinished];
		return;
	}

	[self appendOneChar:_trollText[_trollI]];
	++_trollI;

	if (_trollI < _trollText.size())
		[self advanceTrollChar];
	else
		[self startTrollDelete];
}

- (void)startTrollDelete
{
	// :8551-8552 — the method draw.
	const int n = nppGetRandomNumber();
	_delMethod = n % 4;
	_delI = 0;
	[self qaLog:[NSString stringWithFormat:@"troll-delete method=%d", _delMethod]];

	switch (_delMethod)
	{
		case 0:  [self deleteBackStep];     break;   // :8553-8561 + :8600-8609
		case 1:  [self deleteForwardSetup]; break;   // :8562-8571 + :8612-8622
		case 2:  [self selectBackStep];     break;   // :8572-8582 + :8625-8637
		default: [self deleteSelectAllStep]; break;  // :8583-8593
	}
}

// Method 0 — backspace the troll text one character at a time.
- (void)deleteBackStep
{
	// :8600-8609 — the draw is rand() % (maxRange - 100), the sleep is the
	// draw alone. The reference checks a buffer id it read before the Sleep;
	// the port checks the live id (the header's note).
	const int ranNum = nppGetRandomNumber(nppMaxRange - 100);
	[self afterMs:ranNum block:^{
		if ([self->_view getCurrentBufferID] != self->_targetBufID)
		{
			[self trollFinished];   // the loop breaks (:8558-8559), the mutex releases
			return;
		}
		[self->_view execute:SCI_DELETEBACK];
		if (++self->_delI < self->_trollText.size())
			[self deleteBackStep];
		else
			[self trollFinished];
	}];
}

// Method 1 — the caret goes to the troll text's start once (:8565), then forward.
- (void)deleteForwardSetup
{
	const sptr_t lenNow = [_view execute:SCI_GETLENGTH];
	[_view execute:SCI_GOTOPOS withW:(uptr_t)(lenNow - (sptr_t)_trollText.size())];
	[self deleteForwardStep];
}

- (void)deleteForwardStep
{
	// :8612-8622 — step one character forward, then backspace it.
	const int ranNum = nppGetRandomNumber(nppMaxRange - 100);
	[self afterMs:ranNum block:^{
		if ([self->_view getCurrentBufferID] != self->_targetBufID)
		{
			[self trollFinished];
			return;
		}
		const sptr_t cur = [self->_view execute:SCI_GETCURRENTPOS];
		[self->_view execute:SCI_GOTOPOS withW:(uptr_t)(cur + 1)];
		[self->_view execute:SCI_DELETEBACK];
		if (++self->_delI < self->_trollText.size())
			[self deleteForwardStep];
		else
			[self trollFinished];
	}];
}

// Method 2 — select backwards one character at a time, then one DELETEBACK
// of the whole selection (:8572-8582 + :8625-8637).
- (void)selectBackStep
{
	// The reference reads the selection before the Sleep and sets it after
	// (:8629-8635); the port keeps that order and closes only the stale
	// buffer-id read (the header's note).
	const int ranNum = nppGetRandomNumber(nppMaxRange - 100);
	const sptr_t startPos = [_view execute:SCI_GETSELECTIONSTART];
	const sptr_t endPos = [_view execute:SCI_GETSELECTIONEND];
	[self afterMs:ranNum + nppIntervalTime[ranNum % nppNbIntervalTime] block:^{
		if ([self->_view getCurrentBufferID] != self->_targetBufID)
		{
			[self selectBackAborted];
			return;
		}
		// SETSELECTION(anchor, --pos) — the reference's pre-decrement (:8635).
		[self->_view execute:SCI_SETSELECTION withW:(uptr_t)endPos withL:(sptr_t)(startPos - 1)];
		if (++self->_delI < self->_trollText.size())
			[self selectBackStep];
		else
			[self selectBackFinal];
	}];
}

- (void)selectBackAborted
{
	// The reference breaks the loop and then runs the final DELETEBACK
	// anyway (:8576-8581) — into whatever document the user switched to. The
	// port skips it; the header's note carries the reason.
	[self trollFinished];
}

- (void)selectBackFinal
{
	// :8579-8581 — the draw, the sleep on the pause table, the one delete.
	const int ranNum = nppGetRandomNumber(nppMaxRange);
	[self afterMs:ranNum + nppPauseTime[ranNum % nppNbPauseTime] block:^{
		if ([self->_view getCurrentBufferID] != self->_targetBufID)
		{
			[self trollFinished];
			return;
		}
		[self->_view execute:SCI_DELETEBACK];
		[self trollFinished];
	}];
}

// Method 3 — select the whole troll text backwards from the caret, then one
// DELETEBACK (:8583-8593).
- (void)deleteSelectAllStep
{
	const sptr_t currentPos = [_view execute:SCI_GETSELECTIONSTART];
	[_view execute:SCI_SETSELECTION withW:(uptr_t)currentPos
	                               withL:(sptr_t)(currentPos - (sptr_t)_trollText.size())];

	// :8587-8589 — the reference answers TRUE here without releasing the
	// mutex, which stalls the player thread forever; the port releases (the
	// header's note).
	if ([_view getCurrentBufferID] != _targetBufID)
	{
		[self trollFinished];
		return;
	}

	const int ranNum = nppGetRandomNumber(nppMaxRange);
	[self afterMs:ranNum + nppPauseTime[ranNum % nppNbPauseTime] block:^{
		if ([self->_view getCurrentBufferID] != self->_targetBufID)
		{
			[self trollFinished];
			return;
		}
		[self->_view execute:SCI_DELETEBACK];
		[self trollFinished];
	}];
}

// The troll is done: the reference's player waits on the mutex (:8449) and
// resumes the iteration it paused; the port resumes once the head-start gate
// (:8446-8447) has run out as well.
- (void)trollFinished
{
	const uint64_t elapsed = nppGhostNowMs() - _trollStartMs;
	if (elapsed < (uint64_t)_trollGateMs)
	{
		[self afterMs:(int)(_trollGateMs - elapsed) block:^{ [self resumeAfterTroll]; }];
	}
	else
		[self resumeAfterTroll];
}

- (void)resumeAfterTroll
{
	// The paused iteration continues with its own draw (:8421 ran before the
	// troll block; :8459-8465 sleeps with it).
	[self scheduleCommit:_pendingRanNum];
}

// ---------------------------------------------------------------------------
// The two exits
// ---------------------------------------------------------------------------
- (void)finish
{
	// The reference's thread answers ERROR_SUCCESS here (:8513/:8596) and
	// ends. The port logs and dumps for the harness, then ends the same way.
	[self qaWriteDocument:@"done"];
	[self qaLog:@"quote-done"];
}

- (void)abortAt:(size_t)atChar
{
	// :8468-8470 — the buffer changed under the player; the typing stops.
	// The QA dump carries the partial document so the harness can prove the
	// stop point instead of guessing at it.
	[self qaWriteDocument:[NSString stringWithFormat:@"aborted-at-%zu", atChar]];
	[self qaLog:[NSString stringWithFormat:@"quote-aborted-at=%zu", atChar]];
}

@end

@implementation NppGhostTyping

+ (void)showQuote:(const QuoteParams &)quote dispatcher:(NppCommandDispatcher *)dispatcher
{
	// Notepad_plus.cpp:8367-8368 — the seed the reference's player thread
	// takes at its head. Same second, same sequence — on both platforms.
	srand(static_cast<unsigned>(time(NULL)));

	NppGhostTypingPlayer *player =
		[[NppGhostTypingPlayer alloc] initWithQuote:quote dispatcher:dispatcher];
	dispatch_async(dispatch_get_main_queue(), ^{ [player start]; });
}

+ (void)showQuoteFromIndex:(int)index dispatcher:(NppCommandDispatcher *)dispatcher
{
	// Notepad_plus.cpp:8669-8674 — the gate, verbatim.
	if (index < 0 || index >= static_cast<int>(nppQuotesCount()))
		return;
	[NppGhostTyping showQuote:*nppQuoteAt(static_cast<size_t>(index)) dispatcher:dispatcher];
}

+ (void)showAllQuotes
{
	// Notepad_plus.cpp:8664-8666 — the reference's body is empty. "Get them
	// all!!!" answers -2 and does nothing visible; the port does nothing
	// visible, which is the reference's behaviour.
}

@end
