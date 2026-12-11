// NppEditorVarProvider.mm — see NppEditorVarProvider.h. The bodies moved here
// verbatim from NppPrinter.mm's anonymous namespace in Phase 60 (the Run dialog
// and the Run-menu user commands need the same provider); the line references
// are NppBigSwitch.cpp.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#include "NppEditorVarProvider.h"

#import <Cocoa/Cocoa.h>

#include <algorithm>	// std::min (:116)
#include <cstring>
#include <string>

#include "NppEditorView.h"
#include "Buffer.h"

namespace
{
	// The wstring <-> NSString pair (the per-file convention: wchar_t is UTF-32
	// on macOS, so a raw unichar cast would corrupt the value).
	std::wstring NppWFromNSString(NSString *s)
	{
		if (s.length == 0)
			return std::wstring();
		NSData *d = [s dataUsingEncoding:NSUTF32LittleEndianStringEncoding];
		std::wstring out(d.length / sizeof(wchar_t), L'\0');
		std::memcpy(out.data(), d.bytes, d.length);
		return out;
	}
}

namespace npp
{

	// NppBigSwitch.cpp:1235-1242 — CURRENT_LINE / CURRENT_COLUMN return
	// their values through the message return.
	intptr_t NppEditorVarProvider::valueFor(int varId) const
	{
		switch (varId)
		{
			case npp::CURRENT_LINE:   return [_ev getCurrentLineNumber];
			case npp::CURRENT_COLUMN: return [_ev getCurrentColumnNumber];
			default:                  return 0;
		}
	}

	void NppEditorVarProvider::stringFor(int varId, wchar_t *buf, size_t bufLen) const
	{
		switch (varId)
		{
			case npp::FULL_CURRENT_PATH:
			case npp::CURRENT_DIRECTORY:
			case npp::FILE_NAME:
			case npp::NAME_PART:
			case npp::EXT_PART:
			{
				// NppBigSwitch.cpp:1071-1107 — the Path* family on the
				// buffer's full path. Tier-2: the port's paths are '/'
				// paths, so PathRemoveFileSpec/PathFindFileName/
				// PathFindExtension run on '/'.
				wchar_t str[260] = { '\0' };   // the reference's MAX_PATH buffer
				Buffer *pBuf = [_ev getCurrentBuffer];
				if (pBuf != nullptr)
				{
					wcsncpy(str, pBuf->getFullPathName(), 259);
					str[259] = L'\0';
				}
				wchar_t *fileStr = str;
				wchar_t *lastSlash = wcsrchr(str, L'/');
				if (varId == npp::CURRENT_DIRECTORY)
				{
					if (lastSlash) *lastSlash = L'\0';   // PathRemoveFileSpec
				}
				else if (varId == npp::FILE_NAME)
				{
					if (lastSlash) fileStr = lastSlash + 1;   // PathFindFileName
				}
				else if (varId == npp::NAME_PART)
				{
					if (lastSlash) fileStr = lastSlash + 1;
					wchar_t *dot = wcsrchr(fileStr, L'.');
					if (dot) *dot = L'\0';   // PathRemoveExtension
				}
				else if (varId == npp::EXT_PART)
				{
					// PathFindExtension: the dot at the file name, or the
					// terminating empty string.
					const wchar_t *base = lastSlash ? lastSlash + 1 : str;
					const wchar_t *dot = wcsrchr(str, L'.');
					fileStr = (dot && dot >= base) ? const_cast<wchar_t *>(dot)
					                              : const_cast<wchar_t *>(base + wcslen(base));
				}

				// The wParam != 0 gate (:1096-1103): too long answers
				// FALSE and copies nothing.
				if (wcslen(fileStr) >= bufLen)
					return;
				wcscpy(buf, fileStr);
				break;
			}

			case npp::CURRENT_WORD:
			case npp::CURRENT_LINESTR:
			{
				// NppBigSwitch.cpp:1109-1149 — the 2048-wide pair.
				std::wstring value;
				if (varId == npp::CURRENT_WORD)
					value = NppWFromNSString([_ev getSelectedTextToNSString:YES selCharNumber:nil]);
				else
					value = [_ev getLine:static_cast<size_t>([_ev getCurrentLineNumber])];

				if (value.length() >= bufLen)   // the lstrlen < wParam gate
					return;
				// lstrcpyn(pTchar, str, wParam) — truncate to bufLen - 1.
				const size_t n = std::min(value.length(), bufLen - 1);
				wmemcpy(buf, value.c_str(), n);
				buf[n] = L'\0';
				break;
			}

			case npp::NPP_DIRECTORY:
			case npp::NPP_FULL_FILE_PATH:
			{
				// NppBigSwitch.cpp:1210-1233 — GetModuleFileName(NULL) and
				// its PathRemoveFileSpec half. Tier-2: the bundle's
				// executable is the module.
				std::wstring path = NppWFromNSString(NSBundle.mainBundle.executablePath);
				if (varId == npp::NPP_DIRECTORY)
				{
					const wchar_t *slash = wcsrchr(path.c_str(), L'/');
					if (slash)
						path.erase(static_cast<size_t>(slash - path.c_str()));
				}
				if (path.length() >= bufLen)
					return;
				wcscpy(buf, path.c_str());
				break;
			}

			default:
				// GETFILENAMEATCURSOR etc. are not $(...) tokens — the
				// reference's whichVar never answers them here.
				break;
		}
	}

} // namespace npp
