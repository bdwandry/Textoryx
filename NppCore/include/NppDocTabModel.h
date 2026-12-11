// NppDocTabModel.h — the UI-free buffer-membership model of a view's tab
// bar: the macOS port of the data half of DocTabView + TabBar/TabBarPlus
// (PowerEditor/src/ScintillaComponent/DocTabView.cpp,
//  WinControls/TabBar/TabBar.cpp).
//
// Windows stores each view's tab membership *inside the Win32 tab control*
// (each TCITEM's lParam holds the BufferID; the current selection is
// TCM_GETCURSEL). macOS has no Win32 tab control, so the membership list and
// the current index live in this model instead; the tab-bar UI ported in
// Phase 15 renders this model (like DocTabView renders its tab control).
// Every method below is 1:1 with the Windows member function named in its
// comment — same signatures, same edge-case behaviour (duplicates ignored,
// invalid ids ignored, out-of-range reads return BUFFER_INVALID).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <cstddef>
#include <vector>

#include "Buffer.h" // BufferID / BUFFER_INVALID

// App-side mutation hook (Phase 15 tab bar UI): Windows repaints/resizes the
// tab control synchronously inside every TCM_* call; the owner-drawn macOS
// bar needs the equivalent signal to reload. The app installs the handler
// once (it must stay valid for the process lifetime); every mutation below —
// including setCurrentTabIndex — fires it.
class NppDocTabModel;
typedef void (*NppDocTabModelChangedFn)(NppDocTabModel *model);
void nppSetDocTabModelChangedHandler(NppDocTabModelChangedFn fn);
void nppNotifyDocTabChanged(NppDocTabModel *model);

class NppDocTabModel
{
public:
	// TabBar.h — item count (Windows _nbItem counter).
	size_t nbItem() const { return _buffers.size(); }

	// DocTabView.cpp:74 addBuffer — BUFFER_INVALID ignored; duplicates
	// ignored ("no duplicates"). Windows appends at _nbItem (tab 0 of an
	// empty control becomes the TabCtrl's auto-selection; see _curSel).
	void addBuffer(BufferID buffer);

	// DocTabView.cpp:96 closeBuffer — remove by id (no-op when absent).
	void closeBuffer(BufferID buffer);

	// TabBar.cpp:160 deletItemAt — remove at index; mirrors the Win32 tab
	// control's auto-selection when the current tab is removed (next tab,
	// or previous when the last one goes).
	void deletItemAt(size_t index);

	// DocTabView.cpp:247 setBuffer — replace the id at index (guarded,
	// "if (index >= _nbItem) return;").
	void setBuffer(size_t index, BufferID id);

	// DocTabView.cpp:154 getIndexByBuffer — linear scan, -1 when absent.
	int getIndexByBuffer(BufferID id) const;

	// DocTabView.cpp:169 getBufferByIndex — BUFFER_INVALID when out of
	// range (Windows reads whatever the failed TCM_GETITEM leaves in the
	// TCITEM — a null lParam — so nullptr/BUFFER_INVALID is the observable
	// result there too).
	BufferID getBufferByIndex(size_t index) const;

	// DocTabView.cpp:117 activateBuffer — true and selects the tab when
	// the buffer is present; false otherwise ("cannot activate").
	bool activateBuffer(BufferID buffer);

	// DocTabView.cpp:127 activeBuffer — buffer of the current tab.
	BufferID activeBuffer() const;

	// DocTabView.cpp:131 findBufferByName — case-insensitive full-path
	// match across the tabs (uses FileManager, like Windows).
	BufferID findBufferByName(const wchar_t* fullfilename) const;

	// TabBar.h:60 getCurrentTabIndex / setActiveTab — the current tab
	// (-1 = none, the Windows TabCtrl value for an empty control).
	int getCurrentTabIndex() const { return _curSel; }
	void setCurrentTabIndex(int index) { _curSel = index; nppNotifyDocTabChanged(this); }

	// TabBar.cpp:1893 exchangeTabItemData — move the tab at `oldTab` to
	// `newTab` (the items in between shift one step toward oldTab, exactly
	// like the Windows TCM_GETITEM/SETITEM chain), refusing the move across
	// the pinned/unpinned boundary (chosenBuf->isPinned() != shiftBuf's ->
	// false); optionally make `newTab` the active tab (setToActive).
	bool exchangeTabItemData(int oldTab, int newTab, bool setToActive = true);

	// TabBarPlus.cpp:486 tabToStart — move the tab at `index` (-1 = the
	// current one) all the way to position 0, keeping it active.
	void tabToStart(int index = -1);

	// TabBarPlus.cpp:505 tabToEnd — same, to the end of the list.
	void tabToEnd(int index = -1);

private:
	std::vector<BufferID> _buffers; // tab order (== Windows TCITEM lParam order)
	int _curSel = -1;               // TabCtrl TCM_GETCURSEL equivalent (-1 = none)
};
