// NppInternalVars.cpp — verbatim port of RunDlg.cpp:99-190 (see the header).
//
// The only substitutions are documented Tier mappings:
//  * lstrcmp -> wcscmp (both case-sensitive code-unit compares);
//  * MAX_PATH -> the 260 literal (NppCommon.h:235 — the port keeps Windows
//    path limits as literals);
//  * ::SendMessage(hWnd, RUNCOMMAND_USER + var, ...) -> the provider seam
//    (the NppBigSwitch.cpp:1071-1240 handlers, implemented by the caller);
//  * StringCchCopyW -> a truncating wide copy (the string it copies is a
//    std::to_wstring of a line/column number, so it never hits the cap).
#include "NppInternalVars.h"

#include <cstring>
#include <string>

namespace npp
{

	namespace
	{
		// RunDlg.h:27-38 — the eleven variable names, verbatim.
		const wchar_t fullCurrentPath[] = L"FULL_CURRENT_PATH";
		const wchar_t currentDirectory[] = L"CURRENT_DIRECTORY";
		const wchar_t onlyFileName[] = L"FILE_NAME";
		const wchar_t fileNamePart[] = L"NAME_PART";
		const wchar_t fileExtPart[] = L"EXT_PART";
		const wchar_t currentWord[] = L"CURRENT_WORD";
		const wchar_t nppDir[] = L"NPP_DIRECTORY";
		const wchar_t nppFullFilePath[] = L"NPP_FULL_FILE_PATH";
		const wchar_t currentLine[] = L"CURRENT_LINE";
		const wchar_t currentColumn[] = L"CURRENT_COLUMN";
		const wchar_t currentLineStr[] = L"CURRENT_LINESTR";

		// The reference's MAX_PATH (Windows 260).
		constexpr size_t MAX_PATH = 260;
	}

	int whichVar(const wchar_t *str)
	{
		if (!wcscmp(fullCurrentPath, str))
			return FULL_CURRENT_PATH;
		else if (!wcscmp(currentDirectory, str))
			return CURRENT_DIRECTORY;
		else if (!wcscmp(onlyFileName, str))
			return FILE_NAME;
		else if (!wcscmp(fileNamePart, str))
			return NAME_PART;
		else if (!wcscmp(fileExtPart, str))
			return EXT_PART;
		else if (!wcscmp(currentWord, str))
			return CURRENT_WORD;
		else if (!wcscmp(nppDir, str))
			return NPP_DIRECTORY;
		else if (!wcscmp(nppFullFilePath, str))
			return NPP_FULL_FILE_PATH;
		else if (!wcscmp(currentLine, str))
			return CURRENT_LINE;
		else if (!wcscmp(currentColumn, str))
			return CURRENT_COLUMN;
		else if (!wcscmp(currentLineStr, str))
			return CURRENT_LINESTR;

		return VAR_NOT_RECOGNIZED;
	}

	void expandNppEnvironmentStrs(const wchar_t *strSrc, wchar_t *stringDest,
	                              size_t strDestLen, const NppVarProvider &provider)
	{
		size_t j = 0;
		for (int i = 0, len = static_cast<int>(wcslen(strSrc)); i < len; ++i)
		{
			int iBegin = -1;
			int iEnd = -1;
			if ((strSrc[i] == '$') && (strSrc[i+1] == '('))
			{
				iBegin = i += 2;
				for (size_t len2 = std::wcslen(strSrc); static_cast<size_t>(i) < len2 ; ++i)
				{
					if (strSrc[i] == ')')
					{
						iEnd = i - 1;
						break;
					}
				}
			}

			if (iBegin != -1)
			{
				if (iEnd != -1)
				{
					wchar_t str[MAX_PATH] = { '\0' };
					int m = 0;
					for (int k = iBegin  ; m < static_cast<int>(MAX_PATH) -1 && k <= iEnd ; ++k)
						str[m++] = strSrc[k];
					str[m] = '\0';

					int internalVar = whichVar(str);
					if (internalVar == VAR_NOT_RECOGNIZED)
					{
						i = iBegin - 2;
						if (j < (strDestLen-1))
							stringDest[j++] = strSrc[i];
						else
							break;
					}
					else
					{
						wchar_t expandedStr[CURRENTWORD_MAXLENGTH] = { '\0' };
						if (internalVar == CURRENT_LINE || internalVar == CURRENT_COLUMN)
						{
							size_t lineNumber = static_cast<size_t>(provider.valueFor(internalVar));
							std::wstring lineNumStr = std::to_wstring(lineNumber);
							// StringCchCopyW(expandedStr, CURRENTWORD_MAXLENGTH, ...)
							wcsncpy(expandedStr, lineNumStr.c_str(), CURRENTWORD_MAXLENGTH - 1);
							expandedStr[CURRENTWORD_MAXLENGTH - 1] = L'\0';
						}
						else
							provider.stringFor(internalVar, expandedStr, CURRENTWORD_MAXLENGTH);

						for (size_t p = 0, len3 = std::wcslen(expandedStr); p < len3; ++p)
						{
							if (j < (strDestLen-1))
								stringDest[j++] = expandedStr[p];
							else
								break;
						}
					}
				}
				else
				{
					i = iBegin - 2;
					if (j < (strDestLen-1))
						stringDest[j++] = strSrc[i];
					else
						break;
				}
			}
			else
				if (j < (strDestLen-1))
					stringDest[j++] = strSrc[i];
				else
					break;
		}
		stringDest[j] = '\0';
	}

} // namespace npp
