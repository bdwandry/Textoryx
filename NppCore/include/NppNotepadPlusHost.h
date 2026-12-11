// NppNotepadPlusHost.h — the callback surface Buffer/FileManager use to
// reach the application layer, replacing the Windows `Notepad_plus*`
// back-pointer (Buffer.cpp FileManager::beNotifiedOfBufferChange →
// Notepad_plus::notifyBufferChanged).
//
// On Windows every Buffer state change funnels through FileManager to the
// Notepad_plus singleton, which updates the tab bar / status bar / title
// (Notepad_plus.cpp). The macOS port (Phase 8) inverts that into this tiny
// abstract host so NppCore stays free of the AppKit shell (which is not
// ported until Phase 11+). The App layer (AppDelegate now, Notepad_plus
// later) installs itself via FileManager::setHost(); until then the pointer
// is null and notifications are dropped (safe no-op — matches the Windows
// pre-init window where _canNotify is false).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>

class Buffer;

// One bit from BufferStatusInfo (Buffer.h) describing what changed.
class NppNotepadPlusHost
{
public:
	virtual ~NppNotepadPlusHost() = default;

	// Windows: Notepad_plus::notifyBufferChanged(Buffer*, int mask).
	// mask is a BufferStatusInfo combination (dirty/language/format/unicode/
	// readonly/status/timestamp/filename/lexing). App updates tab + status.
	virtual void notifyBufferChanged(Buffer* buf, int mask) = 0;

	// Windows: FileManager::checkFilesystemChanges reads the *view* state off
	// Notepad_plus (getCurrentBuffer / viewVisible(otherView()) /
	// getInactiveScintView()->getCurrentBuffer()). The port folds that whole
	// view-resolution into two host queries (documented Tier-3 adaptation —
	// view management is App-side until the shell phases):
	//   getCurrentBuffer()  — buffer on the active editor view.
	//   getInactiveBuffer() — buffer on the 2nd view, or nullptr when the
	//                         split view is not visible (Windows skips the
	//                         check in exactly that case).
	virtual Buffer* getCurrentBuffer() = 0;
	virtual Buffer* getInactiveBuffer() = 0;

	// Windows: NativeLangSpeaker::messageBox(..., MB_YESNO, ...) — the load
	// path's two prompts (huge-file warning, Buffer.cpp:2156). The App
	// implements this with a modal NSAlert and returns the Windows button
	// ids (IDYES = 6 / IDNO = 7). Host is null in headless contexts → the
	// reference's call sites treat "no host" as the safe answer (skip the
	// risky load, never fabricate consent).
	virtual int messageBoxYesNo(const wchar_t* text, const wchar_t* title) = 0;

	// Windows: NativeLangSpeaker::messageBox(..., MB_OK, ...) — the load
	// path's error reports (Scintilla/exception failures, Buffer.cpp:2257/
	// :2272). App shows a modal NSAlert with an OK button.
	virtual void messageBoxOk(const wchar_t* text, const wchar_t* title) = 0;

	// Windows: Buffer.cpp:992-1000 (Phase 58, large-file restriction) — a
	// large file opens while "Deactivate Word Wrap feature" is on: the
	// reference reads _pNotepadPlus->_pEditView->isWrap() and, when wrapped,
	// runs command(IDM_VIEW_WRAP) to switch wrapping off (the command is a
	// toggle, so the wrap-off is conditioned on the live view's state). The
	// App implements both hops; default no-op keeps headless contexts (the
	// Buffer suite) view-free like the other UI seams.
	virtual void deactivateWordWrap() {}

	// ---- Phase 24 (sessions / snapshot mode) ----

	// Windows: Notepad_plus::loadBufferIntoView — newPlaceholderDocument
	// (Buffer.cpp:1985-1989) loads the empty document into the given view
	// before naming it. whichOne is MAIN_VIEW/SUB_VIEW (NppConstants.h).
	virtual void loadBufferIntoView(Buffer* id, int whichOne) = 0;

	// Windows: Notepad_plus::saveCurrentSession (NPPM_INTERNAL_SAVECURRENTSESSION,
	// NppBigSwitch.cpp:992-1003) — backupCurrentBuffer triggers a session.xml
	// rewrite whenever a snapshot backup file is created or deleted
	// (Buffer.cpp:1397-1400).
	virtual void saveCurrentSession() = 0;

	// Windows: Notepad_plus::_pEditView — the snapshot backup thread reads the
	// current buffer's text straight off the ACTIVE view (SCI_GETCHARACTERPOINTER
	// + getCurrentDocLen, Buffer.cpp:1366-1367). Tier-3: the port hands back a
	// UTF-8 copy instead of the live Scintilla pointer.
	virtual std::string currentViewText() = 0;
};
