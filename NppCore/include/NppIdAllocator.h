// NppIdAllocator.h — the plugin id/marker/indicator range allocator (Phase 64).
//
// Windows source: PowerEditor/src/MISC/PluginsManager/IDAllocator.h (Dave
// Brotherstone, 2010) — ported verbatim: the class is pure integer arithmetic,
// nothing Win32 in it. The three instances the manager owns are the plugin
// ranges of resource.h (:469/:478 the dynamic command ids 23000-24999,
// :481/:482 the markers 1-15, :484/:485 the indicators 9-20), served through
// NPPM_ALLOCATECMDID / NPPM_ALLOCATEMARKER / NPPM_ALLOCATEINDICATOR.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

class IDAllocator
{
public:
	IDAllocator(int start, int maximumID) : _start(start), _nextID(start), _maximumID(maximumID) {}

	/// Returns -1 if not enough available
	int allocate(int quantity) {
		int retVal = -1;

		if (_nextID + quantity <= _maximumID && quantity > 0)
		{
			retVal = _nextID;
			_nextID += quantity;
		}

		return retVal;
	}

	bool isInRange(int id) const { return (id >= _start && id < _nextID); }

private:
	int _start = 0;
	int _nextID = 0;
	int _maximumID = 0;
};
