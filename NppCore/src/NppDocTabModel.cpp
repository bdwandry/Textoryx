// NppDocTabModel.cpp — see NppDocTabModel.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#include "NppDocTabModel.h"

#include <algorithm>
#include <cwchar>

static NppDocTabModelChangedFn s_docTabChanged = nullptr;

void nppSetDocTabModelChangedHandler(NppDocTabModelChangedFn fn)
{
	s_docTabChanged = fn;
}

void nppNotifyDocTabChanged(NppDocTabModel *model)
{
	if (s_docTabChanged)
		s_docTabChanged(model);
}

void NppDocTabModel::addBuffer(BufferID buffer)
{
	// DocTabView.cpp:74 — "valid only" / "no duplicates".
	if (buffer == BUFFER_INVALID)
		return;
	if (getIndexByBuffer(buffer) != -1)
		return;

	_buffers.push_back(buffer);

	// Win32 TCM_INSERTITEM selects the first item of an empty control —
	// Notepad++ relies on this after loadBufferIntoView adds the first tab.
	if (_buffers.size() == 1)
		_curSel = 0;

	nppNotifyDocTabChanged(this);
}

void NppDocTabModel::closeBuffer(BufferID buffer)
{
	// DocTabView.cpp:96 — deletItemAt(getIndexByBuffer(...)). Windows casts
	// the -1 ("not found") to size_t and the TCM_DELETEITEM is a no-op;
	// guarded here to the observable behaviour.
	const int indexToClose = getIndexByBuffer(buffer);
	if (indexToClose == -1)
		return;
	deletItemAt(static_cast<size_t>(indexToClose));
}

void NppDocTabModel::deletItemAt(size_t index)
{
	if (index >= _buffers.size())
		return;

	_buffers.erase(_buffers.begin() + static_cast<ptrdiff_t>(index));

	// Win32 tab control auto-selection semantics on TCM_DELETEITEM: the
	// neighbour of the removed selection becomes selected (right neighbour,
	// or left when the last tab was removed); an empty control reports -1.
	if (_buffers.empty())
		_curSel = -1;
	else if (_curSel == static_cast<int>(index))
		_curSel = static_cast<int>(index) < static_cast<int>(_buffers.size())
		            ? static_cast<int>(index)
		            : static_cast<int>(_buffers.size()) - 1;
	else if (_curSel > static_cast<int>(index))
		--_curSel;

	nppNotifyDocTabChanged(this);
}

void NppDocTabModel::setBuffer(size_t index, BufferID id)
{
	// DocTabView.cpp:247 — "if (index >= _nbItem) return;".
	if (index >= _buffers.size())
		return;

	_buffers[index] = id;
	// Windows additionally repaints the tab label here
	// (bufferUpdated(BufferChangeMask)) — the Phase-15 bar reloads on the
	// mutation hook below.
	nppNotifyDocTabChanged(this);
}

int NppDocTabModel::getIndexByBuffer(BufferID id) const
{
	// DocTabView.cpp:154 — linear scan over the tab lParam values.
	const auto it = std::find(_buffers.begin(), _buffers.end(), id);
	return it != _buffers.end()
	           ? static_cast<int>(std::distance(_buffers.begin(), it))
	           : -1;
}

BufferID NppDocTabModel::getBufferByIndex(size_t index) const
{
	// DocTabView.cpp:169 (see header comment on the out-of-range result).
	if (index >= _buffers.size())
		return BUFFER_INVALID;
	return _buffers[index];
}

bool NppDocTabModel::activateBuffer(BufferID buffer)
{
	// DocTabView.cpp:117 — activateAt(getIndexByBuffer(buffer)) if found.
	const int indexToActivate = getIndexByBuffer(buffer);
	if (indexToActivate == -1)
		return false;	//cannot activate

	// TabBar.cpp:144 activateAt — set the tab control's selection.
	_curSel = indexToActivate;
	nppNotifyDocTabChanged(this);
	return true;
}

BufferID NppDocTabModel::activeBuffer() const
{
	// DocTabView.cpp:127.
	const int index = getCurrentTabIndex();
	if (index < 0)
		return BUFFER_INVALID;
	return getBufferByIndex(static_cast<size_t>(index));
}

BufferID NppDocTabModel::findBufferByName(const wchar_t* fullfilename) const
{
	// DocTabView.cpp:131 — case-insensitive full-path scan (_wcsicmp = the
	// NppBaseTypes.h shim for the MSVC CRT helper, same as Buffer.cpp uses).
	for (const BufferID id : _buffers)
	{
		const Buffer* buf = MainFileManager.getBufferByID(id);
		if (buf && _wcsicmp(fullfilename, buf->getFullPathName()) == 0)
			return id;
	}
	return BUFFER_INVALID;
}

bool NppDocTabModel::exchangeTabItemData(int oldTab, int newTab, bool setToActive)
{
	// TabBar.cpp:1893 TabBarPlus::exchangeTabItemData — NOT a swap: the
	// dragged tab's data is written to newTab and every item in between
	// shifts one step toward oldTab (the TCM_GETITEM/SETITEM chain), which
	// only equals a swap for adjacent tabs. A move across the pinned/
	// unpinned boundary is refused (chosenBuf->isPinned() != shiftBuf's ->
	// false, :1911). setToActive selects newTab afterwards.
	if (oldTab < 0 || newTab < 0 ||
		oldTab >= static_cast<int>(_buffers.size()) ||
		newTab >= static_cast<int>(_buffers.size()))
		return false;

	const Buffer* chosenBuf = MainFileManager.getBufferByID(_buffers[static_cast<size_t>(oldTab)]);
	const Buffer* shiftBuf = MainFileManager.getBufferByID(_buffers[static_cast<size_t>(newTab)]);
	if (chosenBuf->isPinned() != shiftBuf->isPinned())
		return false;

	const BufferID dragged = _buffers[static_cast<size_t>(oldTab)];
	if (oldTab > newTab)
	{
		for (int i = oldTab; i > newTab; --i)
			_buffers[static_cast<size_t>(i)] = _buffers[static_cast<size_t>(i - 1)];
	}
	else
	{
		for (int i = oldTab; i < newTab; ++i)
			_buffers[static_cast<size_t>(i)] = _buffers[static_cast<size_t>(i + 1)];
	}
	_buffers[static_cast<size_t>(newTab)] = dragged;

	// Windows additionally tells the plugin layer about the new order
	// (NPPM_INTERNAL_DOCORDERCHANGED, :1935) — plugins land in Phase 47.

	if (setToActive)
		_curSel = newTab;

	nppNotifyDocTabChanged(this);
	return true;
}

void NppDocTabModel::tabToStart(int index)
{
	// TabBarPlus.cpp:486 — bubble the tab left to position 0, stay active.
	if (index < 0 || index >= static_cast<int>(_buffers.size()))
		index = getCurrentTabIndex();

	if (index <= 0)
		return;

	int i = index, j = index - 1;
	for (; j >= 0; --i, --j)
	{
		if (!exchangeTabItemData(i, j, false))
			break;
	}
	setCurrentTabIndex(i);
}

void NppDocTabModel::tabToEnd(int index)
{
	// TabBarPlus.cpp:505 — bubble the tab right to the end, stay active.
	if (index < 0 || index >= static_cast<int>(_buffers.size()))
		index = getCurrentTabIndex();

	if (index >= static_cast<int>(_buffers.size()))
		return;

	int i = index, j = index + 1;
	for (; j < static_cast<int>(_buffers.size()); ++i, ++j)
	{
		if (!exchangeTabItemData(i, j, false))
			break;
	}
	setCurrentTabIndex(i);
}
