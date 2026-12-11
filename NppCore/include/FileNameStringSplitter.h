// FileNameStringSplitter.h — the quoted file-name list splitter
// (MISC/FileNameStringSplitter.h, verbatim). Phase 68.
//
// Notepad++ never passes a file list as a container: it passes it as *one
// string* in which every entry is wrapped in double quotes (`"C:\a.txt"
// "C:\b b.txt" `). winmain.cpp:876-887 builds that string from the command
// line, the second instance sends it verbatim through WM_COPYDATA
// (COPYDATA_FILENAMESW, winmain.cpp:949-952), and Notepad_plus::init receives
// it as `cmdLine` (Notepad_plus_Window.cpp:322-326) and hands it to
// loadCommandlineParams -> this class. The port keeps the same string as the
// payload of its own handoff (NppInstanceHandoff.h), so the same splitter is
// the one that parses it here too — a plugin or a test can hand the identical
// string to either side.
//
// The rules are the reference's, kept exactly:
//   * `"` opens and closes an entry; the closing quote terminates the entry and
//     an empty entry (`if (str[0])`) is not pushed.
//   * ` ` separates entries and is kept inside quotes.
//   * The NUL terminates the scan and pushes the last entry — so an entry that
//     was never quoted is still returned, and a trailing space costs nothing.
//   * The scan buffer is MAX_PATH (260) wide and the loop breaks when it is
//     full, so a path longer than 260 characters is silently cut short and the
//     rest of the string is dropped. Ported verbatim, including the truncation:
//     it is what the reference does, and the same limit is what the reference's
//     own DropFiles/`wchar_t pathDropped[MAX_PATH]` buffers impose (see
//     NppCommandDispatcher's dropFiles port).
// macOS: paths are `/`-separated and a file name may contain a space, which the
// quotes protect exactly as on Windows; a file name containing a `"` cannot be
// expressed in this format — the same limitation the reference has.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>
#include <vector>

#include "NppConstants.h"   // NPP_MAX_PATH (the scan buffer's cap, verbatim 260)

typedef std::vector<std::wstring> stringVector;

class FileNameStringSplitter
{
public:
	FileNameStringSplitter(const wchar_t *fileNameStr)
	{
		wchar_t *pStr = NULL;
		bool isInsideQuotes = false;
		const int filePathLength = NPP_MAX_PATH;

		wchar_t str[filePathLength];
		int i = 0;
		bool fini = false;

		for (pStr = (wchar_t *)fileNameStr ; !fini ; )
		{
			if (i >= filePathLength)
				break;

			switch (*pStr)
			{
				case '"':
				{
					if (isInsideQuotes)
					{
						str[i] = '\0';
						if (str[0])
							_fileNames.push_back(std::wstring(str));
						i = 0;
					}
					isInsideQuotes = !isInsideQuotes;
					pStr++;
					break;
				}

				case ' ':
				{
					if (isInsideQuotes)
					{
						str[i] = *pStr;
						i++;
					}
					else
					{
						str[i] = '\0';
						if (str[0])
							_fileNames.push_back(std::wstring(str));
						i = 0;
					}
					pStr++;
					break;
				}

				case '\0':
				{
					str[i] = *pStr;
					if (str[0])
						_fileNames.push_back(std::wstring(str));
					fini = true;
					break;
				}

				default :
				{
					str[i] = *pStr;
					i++; pStr++;
					break;
				}
			}
		}
	}

	const stringVector& getFileNames() const {
		return _fileNames;
	}

	const wchar_t * getFileName(size_t index) const {
		if (index >= _fileNames.size())
			return NULL;
		return _fileNames[index].c_str();
	}

	int size() const {
		return int(_fileNames.size());
	}

private :
	stringVector _fileNames;
};
