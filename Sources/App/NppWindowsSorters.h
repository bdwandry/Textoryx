// NppWindowsSorters.h — the WindowsDlg sort comparators
// (WinControls/WindowsDlg/WindowsDlg.cpp:92-247), shared by the two users
// of the "Sort By" order: NppWindowsDialog (the document-list dialog's
// header clicks, doColumnSort/sort) and NppCommandDispatcher's windowSortBy:
// (the Window-menu Sort commands, which run the dialog's sort() + doSort()
// pair headlessly — NppCommands.cpp:4132-4214).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <algorithm>	// std::swap
#include <cwctype>		// iswdigit/iswupper/iswascii/towlower

#include "NppDocTabModel.h"		// NppDocTabModel, Buffer, MainFileManager
#include "NppAppDefaults.h"		// nppGetLangFromID, Lang
#include "NppFileStatus.h"		// NppFileTime

// WindowsDlg.cpp:92 NumericStringEquivalence — natural-order comparison
// (digit runs compared numerically, ASCII uppercase folded); verbatim.
struct NppNumericStringEquivalence
{
	int operator()(const wchar_t* s1, const wchar_t* s2) const
	{
		return numstrcmp(s1, s2);
	}

	static inline int numstrcmp_get(const wchar_t **str, int *length)
	{
		const wchar_t *p = *str;
		int value = 0;
		for (*length = 0; std::iswdigit(*p); ++(*length))
			value = value * 10 + *p++ - L'0';
		*str = p;
		return (value);
	}

	static int numstrcmp(const wchar_t *str1, const wchar_t *str2)
	{
		wchar_t *p1 = nullptr, *p2 = nullptr;
		int c1 = 0, c2 = 0, lcmp = 0;
		for (;;)
		{
			if (*str1 == 0 || *str2 == 0)
			{
				if (*str1 != *str2)
					lcmp = *str1 - *str2;
				break;
			}

			if (std::iswdigit(*str1) && std::iswdigit(*str2))
			{
				lcmp = static_cast<int>(std::wcstol(str1, &p1, 10) - std::wcstol(str2, &p2, 10));
				if (lcmp == 0)
					lcmp = static_cast<int>((p2 - str2) - (p1 - str1));
				if (lcmp != 0)
					break;
				// Windows: `str1 = p1, str2 = p2;` — split to keep the
				// build warning-free (-Wcomma rejects the comma operator).
				str1 = p1;
				str2 = p2;
			}
			else
			{
				if (::iswascii(*str1) && std::iswupper(*str1))
					c1 = static_cast<int>(towlower(*str1));
				else
					c1 = *str1;
				if (::iswascii(*str2) && std::iswupper(*str2))
					c2 = static_cast<int>(towlower(*str2));
				else
					c2 = *str2;
				lcmp = (c1 - c2);
				if (lcmp != 0)
					break;
				// Windows: `++str1, ++str2;` — split (see above).
				++str1;
				++str2;
			}
		}
		return ( lcmp < 0 ) ? -1 : (lcmp > 0 ? 1 : 0);
	}
};

// WindowsDlg.cpp:151 BufferEquivalent — the "Sort By" comparator over tab
// indices: 0 name, 1 full path, 2 language type, 3 content length, 4 modified
// time; each column falls back to the full-path comparison when equivalent.
// The language column reads nppGetLangFromID (the Windows table lookup); the
// Phase-35 stub returns nullptr == the Windows "no entry" state, so the
// column currently sorts by path (documented). The FILETIME to_u64 helper is
// a no-op here: NppFileTime already stores the 100-ns tick count.
struct NppBufferEquivalent
{
	NppNumericStringEquivalence _strequiv{};
	NppDocTabModel *_pTab = nullptr;
	int _iColumn = 0;
	bool _reverse = false;
	NppBufferEquivalent(NppDocTabModel *pTab, int iColumn, bool reverse)
		: _pTab(pTab), _iColumn(iColumn), _reverse(reverse)
	{}

	bool operator()(int i1, int i2) const
	{
		if (i1 == i2) return false; // equivalence test not equality
		if (_reverse) std::swap(i1, i2);
		return compare(i1, i2);
	}

	static inline unsigned long long to_u64(const NppFileTime& ft)
	{
		return static_cast<unsigned long long>(ft._100nsSince1601); // 100-ns ticks since 1601 UTC
	}

	bool compare(int i1, int i2) const
	{
		if (_iColumn >= 0 && _iColumn <= 4)
		{
			BufferID bid1 = _pTab->getBufferByIndex(static_cast<size_t>(i1));
			BufferID bid2 = _pTab->getBufferByIndex(static_cast<size_t>(i2));
			Buffer * b1 = MainFileManager.getBufferByID(bid1);
			Buffer * b2 = MainFileManager.getBufferByID(bid2);

			if (_iColumn == 0)
			{
				const wchar_t *s1 = b1->getFileName();
				const wchar_t *s2 = b2->getFileName();
				int result = _strequiv(s1, s2);

				if (result != 0) // default to filepath sorting when equivalent
					return result < 0;
			}
			else if (_iColumn == 2)
			{
				const wchar_t *s1;
				const wchar_t *s2;
				Lang *lang1 = nppGetLangFromID(b1->getLangType());

				if (lang1)
					s1 = lang1->getLangName();
				else
					s1 = L"";

				Lang *lang2 = nppGetLangFromID(b2->getLangType());
				if (lang2)
					s2 = lang2->getLangName();
				else
					s2 = L"";

				int result = _strequiv(s1, s2);

				if (result != 0) // default to filepath sorting when equivalent
					return result < 0;
			}
			else if (_iColumn == 3)
			{
				auto t1 = b1->docLength();
				auto t2 = b2->docLength();

				if (t1 != t2) // default to filepath sorting when equivalent
					return (t1 < t2);
			}
			else if (_iColumn == 4)
			{
				const auto v1 = to_u64(b1->getLastModifiedTimestamp());
				const auto v2 = to_u64(b2->getLastModifiedTimestamp());

				if (v1 != v2)
					return (v1 < v2);
			}

			// _iColumn == 1
			const wchar_t *s1 = b1->getFullPathName();
			const wchar_t *s2 = b2->getFullPathName();
			return _strequiv(s1, s2) < 0;	//we can compare the full path to sort on directory, since after sorting directories sorting files is the second thing to do (if directories are the same that is)
		}
		return false;
	}
};
