// Buffer.cpp — Buffer data model + FileManager basics, ported from
// PowerEditor/src/ScintillaComponent/Buffer.cpp (Windows reference, GPL-3.0).
//
// Scope (Phase 8): every Buffer:: member whose body is portable logic is
// copied here 1:1, with these documented substitutions:
//   • getFileAttributesExWithTimeout/GetFileAttributesEx -> nppGetFileAttributesEx
//     (NppFileStatus.h; the Windows worker-thread/timeout wrapper only exists
//     because Win32 network-drive access can hang — POSIX stat cannot).
//   • CompareFileTime -> nppCompareFileTime (same -1/0/1 contract).
//   • PathFindFileName / PathFindExtension / PathIsNetworkPath /
//     PathCompactPathEx / pathAppend / trim / writeLog / wstring2string ->
//     NppCommon.h counterparts.
//   • NppParameters::getInstance() reads -> nppAppDefaults() seam
//     (NppAppDefaults.h; Phases 21/35/43/58 feed the real values).
//   • The WoW64 fs-redirection retry block (#ifndef __WIN64) is dropped —
//     32-bit-Windows-only mechanism, no macOS equivalent needed.
//   • Network-issue logging messages keep their structure but report the
//     POSIX stat result instead of worker-thread/Win32-error details.
//   • setHideLineChanged() is declared only (forwards to view callbacks that
//     land with the fold/hide-lines phases 30+).
// FileManager: init/dtor/beNotifiedOfBufferChange/docLength/removeHotSpot/
// getNbDirtyBuffers/getBufferIndexByID/getBufferByIndex are implemented; the
// buffer-set & load/save machinery (createBuffer, loadFile, saveBuffer,
// backup*, checkFilesystemChanges, ...) arrives with Phases 9 + 19-24.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0)
#include "Buffer.h"

#include <algorithm>
#include <cassert>
#include <climits>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <cwchar>
#include <mutex>
#include <stdexcept>
#include <string>
#include <unistd.h>	// ::unlink (saveBuffer backup-file delete, Phase 20)
#include <vector>

#include "NppAppDefaults.h"
#include "NppCommon.h"
#include "NppConstants.h"
#include "NppFileStatus.h"
#include "FileInterface.h" // POSIX_IO_File (FileManager::createEmptyFile)
// Phase 19 (load pipeline):
#include "EncodingMapper.h"       // FileManager::detectCodepage, getHtmlXmlEncoding
#include "NppLangNames.h"         // nppLangNameInfoArray (loadFileData lexer install)
#include "Parameters.h"           // Phase 24 — NppParameters session flags (newPlaceholderDocument)
#include "Utf8.h"                 // Utf8::characterStart/isValid (in WcharMbcsConvertor too)
#include "WcharMbcsConvertor.h"   // codepage -> UTF-8 ingest conversion
#include "uchardet.h"             // Vendor/uchardet C API (detectCodepage)
#include <sys/stat.h>             // ::mkdir (snapshot backup dir), chmod (backup write gate)

static constexpr int CR = 0x0D;
static constexpr int LF = 0x0A;

// Buffer.cpp:62 — the load/save block size (128 KiB + 4), verbatim.
static constexpr int blockSize = 128 * 1024 + 4;

namespace
{
	// macOS system codepage seams (Tier-3, documented — docs/PLATFORM_MAPPING.md):
	// Windows has a machine-wide ANSI codepage (GetACP) + per-user UTF-8 opt-in
	// ("Use Unicode UTF-8 for worldwide language support"); macOS text files are
	// UTF-8 by definition, so both seams return 65001 and the reference's
	// isCurrentSystemCodepageUTF8() branch is always the live one.
	constexpr int nppCurrentSystemCodepage() { return 65001; }
	constexpr int nppDefaultCodepage() { return 65001; }
	// (nppIsCurrentSystemCodepageUTF8() already lives in NppAppDefaults.h:209.)

	// WinBase.h CP_ACP (0) — used by the reference's getHtmlXmlEncoding
	// (`enc == CP_ACP ? -1 : enc`); the vendored Scintilla headers do not
	// carry Win32 constants.
	constexpr int CP_ACP = 0;
} // anonymous

long Buffer::_recentTagCtr = 0;

// Invalid characters for a file name
// Refer: https://docs.microsoft.com/en-us/windows/desktop/FileIO/naming-a-file
// Including 'tab' and 'return/new line' characters
// (macOS: only '/' is truly illegal in HFS+/APFS names and ':' is Finder's
// legacy separator; the list is kept verbatim because it sanitizes the TAB
// DISPLAY label, not the on-disk name — Windows behaviour is the contract.)
const wchar_t* fileNameInvalidChars = L"\\/:*?\"<>|\t\r\n";

namespace // anonymous
{
	// [[maybe_unused]] until Phase 19-24 (FileManager::loadFileData is the only
	// Windows call site) — keeps the -Wunused-function build clean meanwhile.
	[[maybe_unused]] static EolType getEOLFormatForm(const char* const data, size_t length, EolType defvalue = EolType::osdefault)
	{
		assert(length == 0 || (data != nullptr && "invalid buffer for getEOLFormatForm()"));

		for (size_t i = 0; i != length; ++i)
		{
			if (data[i] == CR)
			{
				if (i + 1 < length && data[i + 1] == LF)
					return EolType::windows;

				return EolType::macos;
			}

			if (data[i] == LF)
				return EolType::unix;
		}

		return defvalue; // fallback unknown
	}
} // anonymous namespace

using namespace std;

Buffer::Buffer(FileManager * pManager, BufferID id, Document doc, DocFileStatus type, const wchar_t *fileName, bool isLargeFile)
	// type must be either DOC_REGULAR or DOC_UNNAMED
	: _pManager(pManager) , _id(id), _doc(doc), _lang(L_TEXT), _isLargeFile(isLargeFile)
{
	NppAppDefaults& nppParamInst = nppAppDefaults(); // NppParameters::getInstance() seam
	const NewDocDefaultSettings& ndds = nppParamInst._newDoc; // getNppGUI().getNewDocDefaultSettings()

	_eolFormat = ndds._format;
	_unicodeMode = ndds._unicodeMode;
	_encoding = ndds._codepage;
	if (_encoding != -1)
		_unicodeMode = uniUTF8_NoBOM;

	_currentStatus = type;

	if (nppParamInst._isFullReadOnly || nppParamInst._isFullReadOnlySavingForbidden)
		_isUserReadOnly = true; // preset for the FileManager loadFile(), newEmptyDocument() and bufferFromDocument() funcs

	setFileName(fileName);
	updateTimeStamp();
	checkFileState();

	// reset after initialization
	_canNotify = true;

	if (nppParamInst._isRTL && nppParamInst._isEditZoneRTL) // getNativeLangSpeaker()->isRTL()/isEditZoneRTL()
		_isRTL = true;
}


void Buffer::doNotify(int mask)
{
	if (_canNotify)
	{
		assert(_pManager != nullptr);
		_pManager->beNotifiedOfBufferChange(this, mask);
	}
}


void Buffer::setDirty(bool dirty)
{
	_isDirty = dirty;
	doNotify(BufferChangeDirty);
}


void Buffer::setEncoding(int encoding)
{
	_encoding = encoding;
	doNotify(BufferChangeUnicode | BufferChangeDirty);
}


void Buffer::setUnicodeMode(UniMode mode)
{
	_unicodeMode = mode;
	doNotify(BufferChangeUnicode | BufferChangeDirty);
}


void Buffer::setLangType(LangType lang, const wchar_t* userLangName)
{
	auto langVal = static_cast<int>(lang);
	if (langVal < L_TEXT)
		return;

	if (lang == _lang && lang != L_USER)
		return;

	_lang = lang;
	if (_lang == L_USER)
		_userLangExt = userLangName;
	else if (_lang == L_ASCII)
		_encoding = NPP_CP_DOS_437;

	_needLexer = true;	//change of lang means lexern needs updating
	doNotify(BufferChangeLanguage | BufferChangeLexing);
}


void Buffer::updateTimeStamp()
{
	NppFileTime timeStampLive {};

	NppFileAttributeData attributes{};
	attributes.dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
	bool bGetFileAttributesExSucceeded = nppGetFileAttributesEx(_fullPathName.c_str(), attributes);
	if (bGetFileAttributesExSucceeded && (attributes.dwFileAttributes != NPP_INVALID_FILE_ATTRIBUTES) && !(attributes.dwFileAttributes & NPP_FILE_ATTRIBUTE_DIRECTORY))
	{
		timeStampLive = attributes.ftLastWriteTime;
	}
	else
	{
		if (_currentStatus != DOC_UNNAMED)
		{
			NppAppDefaults& nppParam = nppAppDefaults();
			if (nppParam._logNetworkDriveIssue) // doNppLogNetworkDriveIssue()
			{
				wstring issueFn = nppLogNetworkDriveIssue;
				issueFn += L".log";
				wstring nppIssueLog = nppParam._userPath; // getUserPath()
				pathAppend(nppIssueLog, issueFn);
				// Windows message reports the worker-thread timeout machinery;
				// the POSIX stat port reports the attribute result instead
				// (documented adaptation — logging branch, inert by default).
				std::string msg = wstring2string(_fullPathName);
				msg += "  in Buffer::updateTimeStamp(), nppGetFileAttributesEx returned ";
				msg += bGetFileAttributesExSucceeded ? "TRUE" : "FALSE";
				if (attributes.dwFileAttributes == NPP_INVALID_FILE_ATTRIBUTES)
					msg += ", dwFileAttributes == NPP_INVALID_FILE_ATTRIBUTES !";
				else
					msg += ", dwFileAttributes has the NPP_FILE_ATTRIBUTE_DIRECTORY flag set!";
				writeLog(nppIssueLog.c_str(), msg.c_str());
			}
		}

		// if getting timestamp operation fails, no timestamp to compare then no need to continue
		return;
	}

	int res = nppCompareFileTime(_timeStamp, timeStampLive); // CompareFileTime

	if (res == -1 || res == 1)
	// (res == -1) => timeStampLive is later, it means the file has been modified outside of Notepad++ - usual case
	//
	// (res == 1) => timeStampLive (get directly from the file on disk) is earlier than buffer's timestamp - unusual case
	//               It can happen when user copies a backup of editing file somewhere-else firstly, then modifies the editing file in Notepad++ and saves it.
	//               Now user copies the backup back to erase the modified editing file outside Notepad++ (via Finder).
	{
		NppAppDefaults& nppParam = nppAppDefaults();
		if (nppParam._logNetworkDriveIssue)
		{
			char buf[1024]{};
			if (res == 1)
			{
				// FILETIME low/high pairs -> single 64-bit tick counts (format adaptation)
				snprintf(buf, _countof(buf) - 1, "  in updateTimeStamp(): timeStampLive (%llu) < _timeStamp (%llu)",
					static_cast<unsigned long long>(timeStampLive._100nsSince1601),
					static_cast<unsigned long long>(_timeStamp._100nsSince1601));
			}
			else
			{
				// usual case, uncomment if needed to log too
				//snprintf(buf, _countof(buf) - 1, "  in updateTimeStamp(): timeStampLive (%llu) > _timeStamp (%llu)", ...);
			}

			if (buf[0] != '\0')
			{
				wstring issueFn = nppLogNetworkDriveIssue;
				issueFn += L".log";
				wstring nppIssueLog = nppParam._userPath;
				pathAppend(nppIssueLog, issueFn);
				std::string msg = wstring2string(_fullPathName);
				msg += buf;
				writeLog(nppIssueLog.c_str(), msg.c_str());
			}
		}

		_timeStamp = timeStampLive;
		doNotify(BufferChangeTimestamp);
	}
	// else (res == 0) => nothing to change
}


// Set full path file name in buffer object,
// and determine its language by its extension.
void Buffer::setFileName(const wchar_t *fn)
{
	NppAppDefaults& nppParamInst = nppAppDefaults();
	if (_fullPathName == fn)
	{
		updateTimeStamp();
		doNotify(BufferChangeTimestamp);
		return;
	}

	_fullPathName = fn;
	_fileName = nppPathFindFileName(_fullPathName); // shlwapi PathFindFileName

	const UINT tabCompactLabelLen = nppParamInst._tabCompactLabelLen; // getNbTabCompactLabelLen()
	if ((tabCompactLabelLen == 0) || (static_cast<UINT>(wcslen(_fileName)) <= tabCompactLabelLen))
	{
		_compactFileName = _fileName;
	}
	else
	{
		// Windows: resize(len+1) buffer + PathCompactPathExW writes in place;
		// port returns the compacted string (same cchMax contract, NppCommon.h)
		if (!nppPathCompactPathEx(_compactFileName, _fileName, tabCompactLabelLen + 1))
		{
			// compacting failed, use the original instead
			_compactFileName = _fileName;
		}
	}

	_isFromNetwork = nppPathIsNetworkPath(fn); // documented Tier-3: always false on macOS

	// for _lang
	LangType determinedLang = L_TEXT;
	const wchar_t *ext = nppPathFindExtension(_fullPathName); // shlwapi PathFindExtension
	if (*ext == '.') // extension found
	{
		ext += 1;

		// Define User Lang firstly
		const wchar_t* langName = nppUserDefinedLangNameFromExt(ext, _fileName); // getUserDefinedLangNameFromExt
		if (langName)
		{
			determinedLang = L_USER;
			_userLangExt = langName;
		}
		else // if it's not user lang, then check if it's supported lang
		{
			_userLangExt.clear();
			determinedLang = nppLangFromExt(ext); // getLangFromExt
		}
	}

	if (determinedLang == L_TEXT)	// language can probably be refined
	{
		if ((_wcsicmp(_fileName, L"makefile") == 0) || (_wcsicmp(_fileName, L"GNUmakefile") == 0))
			determinedLang = L_MAKEFILE;
		else if (_wcsicmp(_fileName, L"CmakeLists.txt") == 0)
			determinedLang = L_CMAKE;
		else if ((_wcsicmp(_fileName, L"SConstruct") == 0) || (_wcsicmp(_fileName, L"SConscript") == 0) || (_wcsicmp(_fileName, L"wscript") == 0))
			determinedLang = L_PYTHON;
		else if ((_wcsicmp(_fileName, L"Rakefile") == 0) || (_wcsicmp(_fileName, L"Vagrantfile") == 0))
			determinedLang = L_RUBY;
		else if ((_wcsicmp(_fileName, L"crontab") == 0) || (_wcsicmp(_fileName, L"PKGBUILD") == 0) || (_wcsicmp(_fileName, L"APKBUILD") == 0))
			determinedLang = L_BASH;
	}

	updateTimeStamp();

	BufferStatusInfo lang2Change = BufferChangeNone;
	if (!_hasLangBeenSetFromMenu && (determinedLang != _lang || _lang == L_USER))
	{
		if (_isLargeFile)
		{
			_lang = L_TEXT;
		}
		else
		{
			_lang = determinedLang;
			lang2Change = BufferChangeLanguage;
		}
	}

	doNotify(BufferChangeFilename | BufferChangeTimestamp | lang2Change);
}

void Buffer::normalizeTabName(wstring& tabName)
{
	if (!tabName.empty())
	{
		// remove leading/trailing spaces
		trim(tabName);

		// remove invalid characters
		wstring tempStr;
		for (wchar_t ch : tabName)
		{
			bool isInvalid = false;
			for (const wchar_t* p = fileNameInvalidChars; *p != L'\0'; ++p)
			{
				if (ch == *p)
				{
					isInvalid = true;
					break;
				}
			}

			if (!isInvalid)
				tempStr += ch;
		}
		tabName = tempStr;

		// restrict length
		if (tabName.length() >= langNameLenMax - 1)
		{
			tempStr = tabName.substr(0, langNameLenMax - 1);
			tabName = tempStr;
		}

		// remove leading/trailing spaces again
		trim(tabName);
	}
}

void Buffer::refreshCompactFileName()
{
	if (!_fileName)
	{
		_compactFileName = L"";
	}
	else
	{
		const UINT tabCompactLabelLen = nppAppDefaults()._tabCompactLabelLen;
		if ((tabCompactLabelLen == 0) || (static_cast<UINT>(wcslen(_fileName)) <= tabCompactLabelLen))
		{
			_compactFileName = _fileName;
		}
		else
		{
			if (!nppPathCompactPathEx(_compactFileName, _fileName, tabCompactLabelLen + 1))
			{
				// compacting failed, use the original instead
				_compactFileName = _fileName;
			}
		}
	}

	doNotify(BufferChangeFilename);
}

bool Buffer::checkFileState() // returns true if the status has been changed (it can change into DOC_REGULAR too). false otherwise
{
	// 1. Unsaved document cannot change by environment
	// 2. Monitoring is sent by the file-monitor (FSEvents port, Phase 22;
	//    Windows: NPPM_INTERNAL_RELOADSCROLLTOEND)
	// So no need to check file status for both the above cases
	if (_currentStatus == DOC_UNNAMED || isMonitoringOn())
		return false;

	NppAppDefaults& nppParam = nppAppDefaults();

	NppFileAttributeData attributes{};
	attributes.dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
	bool bGetFileAttributesExSucceeded = nppGetFileAttributesEx(_fullPathName.c_str(), attributes);
	bool fileExists = (bGetFileAttributesExSucceeded && (attributes.dwFileAttributes != NPP_INVALID_FILE_ATTRIBUTES) && !(attributes.dwFileAttributes & NPP_FILE_ATTRIBUTE_DIRECTORY));

	// Windows 32-bit-only WoW64 fs-redirection retry (#ifndef _WIN64) dropped:
	// no WoW64 on macOS (documented Tier-3 removal).

	if (!fileExists && nppParam._logNetworkDriveIssue)
	{
		wstring issueFn = nppLogNetworkDriveIssue;
		issueFn += L".log";
		wstring nppIssueLog = nppParam._userPath;
		pathAppend(nppIssueLog, issueFn);
		// Worker-thread/Win32-error wording replaced by the stat result
		// (documented adaptation — logging branch, inert by default).
		std::string msg = wstring2string(_fullPathName);
		msg += "  in Buffer::checkFileState(), nppGetFileAttributesEx returned ";
		msg += bGetFileAttributesExSucceeded ? "TRUE" : "FALSE";
		if (attributes.dwFileAttributes == NPP_INVALID_FILE_ATTRIBUTES)
			msg += ", dwFileAttributes == NPP_INVALID_FILE_ATTRIBUTES !";
		else
			msg += ", dwFileAttributes has the NPP_FILE_ATTRIBUTE_DIRECTORY flag set!";
		writeLog(nppIssueLog.c_str(), msg.c_str());
	}

	bool isOK = false;
	if (_currentStatus == DOC_INACCESSIBLE && !fileExists)	//document is absent on its first load - we set readonly and not dirty, and make it be as document which has been deleted
	{
		_currentStatus = DOC_DELETED;//DOC_INACCESSIBLE;
		_isInaccessible = true;
		_isFileReadOnly = true;
		_isDirty = false;
		_timeStamp = {};
		doNotify(BufferChangeStatus | BufferChangeReadonly | BufferChangeTimestamp);
		isOK = true;
	}
	else if (_currentStatus != DOC_DELETED && !fileExists)	//document has been deleted
	{
		_currentStatus = DOC_DELETED;
		int mask = BufferChangeStatus | BufferChangeTimestamp;
		if (_isFileReadOnly)	//readonly status only actually changes if it was readonly before
		{
			_isFileReadOnly = false;
			mask |= BufferChangeReadonly;
		}
		_isDirty = true;	//dirty since no match with filesystem
		_timeStamp = {};
		doNotify(mask);
		isOK = true;
	}
	else if (_currentStatus == DOC_DELETED && fileExists) //document has returned from its grave
	{
		// fileExists==true here means that we can use the previously obtained attributes safely
		_isFileReadOnly = attributes.dwFileAttributes & NPP_FILE_ATTRIBUTE_READONLY;
		_currentStatus = DOC_MODIFIED;
		_timeStamp = attributes.ftLastWriteTime;
		if (_reloadFromDiskRequestGuard.try_lock())
		{
			doNotify(BufferChangeStatus | BufferChangeReadonly | BufferChangeTimestamp);
			_reloadFromDiskRequestGuard.unlock();
		}
		isOK = true;
	}
	else if (bGetFileAttributesExSucceeded)
	{
		int mask = 0;	//status always 'changes', even if from modified to modified
		bool isFileReadOnly = attributes.dwFileAttributes & NPP_FILE_ATTRIBUTE_READONLY;
		if (isFileReadOnly != _isFileReadOnly)
		{
			_isFileReadOnly = isFileReadOnly;
			mask |= BufferChangeReadonly;
		}

		int res = nppCompareFileTime(_timeStamp, attributes.ftLastWriteTime); // CompareFileTime
		if (res == -1 || res == 1)
			// (res == -1) => attributes.ftLastWriteTime is later, it means the file has been modified outside of Notepad++ - usual case
			//
			// (res == 1)  => The timestamp get directly from the file on disk is earlier than buffer's timestamp - unusual case
			//                It can happen when user copies a backup of editing file somewhere-else firstly, then modifies the editing file in Notepad++ and saves it.
			//                Now user copies the backup back to erase the modified editing file outside Notepad++ (via Finder).
		{
			if (nppParam._logNetworkDriveIssue)
			{
				char buf[1024]{};
				if (res == 1)
				{
					snprintf(buf, _countof(buf) - 1, "  in checkFileState(): attributes.ftLastWriteTime (%llu) < _timeStamp (%llu)",
						static_cast<unsigned long long>(attributes.ftLastWriteTime._100nsSince1601),
						static_cast<unsigned long long>(_timeStamp._100nsSince1601));
				}
				else
				{
					// usual state after a file modification, uncomment if needed to log too
					//snprintf(buf, _countof(buf) - 1, "  in checkFileState(): attributes.ftLastWriteTime (%llu) > _timeStamp (%llu)", ...);
				}

				if (buf[0] != '\0')
				{
					wstring issueFn = nppLogNetworkDriveIssue;
					issueFn += L".log";
					wstring nppIssueLog = nppParam._userPath;
					pathAppend(nppIssueLog, issueFn);
					std::string msg = wstring2string(_fullPathName);
					msg += buf;
					writeLog(nppIssueLog.c_str(), msg.c_str());
				}
			}

			_timeStamp = attributes.ftLastWriteTime;
			mask |= BufferChangeTimestamp;
			_currentStatus = DOC_MODIFIED;
			mask |= BufferChangeStatus;	//status always 'changes', even if from modified to modified
		}
		// else res == 0 => nothing to change

		if (mask != 0)
		{
			if (_reloadFromDiskRequestGuard.try_lock())
			{
				doNotify(mask);
				_reloadFromDiskRequestGuard.unlock();
				return true;
			}
		}

		return false;
	}

	return isOK;
}

void Buffer::reload()
{
	NppFileAttributeData attributes{};
	attributes.dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
	if (nppGetFileAttributesEx(_fullPathName.c_str(), attributes))
	{
		_timeStamp = attributes.ftLastWriteTime;
		_currentStatus = DOC_NEEDRELOAD;
		doNotify(BufferChangeTimestamp | BufferChangeStatus);
	}
}

int64_t Buffer::getFileLength() const
{
	if (_currentStatus == DOC_UNNAMED)
		return -1;

	NppFileAttributeData attributes{};
	attributes.dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
	if (nppGetFileAttributesEx(_fullPathName.c_str(), attributes))
		return attributes.nFileSize; // LARGE_INTEGER QuadPart equivalent
	return -1;
}

wstring Buffer::getTimeString(NppFileTime rawtime) const
{
	// Windows: FileTimeToSystemTime + SystemTimeToTzSpecificLocalTime +
	// GetDateFormat/GetTimeFormat (LOCALE_USER_DEFAULT). Port: same
	// pipeline in nppFileTimeToLocaleString (strftime %x %X, NppFileStatus.h).
	return nppFileTimeToLocaleString(rawtime);
}

wstring Buffer::getFileTime(fileTimeType ftt) const
{
	NppFileAttributeData attributes{};
	attributes.dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
	if (nppGetFileAttributesEx(_currentStatus == DOC_UNNAMED ? _backupFileName.c_str() : _fullPathName.c_str(), attributes))
	{
		NppFileTime rawtime;
		switch (ftt)
		{
			case ft_created:
				rawtime = attributes.ftCreationTime;
				break;
			case ft_modified:
				rawtime = attributes.ftLastWriteTime;
				break;
			default:
				rawtime = attributes.ftLastAccessTime;
				break;
		}

		return getTimeString(rawtime);
	}

	return L"";
}


void Buffer::setPosition(const Position & pos, const ScintillaEditView * identifier)
{
	int index = indexOfReference(identifier);
	if (index == -1)
		return;
	_positions[index] = pos;
}


Position& Buffer::getPosition(const ScintillaEditView* identifier)
{
	int index = indexOfReference(identifier);
	return _positions.at(index);
}


void Buffer::setHeaderLineState(const std::vector<size_t> & folds, ScintillaEditView * identifier)
{
	int index = indexOfReference(identifier);
	if (index == -1)
		return;

	//deep copy
	std::vector<size_t> & local = _foldStates[index];
	local.clear();
	size_t size = folds.size();
	for (size_t i = 0; i < size; ++i)
		local.push_back(folds[i]);
}


const std::vector<size_t> & Buffer::getHeaderLineState(const ScintillaEditView * identifier) const
{
	int index = indexOfReference(identifier);
	return _foldStates.at(index);
}


Lang * Buffer::getCurrentLang() const
{
	int i = 0;
	Lang *l = nppGetLangFromIndex(i); // NppParameters::getLangFromIndex (Phase 35 table)
	++i;
	while (l)
	{
		if (l->_langID == _lang)
			return l;

		l = nppGetLangFromIndex(i);
		++i;
	}
	return nullptr;
}


int Buffer::indexOfReference(const ScintillaEditView * identifier) const
{
	size_t size = _referees.size();
	for (size_t i = 0; i < size; ++i)
	{
		if (_referees[i] == identifier)
			return static_cast<int>(i);
	}
	return -1;	//not found
}


int Buffer::addReference(ScintillaEditView * identifier)
{
	if (indexOfReference(identifier) != -1)
		return _references;

	_referees.push_back(identifier);
	_positions.push_back(Position());
	_foldStates.push_back(std::vector<size_t>());
	++_references;
	return _references;
}


// Buffer.cpp:781 setHideLineChanged — verbatim (ScintillaEditView::
// notifyHidelineMarkers through the seam virtual, NppScintillaEditView.h).
void Buffer::setHideLineChanged(bool isHide, size_t location)
{
	//First run through all docs without removing markers
	for (int i = 0; i < _references; ++i)
		_referees.at(i)->notifyHidelineMarkers(this, isHide, location, false); // (i == _references-1));

	if (!isHide) // no deleting if hiding lines
	{
		//Then all docs to remove markers.
		for (int i = 0; i < _references; ++i)
			_referees.at(i)->notifyHidelineMarkers(this, isHide, location, true);
	}
}


int Buffer::removeReference(const ScintillaEditView * identifier)
{
	int indexToPop = indexOfReference(identifier);
	if (indexToPop == -1)
		return _references;

	_referees.erase(_referees.begin() + indexToPop);
	_positions.erase(_positions.begin() + indexToPop);
	_foldStates.erase(_foldStates.begin() + indexToPop);
	_references--;
	return _references;
}


// setHideLineChanged(bool, size_t) — declared in Buffer.h, not implemented:
// it forwards to ScintillaEditView::notifyHidelineMarkers per referee view;
// the view-side fold/hide-lines machinery lands with Phases 30+.


void Buffer::setDeferredReload() // triggers a reload on the next Document access
{
	_isDirty = false;	//when reloading, just set to false, since it should be marked as clean
	_needReloading = true;
	doNotify(BufferChangeDirty);
}

bool Buffer::allowBraceMach() const
{
	const LargeFileRestriction& lfr = nppAppDefaults()._largeFileRestriction; // getNppGUI()._largeFileRestriction
	return (!_isLargeFile || lfr._allowBraceMatch) || !lfr._isEnabled;
}

bool Buffer::allowAutoCompletion() const
{
	const LargeFileRestriction& lfr = nppAppDefaults()._largeFileRestriction;
	return (!_isLargeFile || lfr._allowAutoCompletion) || !lfr._isEnabled;
}

bool Buffer::allowSmartHilite() const
{
	const LargeFileRestriction& lfr = nppAppDefaults()._largeFileRestriction;
	return (!_isLargeFile || lfr._allowSmartHilite) || !lfr._isEnabled;
}

bool Buffer::allowClickableLink() const
{
	const LargeFileRestriction& lfr = nppAppDefaults()._largeFileRestriction;
	return (!_isLargeFile || lfr._allowClickableLink) || !lfr._isEnabled;
}

void Buffer::setUserReadOnly(bool ro)
{
	if (ro != true && nppAppDefaults()._isFullReadOnlySavingForbidden)
		return; // full read-only saving forbidden mode active, refuse to cease the R/O state

	_isUserReadOnly = ro;
	doNotify(BufferChangeReadonly);
}


//filemanager

FileManager::~FileManager()
{
	for (std::vector<Buffer *>::iterator it = _buffers.begin(), end = _buffers.end(); it != end; ++it)
	{
		delete *it;
	}
}

void FileManager::init(NppNotepadPlusHost* pNotepadPlus, ScintillaEditView* pscratchTilla)
{
	_pNotepadPlus = pNotepadPlus;
	_pscratchTilla = pscratchTilla;
	_pscratchTilla->execute(SCI_SETUNDOCOLLECTION, false);	//don't store any undo information
	_scratchDocDefault = (Document)_pscratchTilla->execute(SCI_GETDOCPOINTER);
	_pscratchTilla->execute(SCI_ADDREFDOCUMENT, 0, _scratchDocDefault);
}

void FileManager::checkFilesystemChanges(bool bCheckOnlyCurrentBuffer)
{
	// Windows reads the other view's buffer via Notepad_plus view plumbing
	// (viewVisible(otherView()) / getInactiveScintView()->getCurrentBuffer());
	// the port folds that into host->getInactiveBuffer(), which returns
	// nullptr exactly when the 2nd view is not visible (documented in
	// NppNotepadPlusHost.h).
	if (bCheckOnlyCurrentBuffer)
	{
		Buffer* buffer = _pNotepadPlus->getCurrentBuffer();
		buffer->checkFileState();

		// If the 2nd view is visible, check for current file modification in the 2nd view as well
		Buffer* bufOnOtherView = _pNotepadPlus->getInactiveBuffer();
		if (bufOnOtherView)
		{
			bool reload = bufOnOtherView->getNeedReload();
			if (!reload)
				bufOnOtherView->checkFileState();
		}
	}
	else
	{
		for (int i = int(_nbBufs) - 1; i >= 0; i--)
		{
			if (i >= int(_nbBufs))
			{
				if (_nbBufs == 0)
					return;

				i = int(_nbBufs) - 1;
			}
			_buffers[i]->checkFileState();	//something has changed. Triggers update automatically
		}
	}
}

void FileManager::beNotifiedOfBufferChange(Buffer* theBuf, int mask)
{
	// Windows: _pNotepadPlus->notifyBufferChanged(theBuf, mask). Host is the
	// NppNotepadPlusHost seam; null before the App shell installs itself
	// (Phase 11+) -> notification dropped (documented, see NppNotepadPlusHost.h).
	if (_pNotepadPlus)
		_pNotepadPlus->notifyBufferChanged(theBuf, mask);
}

void FileManager::addBufferReference(BufferID buffer, ScintillaEditView* identifier)
{
	Buffer* buf = getBufferByID(buffer);
	buf->addReference(identifier);
}

void FileManager::closeBuffer(BufferID id, const ScintillaEditView* identifier)
{
	int index = getBufferIndexByID(id);
	Buffer* buf = getBufferByIndex(index);

	int refs = buf->removeReference(identifier);

	if (!refs) // buffer can be deallocated
	{
		_pscratchTilla->execute(SCI_RELEASEDOCUMENT, 0, buf->_doc);	//release for FileManager, Document is now gone
		_buffers.erase(_buffers.begin() + index);
		delete buf;
		_nbBufs--;
	}
}

size_t FileManager::getNbDirtyBuffers() const
{
	size_t nb_dirtyBufs = 0;
	for (size_t i = 0; i < _nbBufs; ++i)
	{
		if (_buffers[i]->_isDirty)
			++nb_dirtyBufs;
	}
	return nb_dirtyBufs;
}

int FileManager::getBufferIndexByID(BufferID id)
{
	for (size_t i = 0; i < _nbBufs; ++i)
	{
		if (_buffers[i]->_id == id)
			return static_cast<int>(i);
	}
	return -1;
}

Buffer* FileManager::getBufferByIndex(size_t index)
{
	if (index >= _buffers.size())
		return nullptr;
	return _buffers.at(index);
}

BufferID FileManager::getBufferFromName(const wchar_t* name)
{
	for (auto buf : _buffers)
	{
		if (_wcsicmp(name, buf->getFullPathName()) == 0)
		{
			if (!(buf->_referees.empty()) && buf->_referees[0]->isVisible())
			{
				return buf->getID();
			}
		}
	}
	return BUFFER_INVALID;
}

// Buffer.cpp:2447-2454 — createSearchDocument, verbatim: the Find-in-Files
// scratch document (Phase 28). Styles off + TEXT_LARGE (result files can be
// huge; the finder never styles them).
Document FileManager::createSearchDocument()
{
	if (!_pscratchTilla)
		return static_cast<Document>(NULL);

	return static_cast<Document>(_pscratchTilla->execute(SCI_CREATEDOCUMENT, 0,
		SC_DOCUMENTOPTION_STYLES_NONE | SC_DOCUMENTOPTION_TEXT_LARGE));
}

// Buffer.cpp:2456-2462 — releaseSearchDocument, verbatim.
void FileManager::releaseSearchDocument(Document doc)
{
	if (!_pscratchTilla || !doc)
		return;

	_pscratchTilla->execute(SCI_RELEASEDOCUMENT, 0, doc);
}

// Buffer.cpp:2464-2553 — loadFileContentForSearch (Phase 28). PORT
// deviations (documented): _wfopen -> fopen with the UTF-8 path (same
// convention as loadFile above); the 32-bit size cap (archType()==I386) is
// a Tier-4 no-op — the port is arm64/x86_64-only, so the INT_MAX probe
// never skips (the x64 reference behaves identically).
SearchLoadResult FileManager::loadFileContentForSearch(const SearchFillRequest& request)
{
	SearchLoadResult result;
	if (!request._scratchDoc || !request._path || !request._ingestView)
		return result;

	ScintillaEditView* ingestView = request._ingestView;

	int64_t fileSize = request._knownSize;
	if (fileSize < 0)
	{
		NppFileAttributeData attributes{};
		attributes.dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
		nppGetFileAttributesEx(request._path, attributes);
		if ((attributes.dwFileAttributes == NPP_INVALID_FILE_ATTRIBUTES)
		    || (attributes.dwFileAttributes & NPP_FILE_ATTRIBUTE_DIRECTORY))
		{
			return result;
		}
		fileSize = attributes.nFileSize;
	}

	FILE* fp = fopen(wstring2string(request._path).c_str(), "rb");
	if (!fp)
		return result;

	char* data = new char[blockSize + 8]; // +8 for incomplete multibyte char

	Utf8_16_Read unicodeConvertor;
	LoadedFileFormat loadedFileFormat;
	loadedFileFormat._encoding = -1;
	loadedFileFormat._eolFormat = EolType::unknown;
	loadedFileFormat._language = L_TEXT;

	if (ingestView->execute(SCI_GETDOCPOINTER) != request._scratchDoc)
		ingestView->execute(SCI_SETDOCPOINTER, 0, request._scratchDoc);

	ingestView->execute(SCI_SETSTATUS, SC_STATUS_OK);
	if (ingestView->execute(SCI_GETREADONLY) != 0)
		ingestView->execute(SCI_SETREADONLY, false);

	ingestView->execute(SCI_CLEARALL);
	ingestView->execute(SCI_SETUNDOCOLLECTION, false);

	bool success = true;
	EolType format = EolType::unknown;
	int sciStatus = SC_STATUS_OK;

	ingestView->execute(SCI_ALLOCATE, static_cast<uptr_t>(fileSize));
	sciStatus = static_cast<int>(ingestView->execute(SCI_GETSTATUS));
	if ((sciStatus > SC_STATUS_OK) && (sciStatus < SC_STATUS_WARN_START))
	{
		success = false;
	}
	else
	{
		try
		{
			if (!copyFileContentToScintilla(ingestView, fp, data, fileSize, &unicodeConvertor, loadedFileFormat, format, sciStatus, DocumentFillPolicy::forSearching()))
				success = false;
		}
		catch (...)
		{
			success = false;
		}
	}

	fclose(fp);
	delete[] data;

	if (!success)
		return result;

	result._encoding = loadedFileFormat._encoding;
	result._unicodeMode = unicodeConvertor.getEncoding();
	resolveLoadedEncoding(result._encoding, result._unicodeMode);
	result._ok = true;
	return result;
}

BufferID FileManager::getBufferFromDocument(Document doc)
{
	for (size_t i = 0; i < _nbBufs; ++i)
	{
		if (_buffers[i]->_doc == doc)
			return _buffers[i]->_id;
	}
	return BUFFER_INVALID;
}

bool FileManager::createEmptyFile(const wchar_t* path)
{
	// Windows: Win32_IO_File + retry elevated via `notepad++.exe #UAC-CREATEEMPTYFILE#`
	// on ERROR_ACCESS_DENIED. macOS has no runas-elevation op (permissions are
	// handled by the sandbox/TCC/save panels in later phases) — plain POSIX
	// create, failure reported to the caller (documented Tier-3).
	POSIX_IO_File file(path);
	return file.isOpened();
}

int FileManager::getFileNameFromBuffer(BufferID id, wchar_t* fn2copy)
{
	if (getBufferIndexByID(id) == -1)
		return -1;

	const Buffer* buf = getBufferByID(id);

	if (fn2copy)
		std::wcscpy(fn2copy, buf->getFullPathName()); // lstrcpy

	return static_cast<int>(wcslen(buf->getFullPathName())); // lstrlen
}

size_t FileManager::nextUntitledNewNumber() const
{
	std::vector<size_t> usedNumbers;
	for (size_t i = 0; i < _buffers.size(); i++)
	{
		Buffer *buf = _buffers.at(i);
		if (buf->isUntitled())
		{
			// if untitled document is invisible, then don't put its number into array (so its number is available to be used)
			if ((buf->_referees[0])->isVisible())
			{
				wstring newTitle = nppLocalizedStr(L"tab-untitled-string", UNTITLED_STR); // getLocalizedStrFromID
				const wchar_t *numberStr = buf->_fileName + newTitle.length(); // (_fileName is const in the port)
				int usedNumber = _wtoi(numberStr);
				usedNumbers.push_back(usedNumber);
			}
		}
	}

	size_t newNumber = 1;
	bool numberAvailable = true;
	bool found = false;
	do
	{
		for (size_t j = 0; j < usedNumbers.size(); j++)
		{
			numberAvailable = true;
			found = false;
			if (usedNumbers[j] == newNumber)
			{
				numberAvailable = false;
				found = true;
				break;
			}
		}

		if (!numberAvailable)
			newNumber++;

		if (!found)
			break;

	} while (!numberAvailable);

	return newNumber;
}

BufferID FileManager::newEmptyDocument()
{
	NppAppDefaults& nppParams = nppAppDefaults();

	wstring newTitle = nppLocalizedStr(L"tab-untitled-string", UNTITLED_STR); // getLocalizedStrFromID

	wchar_t nb[10]{};
	swprintf(nb, 10, L"%d", static_cast<int>(nextUntitledNewNumber())); // wsprintf (bounds-checked form)
	newTitle += nb;

	Document doc = static_cast<Document>(_pscratchTilla->execute(SCI_CREATEDOCUMENT, 0, SC_DOCUMENTOPTION_TEXT_LARGE)); // this already sets a reference for filemanager
	if (doc == 0) // if SCI_CREATEDOCUMENT fails, 0 is returned
		return BUFFER_INVALID;

	Buffer* newBuf = new Buffer(this, _nextBufferID, doc, DOC_UNNAMED, newTitle.c_str(), false);

	NewDocDefaultSettings& ndds = nppParams._newDoc; // getNppGUI().getNewDocDefaultSettings() (Windows const_casts; the seam is mutable)

	if (ndds._lang != L_USER)
	{
		newBuf->_lang = ndds._lang;
	}
	else // ndds._lang == L_USER
	{
		if (ndds._udl.empty())
		{
			ndds._lang = L_TEXT;
			newBuf->_lang = L_TEXT;
		}
		else // ndds._lang == L_USER and ndds._udl is not empty
		{
			// check if the user-defined language is still present in our settings, if not, we will fallback to L_TEXT
			bool found = false;
			for (size_t u = 0; u < nppGetNbUserLang(); u++) // getNbUserLang()
			{
				const wchar_t* lName = nppUserLangNameFromIndex(u); // getULCFromIndex(u)->getName()

				if (ndds._udl == lName)
				{
					found = true;
					break;
				}
			}

			if (!found)
			{
				ndds._lang = L_TEXT;
				ndds._udl = L"";
				newBuf->_lang = L_TEXT;
			}
			else
			{
				newBuf->setLangType(L_USER, ndds._udl.c_str());
			}
		}
	}

	BufferID id = newBuf;
	newBuf->_id = id;
	newBuf->setTabCreatedTimeStringWithCurrentTime();
	_buffers.push_back(newBuf);
	++_nbBufs;
	++_nextBufferID;
	return id;
}

// FileManager::newPlaceholderDocument (Buffer.cpp:1949) — Phase 24. The
// "File inaccessible" one-shot box (verbatim texts, the user-session variant
// substitutes $STR_REPLACE$), then an empty document named after the missing
// file and flagged DOC_INACCESSIBLE. Windows asks the native speaker through
// Notepad_plus; the port runs the same MB_YESNO through the host seam (a null
// host — headless — answers "No", the reference's safe branch).
BufferID FileManager::newPlaceholderDocument(const wchar_t* missingFilename, int whichOne, const wchar_t* userCreatedSessionName)
{
	NppParameters& nppParamInst = NppParameters::getInstance();

	if (!nppParamInst.theWarningHasBeenGiven())
	{
		int res = 7;	// IDNO — no host means no consent to fabricate (see NppNotepadPlusHost.h)
		if (_pNotepadPlus)
		{
			if (userCreatedSessionName != nullptr && userCreatedSessionName[0] != L'\0')
			{
				// FileInaccessibleUserSession — stringReplace(msg, "$STR_REPLACE$", session file)
				std::wstring msg = L"Some files from your manually-saved session \"$STR_REPLACE$\" are inaccessible. They can be opened as empty and read-only documents as placeholders.\n\nWould you like to create those placeholders?\n\nNOTE: Choosing not to create the placeholders or closing them later, your manually-saved session will NOT be modified on exit.";
				const std::wstring name = userCreatedSessionName;
				for (size_t pos = msg.find(L"$STR_REPLACE$"); pos != std::wstring::npos; pos = msg.find(L"$STR_REPLACE$", pos))
					msg.replace(pos, 13, name);
				res = _pNotepadPlus->messageBoxYesNo(msg.c_str(), L"File inaccessible");
			}
			else
			{
				res = _pNotepadPlus->messageBoxYesNo(
					L"Some files from your past session are inaccessible. They can be opened as empty and read-only documents as placeholders.\n\nWould you like to create those placeholders?\n\nNOTE: Choosing not to create the placeholders or closing them later, your session WILL BE MODIFIED ON EXIT! We suggest you backup your \"session.xml\" now.",
					L"File inaccessible");
			}
		}

		nppParamInst.setTheWarningHasBeenGiven(true);
		nppParamInst.setPlaceHolderEnable(res == 6 /*IDYES*/);
	}

	if (!nppParamInst.isPlaceHolderEnabled())
		return BUFFER_INVALID;

	BufferID buf = newEmptyDocument();
	if (buf == BUFFER_INVALID)
		return BUFFER_INVALID;

	if (_pNotepadPlus)
		_pNotepadPlus->loadBufferIntoView(buf, whichOne);
	buf->setFileName(missingFilename);
	buf->setStatus(DOC_INACCESSIBLE);

	return buf;
}

BufferID FileManager::bufferFromDocument(Document doc, bool isMainEditZone)
{
	NppAppDefaults& nppParamInst = nppAppDefaults();
	std::wstring newTitle = L"newNonMainEditZoneInvisibleTitle "; // This title is invisible for "Document map", "Find result" or other Scintilla controls other than _mainEditView and _subEditView.
	                                                              // Its strong length and the space at the end are for preventing the tab name modification from the collision with it.

	if (isMainEditZone) // only the main/sub edit views are main edit zone, so we count new number of doc only for these 2 scintilla edit views.
	{
		newTitle = nppLocalizedStr(L"tab-untitled-string", UNTITLED_STR); // getLocalizedStrFromID
		wchar_t nb[10];
		swprintf(nb, 10, L"%d", static_cast<int>(nextUntitledNewNumber())); // wsprintf (bounds-checked form)
		newTitle += nb;
	}

	Buffer* newBuf = new Buffer(this, _nextBufferID, doc, DOC_UNNAMED, newTitle.c_str(), false);
	BufferID id = newBuf;
	newBuf->_id = id;
	const NewDocDefaultSettings& ndds = nppParamInst._newDoc;
	newBuf->_lang = ndds._lang;
	newBuf->setTabCreatedTimeStringWithCurrentTime();
	_buffers.push_back(newBuf);
	++_nbBufs;

	++_nextBufferID;
	return id;
}

size_t FileManager::docLength(Buffer* buffer) const
{
	Document curDoc = _pscratchTilla->execute(SCI_GETDOCPOINTER);
	_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, buffer->_doc);
	size_t docLen = _pscratchTilla->getCurrentDocLen();
	_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, curDoc);
	return docLen;
}


void FileManager::removeHotSpot(Buffer* buffer) const
{
	Document curDoc = _pscratchTilla->execute(SCI_GETDOCPOINTER);
	_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, buffer->_doc);

	_pscratchTilla->execute(SCI_SETINDICATORCURRENT, URL_INDIC);
	size_t docLen = _pscratchTilla->getCurrentDocLen();
	_pscratchTilla->execute(SCI_INDICATORCLEARRANGE, 0, docLen);

	_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, curDoc);
}

// ---------------------------------------------------------------------------
// Phase 19 — the file-load pipeline: FileManager::loadFile / loadFileData /
// copyFileContentToScintilla / detectCodepage / detectLanguageFromTextBeginning
// / setLoadedBufferEncodingAndEol / resolveLoadedEncoding / reloadBuffer(-
// Deferred). Ported from Buffer.cpp:950-1189 + :2022-2445 (8.991) with these
// documented mechanism mappings (docs/PLATFORM_MAPPING.md):
//   * GetFileAttributesExWithTimeout -> nppGetFileAttributesEx (no network
//     timeout thread — macOS I/O on mounted volumes is transparent).
//   * GetFullPathName/GetLongPathName -> nppGetFullPathName (lexical).
//   * isWin32NamespacePrefixedFileName ("\\?\") -> Tier-4 dropped (no raw
//     namespace on macOS).
//   * _wfopen -> fopen(wstring2string(path), "rb").
//   * PathIsNetworkPath -> nppPathIsNetworkPath (always false on macOS).
//   * __try/__except -> try/catch (the throw sites are ported verbatim).
//   * archType() == I386 branch -> dead on arm64/x86_64; the x64 2GB-warning
//     branch is kept (messageBoxYesNo host seam).
//   * isCurrentSystemCodepageUTF8() -> always true (macOS is UTF-8): the
//     reference's UTF-8-system branch of copyFileContentToScintilla is the
//     only live one; defaultCodepage()/currentSystemCodepage() -> 65001.
//   * WcharMbcsConvertor (MultiByteToWideChar) -> iconv-backed port.
//   * large-file word-wrap deactivation (Buffer.cpp:992-1000, needs the live
//     view + command()) -> gap, lands with the large-file settings UI (51+).
//   * external lexers (L_EXTERNAL, Buffer.cpp:2215-2221) -> no externalLangList
//     before the config phases (35); no lexer installed meanwhile.
// ---------------------------------------------------------------------------

BufferID FileManager::loadFile(const wchar_t* filename, Document doc, int encoding, const wchar_t* backupFileName, NppFileTime fileNameTimestamp)
{
	if (!filename)
		return BUFFER_INVALID;

	// Get file size (Buffer.cpp:955-982)
	int64_t fileSize = -1;
	const wchar_t* pPath = filename;
	if (!nppDoesFileExist(pPath))
		pPath = backupFileName;

	if (pPath)
	{
		NppFileAttributeData attributes{};
		if (nppGetFileAttributesEx(pPath, attributes))
			fileSize = attributes.nFileSize;
	}

	if (fileSize == -1)
	{
		// we cannot continue (or Scintilla will throw SC_STATUS_FAILURE in the loadFileData later)
		// - no error message here as this can be also a dir with files to open or globbing attempt
		return BUFFER_INVALID;
	}

	// * the auto-completion feature will be disabled for large files
	// * the session snapshots and periodic backups feature will be disabled for large files
	// * the backups on save feature will be disabled for large files
	const NppAppDefaults& nppParams = nppAppDefaults(); // NppParameters::getInstance().getNppGUI()
	bool isLargeFile = false;
	if (nppParams._largeFileRestriction._isEnabled)
		isLargeFile = fileSize >= nppParams._largeFileRestriction._largeFileSizeDefInByte;

	// Due to the performance issue, the Word Wrap feature will be disabled if
	// it's ON (Buffer.cpp:992-1000) — the isWrap() read + command(IDM_VIEW_WRAP)
	// run on the live view, which the host seam carries (Phase 58; the host is
	// null in headless contexts, where there is no wrap to deactivate).
	if (isLargeFile && nppParams._largeFileRestriction._deactivateWordWrap && _pNotepadPlus)
		_pNotepadPlus->deactivateWordWrap();

	bool ownDoc = false;
	if (!doc)
	{
		// if file exceeds the _largeFileSizeDefInByte, disable the Scintilla styling (results in half memory consumption)
		doc = static_cast<Document>(_pscratchTilla->execute(SCI_CREATEDOCUMENT, 0,
			isLargeFile ? SC_DOCUMENTOPTION_STYLES_NONE | SC_DOCUMENTOPTION_TEXT_LARGE : SC_DOCUMENTOPTION_TEXT_LARGE));
		ownDoc = true;
	}

	// GetFullPathName + GetLongPathName (Buffer.cpp:1011-1024) -> lexical
	// nppGetFullPathName; the "\\?\" raw-namespace branch is Tier-4 dropped.
	std::wstring fullpath = nppGetFullPathName(filename);

	bool isSnapshotMode = (backupFileName != nullptr) && nppDoesFileExist(backupFileName);
	if (isSnapshotMode && !nppDoesFileExist(fullpath.c_str())) // if backup mode and fullpath doesn't exist, we guess is UNTITLED
	{
		fullpath = filename; // we restore fullpath with filename, in our case is "new  #"
	}

	Utf8_16_Read UnicodeConvertor;	//declare here so we can get information after loading is done

	char* data = new char[blockSize + 8]; // +8 for incomplete multibyte char

	LoadedFileFormat loadedFileFormat;
	loadedFileFormat._encoding = encoding;
	loadedFileFormat._eolFormat = EolType::unknown;
	loadedFileFormat._language = L_TEXT;

	bool loadRes = loadFileData(doc, fileSize, backupFileName ? backupFileName : fullpath.c_str(), data, &UnicodeConvertor, loadedFileFormat);

	delete[] data;

	if (loadRes)
	{
		Buffer* newBuf = new Buffer(this, _nextBufferID, doc, DOC_REGULAR, fullpath.c_str(), isLargeFile);
		BufferID id = newBuf;
		newBuf->_id = id;

		if (backupFileName != nullptr)
		{
			newBuf->_backupFileName = backupFileName;
			if (!nppDoesFileExist(fullpath.c_str()))
			{
				newBuf->_currentStatus = DOC_UNNAMED;
				newBuf->setTabCreatedTimeStringFromBakFile();
			}
		}

		const NppFileTime zeroTimeStamp = {};
		if (nppCompareFileTime(fileNameTimestamp, zeroTimeStamp) != 0) // 1 or -1
			newBuf->_timeStamp = fileNameTimestamp;

		// restore the encoding (ANSI based) while opening the existing file
		if (newBuf->_lang == L_ASCII)
			newBuf->setEncoding(NPP_CP_DOS_437);
		else
			newBuf->setEncoding(-1);

		// if not a large file, no file extension, and the language has been detected,  we use the detected value
		if (!newBuf->_isLargeFile && ((newBuf->getLangType() == L_TEXT) && (loadedFileFormat._language != L_TEXT)))
			newBuf->setLangType(loadedFileFormat._language);

		setLoadedBufferEncodingAndEol(newBuf, UnicodeConvertor, loadedFileFormat._encoding, loadedFileFormat._eolFormat);

		_buffers.push_back(newBuf);
		++_nbBufs;

		//determine buffer properties
		++_nextBufferID;
		return id;
	}

	//failed loading, release document
	if (ownDoc)
		_pscratchTilla->execute(SCI_RELEASEDOCUMENT, 0, doc);	//Failure, so release document
	return BUFFER_INVALID;
}

bool FileManager::reloadBuffer(BufferID id)
{
	Buffer* buf = getBufferByID(id);
	Document doc = buf->getDocument();
	Utf8_16_Read unicodeConvertor;

	LoadedFileFormat loadedFileFormat;
	loadedFileFormat._encoding = buf->getEncoding();
	loadedFileFormat._eolFormat = EolType::unknown;
	loadedFileFormat._language = buf->getLangType();

	buf->setLoadedDirty(false);	// Since the buffer will be reloaded from the disk, and it will be clean (not dirty), we can set _isLoadedDirty false safetly.
								// Set _isLoadedDirty false before calling "SCI_CLEARALL" in loadFileData() to avoid setDirty in SCN_SAVEPOINTREACHED / SCN_SAVEPOINTLEFT

	//Get file size
	int64_t fileSize = 0;
	NppFileAttributeData attributes{};
	if (!nppGetFileAttributesEx(buf->getFullPathName(), attributes))
		return false;
	fileSize = attributes.nFileSize;

	char* data = new char[blockSize + 8]; // +8 for incomplete multibyte char

	buf->_canNotify = false;	//disable notify during file load, we don't want dirty status to be triggered
	bool res = loadFileData(doc, fileSize, buf->getFullPathName(), data, &unicodeConvertor, loadedFileFormat);
	buf->_canNotify = true;

	delete[] data;

	if (res)
	{
		// now we are synchronized with the file on disk, so reset relevant flags
		buf->setUnsync(false);
		buf->setDirty(false); // if the _isUnsync was true before the reloading, the _isDirty had been set to true somehow in the loadFileData()

		buf->setSavePointDirty(false);

		setLoadedBufferEncodingAndEol(buf, unicodeConvertor, loadedFileFormat._encoding, loadedFileFormat._eolFormat);
	}

	return res;
}

void FileManager::setLoadedBufferEncodingAndEol(Buffer* buf, const Utf8_16_Read& unicodeConvertor, int encoding, EolType bkformat)
{
	int encoding2Set = encoding;
	UniMode unimode2Set = unicodeConvertor.getEncoding();
	resolveLoadedEncoding(encoding2Set, unimode2Set);

	buf->setEncoding(encoding2Set);
	buf->setUnicodeMode(unimode2Set);


	// Since the buffer will be reloaded from the disk, EOL might have been changed
	if (bkformat != EolType::unknown)
		buf->setEolFormat(bkformat);
}

void FileManager::resolveLoadedEncoding(int& encodingOut, UniMode& unicodeModeOut) const
{
	if (encodingOut == -1)
	{
		const NewDocDefaultSettings& ndds = nppAppDefaults()._newDoc; // getNppGUI().getNewDocDefaultSettings()

		if (unicodeModeOut == uni7Bit)
			unicodeModeOut = (ndds._openAnsiAsUtf8) ? uniUTF8_NoBOM : uni8Bit;
	}
	else
	{
		// Test if encoding is set to UTF8 w/o BOM (usually for utf8 indicator of xml or html)
		encodingOut = ((encodingOut == SC_CP_UTF8) ? -1 : encodingOut);
		unicodeModeOut = uniUTF8_NoBOM;
	}
}

bool FileManager::reloadBufferDeferred(BufferID id)
{
	Buffer* buf = getBufferByID(id);
	buf->setDeferredReload();
	return true;
}

// Phase 23 — FileManager::moveFile (Buffer.cpp:1218). Windows: MoveFileExW
// with MOVEFILE_REPLACE_EXISTING | MOVEFILE_COPY_ALLOWED | WRITE_THROUGH and
// the ERROR_ACCESS_DENIED UAC-elevation retry. Tier-2/4 mapping
// (docs/PLATFORM_MAPPING.md): POSIX rename(2) replaces the destination and
// is the same atomic same-volume move; EXDEV (cross-volume) gets the
// copy+remove fallback = MOVEFILE_COPY_ALLOWED; WRITE_THROUGH is inherent to
// the POSIX close semantics; the UAC elevated-move re-exec is Tier-4 dropped
// (no per-operation elevation on macOS — same documented decision as the
// Phase-20 elevated save).
bool FileManager::moveFile(BufferID id, const wchar_t* newFileName)
{
	if (id == BUFFER_INVALID)
		return false;

	Buffer* buf = getBufferByID(id);
	const std::string from = wstring2string(buf->getFullPathName());
	const std::string to = wstring2string(newFileName);

	if (::rename(from.c_str(), to.c_str()) != 0)
	{
		if (errno != EXDEV)
			return false;

		// MOVEFILE_COPY_ALLOWED: cross-device move = copy then remove.
		std::FILE* src = std::fopen(from.c_str(), "rb");
		if (src == nullptr)
			return false;
		std::FILE* dst = std::fopen(to.c_str(), "wb");
		if (dst == nullptr)
		{
			std::fclose(src);
			return false;
		}
		char block[64 * 1024];
		size_t n = 0;
		bool copyOk = true;
		while ((n = std::fread(block, 1, sizeof(block), src)) > 0)
		{
			if (std::fwrite(block, 1, n, dst) != n) { copyOk = false; break; }
		}
		std::fclose(src);
		if (std::fclose(dst) != 0)
			copyOk = false;
		if (!copyOk)
		{
			::remove(to.c_str());
			return false;
		}
		::unlink(from.c_str());
	}

	buf->setFileName(newFileName);
	return true;
}

// ---------------------------------------------------------------------------
// Phase 24 — snapshot mode (Buffer.cpp:1293 backupCurrentBuffer, :1441
// deleteBufferBackup). The reference runs backupCurrentBuffer on a worker
// thread every NppGUI::_snapshotBackupTiming ms (Notepad_plus::backupDocument
// -> NPPM_INTERNAL_SAVEBACKUP) and once more on the exit path; the port's
// timer lives App-side (AppDelegate), this is the exact body it calls.
// Windows -> POSIX/Tier-2 mapping (docs/PLATFORM_MAPPING.md):
//   * %USER%\backup\ + CreateDirectory -> nppAppDefaults()._userPath +
//     "/backup/" + ::mkdir.
//   * wcsftime %Y-%m-%d_%H%M%S -> strftime (same pattern, UTF-8 -> wstring).
//   * ReplaceFile/MoveFileEx (untitled: .tmp -> final) -> rename(2) (atomic
//     replace on the same volume by construction).
//   * removeReadOnlyFlagFromFileAttributes -> chmod write bit.
//   * _pNotepadPlus->_pEditView text read -> host currentViewText() (UTF-8
//     copy of SCI_GETCHARACTERPOINTER, Tier-3).
// ---------------------------------------------------------------------------

// The reference's file-scope std::mutex backup_mutex (Buffer.cpp:1298).
static std::mutex backup_mutex;

bool FileManager::backupCurrentBuffer()
{
	if (!_pNotepadPlus)
		return false;

	Buffer* buffer = _pNotepadPlus->getCurrentBuffer();
	if (!buffer || buffer->isLargeFile())
		return false;

	std::lock_guard<std::mutex> lock(backup_mutex);

	bool result = false;
	bool hasModifForSession = false;

	if (buffer->isDirty())
	{
		if (buffer->isModified()) // buffer dirty and modified, write the backup file
		{
			UniMode mode = buffer->getUnicodeMode();
			if (mode == uniUTF8_NoBOM)
				mode = uni8Bit;	//set the mode to ANSI to prevent converter from adding BOM and performing conversions, Scintilla's data can be copied directly

			Utf8_16_Write UnicodeConvertor;
			UnicodeConvertor.setEncoding(mode);
			int encoding = buffer->getEncoding();

			std::wstring backupFilePath = buffer->getBackupFileName();
			if (backupFilePath.empty())
			{
				// Create file
				backupFilePath = nppAppDefaults()._userPath;
				pathAppend(backupFilePath, L"backup");
				backupFilePath += L"/";

				// if "backup" folder doesn't exist, create it.
				if (!nppDoesDirectoryExist(backupFilePath.c_str()))
				{
					::mkdir(wstring2string(backupFilePath).c_str(), 0755);
				}

				backupFilePath += buffer->getFileName();

				const int temBufLen = 32;
				time_t ltime = time(0);
				const struct tm* today = localtime(&ltime);
				if (!today)
					return false;

				char utf8time[temBufLen]{};
				std::strftime(utf8time, temBufLen, "%Y-%m-%d_%H%M%S", today);	// wcsftime %Y-%m-%d_%H%M%S

				backupFilePath += L"@";
				backupFilePath += string2wstring(utf8time);

				// Set created file name in buffer
				buffer->setBackupFileName(backupFilePath);

				// Session changes, save it
				hasModifForSession = true;
			}

			const std::wstring fullpath = nppGetFullPathName(backupFilePath.c_str());

			// Make sure the backup file is not read only
			struct stat st{};
			if (::stat(wstring2string(fullpath).c_str(), &st) == 0 && (st.st_mode & S_IWUSR) == 0)
				::chmod(wstring2string(fullpath).c_str(), st.st_mode | S_IWUSR);

			std::wstring fullpathTemp = fullpath;
			fullpathTemp += L".tmp";
			// Use temp only for "new #" due to they don't have the original physical existance on the hard drive (reference comment)
			if (UnicodeConvertor.openFile(buffer->isUntitled() ? fullpathTemp.c_str() : fullpath.c_str()))
			{
				// Tier-3: the reference reads SCI_GETCHARACTERPOINTER off the
				// active view straight; the host hands the same bytes as a
				// UTF-8 copy.
				const std::string text = _pNotepadPlus->currentViewText();
				const char* buf = text.data();
				const size_t lengthDoc = text.size();
				bool isWrittenSuccessful = false;

				if (encoding == -1) //no special encoding; can be handled directly by Utf8_16_Write
				{
					isWrittenSuccessful = UnicodeConvertor.writeFile(buf, lengthDoc);
					if (lengthDoc == 0)
						isWrittenSuccessful = true;
				}
				else
				{
					WcharMbcsConvertor& wmc = WcharMbcsConvertor::getInstance();
					size_t grabSize = 0;
					for (size_t i = 0; i < lengthDoc; i += grabSize)
					{
						grabSize = lengthDoc - i;
						if (grabSize > static_cast<size_t>(blockSize))
							grabSize = static_cast<size_t>(blockSize);

						int newDataLen = 0;
						int incompleteMultibyteChar = 0;
						const char* newData = wmc.encode(SC_CP_UTF8, encoding, buf + i, static_cast<int>(grabSize), &newDataLen, &incompleteMultibyteChar);
						grabSize -= incompleteMultibyteChar;
						isWrittenSuccessful = UnicodeConvertor.writeFile(newData, newDataLen);
					}

					if (lengthDoc == 0)
						isWrittenSuccessful = true;
				}
				UnicodeConvertor.closeFile();

				if (isWrittenSuccessful) // backup file has been saved
				{
					if (buffer->isUntitled()) // "new #" file is saved successfully, then we replace its only physical existence by its temp
					{
						// ReplaceFile / MoveFileEx(REPLACE_EXISTING) -> rename(2)
						::rename(wstring2string(fullpathTemp).c_str(), wstring2string(fullpath).c_str());
					}

					buffer->setTabCreatedTimeStringFromBakFile();

					buffer->setModifiedStatus(false);

					result = true;	//all done
				}
			}
		}
		else
		{
			result = true;
		}
	}
	else // buffer not dirty, sync: delete the backup file
	{
		std::wstring backupFilePath = buffer->getBackupFileName();
		if (!backupFilePath.empty())
		{
			// delete backup file
			std::wstring file2Delete = buffer->getBackupFileName();
			buffer->setBackupFileName(std::wstring());
			result = (::unlink(wstring2string(file2Delete).c_str()) == 0);

			// Session changes, save it
			hasModifForSession = true;
		}
		result = true; // no backup file to delete
	}

	if (result && hasModifForSession)
	{
		_pNotepadPlus->saveCurrentSession();
	}
	return result;
}

// Buffer.cpp:1441 — verbatim (doClose's doDeleteBackup branch + fileSave
// already cleared its own; used by the close paths with the snapshot flag).
bool FileManager::deleteBufferBackup(BufferID id)
{
	Buffer* buffer = getBufferByID(id);
	bool result = true;
	std::wstring backupFilePath = buffer->getBackupFileName();
	if (!backupFilePath.empty())
	{
		// delete backup file
		buffer->setBackupFileName(std::wstring());
		result = (::unlink(wstring2string(backupFilePath).c_str()) == 0);
	}

	return result;
}

// Phase 24 — the _invisibleEditView bookmark walks (Notepad_plus.cpp:6647-
// 6654 collect, NppIO.cpp:2627-2638 restore). Markers live on the Document,
// so swapping the scratch view's document pointer sees exactly what the
// visible views do — and MODEVENTMASK stays off on the scratch view, so no
// notification fires (the reference silences it explicitly for the same
// reason: "Don't use default methods because of performance").
std::vector<size_t> FileManager::bufferBookmarkLines(BufferID id)
{
	Buffer* buffer = getBufferByID(id);
	std::vector<size_t> marks;

	Document prevDoc = static_cast<Document>(_pscratchTilla->execute(SCI_GETDOCPOINTER));
	_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, buffer->_doc);

	sptr_t nextMarkedLine = _pscratchTilla->execute(SCI_MARKERNEXT, 0, static_cast<sptr_t>(1 << MARK_BOOKMARK));
	while (nextMarkedLine != -1)
	{
		marks.push_back(static_cast<size_t>(nextMarkedLine));
		nextMarkedLine = _pscratchTilla->execute(SCI_MARKERNEXT, nextMarkedLine + 1, static_cast<sptr_t>(1 << MARK_BOOKMARK));
	}

	_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, prevDoc);
	return marks;
}

void FileManager::addBookmarkLines(BufferID id, const std::vector<size_t>& lines)
{
	Buffer* buffer = getBufferByID(id);

	Document prevDoc = static_cast<Document>(_pscratchTilla->execute(SCI_GETDOCPOINTER));
	_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, buffer->_doc);

	for (const size_t line : lines)
		_pscratchTilla->execute(SCI_MARKERADD, static_cast<uptr_t>(line), MARK_BOOKMARK);

	_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, prevDoc);
}

// Phase 23 — FileManager::deleteFile (Buffer.cpp:1191). Windows: SHFileOperation
// FO_DELETE with FOF_ALLOWUNDO (Recycle Bin) + FOF_NOCONFIRMATION (Notepad++
// shows its own doDeleteOrNot box first). Tier-2 mapping: the Finder Trash is
// the macOS Recycle Bin — NSFileManager trashItemAtURL (NppFileOps.mm; it also
// never double-confirms). The doesFileExist guard is verbatim.
bool FileManager::deleteFile(BufferID id)
{
	if (id == BUFFER_INVALID)
		return false;

	const Buffer* buf = getBufferByID(id);
	const std::wstring fileNamePath = buf->getFullPathName();
	if (!nppDoesFileExist(fileNamePath.c_str()))
		return false;

	return nppTrashFile(fileNamePath.c_str());
}

// Notepad_plus::getHtmlXmlEncoding (Notepad_plus.cpp:1187-1310) — Phase 19.
// Windows runs the regex scan on the dedicated hidden _invisibleEditView;
// the port reuses FileManager's scratch view with a throw-away document
// (same off-screen role, same engine). Tier-3 mapping (PLATFORM_MAPPING).
// Until the Phase-35 langs.model.xml loader fills nppLangFromExt, every
// extension resolves to L_TEXT and the function returns -1 — the identical
// result the Windows build produces for a language-table miss.
int FileManager::getHtmlXmlEncoding(const wchar_t* fileName) const
{
	// Get Language type — the returned pointer aliases fn, so fn must live.
	std::wstring fn(fileName);
	const wchar_t* ext = nppPathFindExtension(fn);
	if (*ext == L'.') //extension found
	{
		ext += 1;
	}
	else
	{
		return -1;
	}
	LangType langT = nppLangFromExt(ext);

	if ((langT != L_XML) && (langT != L_HTML))
		return -1;

	// Get the beginning of file data — _wfopen -> fopen with UTF-8 path.
	FILE* f = fopen(wstring2string(fileName).c_str(), "rb");
	if (!f)
		return -1;
	const int blockSize = 1024; // To ensure that length is long enough to capture the encoding in html
	char data[blockSize];
	size_t lenFile = fread(data, 1, blockSize, f);
	fclose(f);

	// Put data in the scratch view (Windows: _invisibleEditView) — swap in a
	// throw-away document so the scratch's default document stays untouched.
	const Document curDoc = static_cast<Document>(_pscratchTilla->execute(SCI_GETDOCPOINTER));
	const Document scanDoc = static_cast<Document>(_pscratchTilla->execute(SCI_CREATEDOCUMENT, 0, 0));
	_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, scanDoc);

	_pscratchTilla->execute(SCI_CLEARALL);
	_pscratchTilla->execute(SCI_APPENDTEXT, lenFile, reinterpret_cast<sptr_t>(data));

	const size_t encodingStrLen = 128;
	int enc = -1;
	if (langT == L_XML)
	{
		// find encoding by RegExpr (regex strings verbatim)

		const char* encodingAliasRegExpr = "[a-zA-Z0-9_-]+";
		const char* xmlHeaderRegExpr = "<?xml[ \\t]+version[ \\t]*=[ \\t]*\"[^\"]+\"[ \\t]+encoding[ \\t]*=[ \\t]*\"[^\"]+\"[ \\t]*.*?>";

		size_t startPos = 0;
		size_t endPos = lenFile - 1;
		_pscratchTilla->execute(SCI_SETSEARCHFLAGS, SCFIND_REGEXP | SCFIND_POSIX);

		_pscratchTilla->execute(SCI_SETTARGETRANGE, startPos, endPos);

		auto posFound = _pscratchTilla->execute(SCI_SEARCHINTARGET, static_cast<uptr_t>(strlen(xmlHeaderRegExpr)), reinterpret_cast<sptr_t>(xmlHeaderRegExpr));
		if (posFound >= 0)
		{
			const char* encodingBlockRegExpr = "encoding[ \\t]*=[ \\t]*\"[^\".]+\"";
			_pscratchTilla->execute(SCI_SEARCHINTARGET, static_cast<uptr_t>(strlen(encodingBlockRegExpr)), reinterpret_cast<sptr_t>(encodingBlockRegExpr));

			const char* encodingRegExpr = "\".+\"";
			_pscratchTilla->execute(SCI_SEARCHINTARGET, static_cast<uptr_t>(strlen(encodingRegExpr)), reinterpret_cast<sptr_t>(encodingRegExpr));

			_pscratchTilla->execute(SCI_SEARCHINTARGET, static_cast<uptr_t>(strlen(encodingAliasRegExpr)), reinterpret_cast<sptr_t>(encodingAliasRegExpr));

			startPos = static_cast<size_t>(_pscratchTilla->execute(SCI_GETTARGETSTART));
			endPos = static_cast<size_t>(_pscratchTilla->execute(SCI_GETTARGETEND));

			size_t len = endPos - startPos;
			if (len >= encodingStrLen)
			{
				enc = -1;
			}
			else
			{
				// Windows: _invisibleEditView.getText(encodingStr, start, end)
				// (ScintillaEditView.h) == SCI_GETTARGETTEXT with the caller
				// buffer in lParam — the target already spans the last match.
				char encodingStr[encodingStrLen] = { 0 };
				_pscratchTilla->execute(SCI_GETTARGETTEXT, 0, reinterpret_cast<sptr_t>(encodingStr));

				const EncodingMapper& em = EncodingMapper::getInstance();
				int e = em.getEncodingFromString(encodingStr);
				enc = (e == CP_ACP ? -1 : e); // CP_ACP (0) is never returned by the table — shape kept
			}
		}
	}
	else // if (langT == L_HTML)
	{
		const char* htmlHeaderRegExpr  = "<meta[ \\t]+http-equiv[ \\t]*=[ \\t\"']*Content-Type[ \\t\"']*content[ \\t]*= *[\"']text/html;[ \\t]+charset[ \\t]*=[ \\t]*.+[\"'] */*>";
		const char* htmlHeaderRegExpr2 = "<meta[ \\t]+content[ \\t]*= *[\"']text/html;[ \\t]+charset[ \\t]*=[ \\t]*.+[ \\t\"']http-equiv[ \\t]*=[ \\t\"']*Content-Type[ \\t\"']*/*>";
		const char* charsetBlock = "charset[ \\t]*=[ \\t]*[^\"']+";
		const char* intermediaire = "=[ \\t]*.+";
		const char* encodingStrRE = "[^ \\t=]+";

		intptr_t startPos = 0;
		auto endPos = static_cast<intptr_t>(lenFile) - 1;
		_pscratchTilla->execute(SCI_SETSEARCHFLAGS, SCFIND_REGEXP | SCFIND_POSIX);

		_pscratchTilla->execute(SCI_SETTARGETRANGE, startPos, endPos);

		auto posFound = _pscratchTilla->execute(SCI_SEARCHINTARGET, static_cast<uptr_t>(strlen(htmlHeaderRegExpr)), reinterpret_cast<sptr_t>(htmlHeaderRegExpr));

		if (posFound < 0)
		{
			posFound = _pscratchTilla->execute(SCI_SEARCHINTARGET, static_cast<uptr_t>(strlen(htmlHeaderRegExpr2)), reinterpret_cast<sptr_t>(htmlHeaderRegExpr2));
			if (posFound < 0)
				enc = -1;
		}
		if (posFound >= 0)
		{
			_pscratchTilla->execute(SCI_SEARCHINTARGET, static_cast<uptr_t>(strlen(charsetBlock)), reinterpret_cast<sptr_t>(charsetBlock));
			_pscratchTilla->execute(SCI_SEARCHINTARGET, static_cast<uptr_t>(strlen(intermediaire)), reinterpret_cast<sptr_t>(intermediaire));
			_pscratchTilla->execute(SCI_SEARCHINTARGET, static_cast<uptr_t>(strlen(encodingStrRE)), reinterpret_cast<sptr_t>(encodingStrRE));

			startPos = _pscratchTilla->execute(SCI_GETTARGETSTART);
			endPos = _pscratchTilla->execute(SCI_GETTARGETEND);

			size_t len = static_cast<size_t>(endPos - startPos);
			if (len >= encodingStrLen)
			{
				enc = -1;
			}
			else
			{
				char encodingStr[encodingStrLen] = { 0 };
				_pscratchTilla->execute(SCI_GETTARGETTEXT, 0, reinterpret_cast<sptr_t>(encodingStr));

				const EncodingMapper& em = EncodingMapper::getInstance();
				int e = em.getEncodingFromString(encodingStr);
				enc = (e == CP_ACP ? -1 : e);
			}
		}
	}

	// restore the scratch view state and drop the throw-away document
	_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, curDoc);
	_pscratchTilla->execute(SCI_RELEASEDOCUMENT, 0, scanDoc);

	return enc;
}

int FileManager::detectCodepage(char* buf, size_t len)
{
	// Buffer.cpp:2022-2033 — uchardet (vendored verbatim, Vendor/uchardet) +
	// the byte-identical EncodingMapper table. Same library, same models as
	// the Windows build, so detections are identical.
	int codepage = -1;
	uchardet_t ud = uchardet_new();
	uchardet_handle_data(ud, buf, len);
	uchardet_data_end(ud);
	const char* cs = uchardet_get_charset(ud);
	if (_stricmp(cs, "TIS-620") != 0) // TIS-620 detection is disabled here because uchardet detects usually wrongly UTF-8 as TIS-620
		codepage = EncodingMapper::getInstance().getEncodingFromString(cs);
	uchardet_delete(ud);
	return codepage;
}

LangType FileManager::detectLanguageFromTextBeginning(const unsigned char *data, size_t dataLen)
{
	// Buffer.cpp:2035-2127 — verbatim.
	struct FirstLineLanguages
	{
		std::string pattern;
		LangType lang;
	};

	// Is the buffer at least the size of a BOM?
	if (dataLen <= 3)
		return L_TEXT;

	// Eliminate BOM if present
	size_t i = 0;
	if ((data[0] == 0xEF && data[1] == 0xBB && data[2] == 0xBF) || // UTF8 BOM
		(data[0] == 0xFE && data[1] == 0xFF && data[2] == 0x00) || // UTF16 BE BOM
		(data[0] == 0xFF && data[1] == 0xFE && data[2] == 0x00))   // UTF16 LE BOM
		i += 3;

	// Skip any space-like char
	for (; i < dataLen; ++i)
	{
		if (data[i] != ' ' && data[i] != '\t' && data[i] != '\n' && data[i] != '\r')
			break;
	}

	if (i == dataLen)
		return L_TEXT;

	// Create the buffer to need to test
	const size_t longestLength = std::min<size_t>(40, dataLen - i); // shebangs can be large
	std::string buf2Test = std::string((const char *)data + i, longestLength);

	// Is there a \r or \n in the buffer? If so, truncate it
	auto cr = buf2Test.find("\r");
	auto nl = buf2Test.find("\n");
	auto crnl = std::min<size_t>(cr, nl);
	if (crnl != std::string::npos && crnl < longestLength)
		buf2Test = std::string((const char *)data + i, crnl);

	// First test for a Unix-like Shebang
	// See https://en.wikipedia.org/wiki/Shebang_%28Unix%29 for more details about Shebang
	std::string shebang = "#!";

	size_t foundPos = buf2Test.find(shebang);
	if (foundPos == 0)
	{
		// Make a list of the most commonly used languages
		const size_t NB_SHEBANG_LANGUAGES = 6;
		FirstLineLanguages ShebangLangs[NB_SHEBANG_LANGUAGES] = {
			{ "sh",		L_BASH },
			{ "python", L_PYTHON },
			{ "perl",	L_PERL },
			{ "php",	L_PHP },
			{ "ruby",	L_RUBY },
			{ "node",	L_JAVASCRIPT }
		};

		// Go through the list of languages
		for (i = 0; i < NB_SHEBANG_LANGUAGES; ++i)
		{
			if (buf2Test.find(ShebangLangs[i].pattern) != std::string::npos)
			{
				return ShebangLangs[i].lang;
			}
		}

		// Unrecognized shebang (there is always room for improvement ;-)
		return L_TEXT;
	}

	// Are there any other patterns we know off?
	const size_t NB_FIRST_LINE_LANGUAGES = 5;
	FirstLineLanguages languages[NB_FIRST_LINE_LANGUAGES] = {
		{ "<?xml",			L_XML },
		{ "<?php",			L_PHP },
		{ "<html",			L_HTML },
		{ "<!DOCTYPE html",	L_HTML },
		{ "<?",				L_PHP } // MUST be after "<?php" and "<?xml" to get the result as accurate as possible
	};

	for (i = 0; i < NB_FIRST_LINE_LANGUAGES; ++i)
	{
		foundPos = buf2Test.find(languages[i].pattern);
		if (foundPos == 0)
		{
			return languages[i].lang;
		}
	}

	// Unrecognized first line, we assume it is a text file for now
	return L_TEXT;
}

bool FileManager::loadFileData(Document doc, int64_t fileSize, const wchar_t * filename, char* data, Utf8_16_Read * unicodeConvertor, LoadedFileFormat& fileFormat)
{
	// Check file size firstly
	// size/6 is the normal room Scintilla keeps for editing, but here we limit it to 1MiB when loading (maybe we want to load big files without editing them too much)
	int64_t bufferSizeRequested = fileSize + std::min<int64_t>(1LL << 20, fileSize / 6);

	NppAppDefaults& nppParams = nppAppDefaults(); // NppParameters::getInstance()

	if (bufferSizeRequested > INT_MAX)
	{
		// The reference's 32-bit abort (archType() == IMAGE_FILE_MACHINE_I386)
		// is dead on arm64/x86_64 — the x64 huge-file warning branch ports:
		const LargeFileRestriction& lfr = nppParams._largeFileRestriction;
		if (!lfr._suppress2GBWarning)
		{
			const int res = _pNotepadPlus
				? _pNotepadPlus->messageBoxYesNo(
					L"Opening a huge file of 2GB+ could take several minutes.\nDo you want to open it?",
					L"Opening huge file warning")
				: 7; // IDNO — headless: never consent to a 2GB load
			if (res != 6 /*IDYES*/)
			{
				return false;
			}
		}
	}

	// Check if the file is located on a network (Buffer.cpp:2174-2190) —
	// nppPathIsNetworkPath is always false on macOS (no UNC/mapped drives),
	// the branch is kept for shape; the directory probe never runs.
	if (nppPathIsNetworkPath(filename))
	{
		std::wstring dir(filename);
		pathRemoveFileSpec(dir);
		if (!nppDoesDirectoryExist(dir.c_str()))
			return false; // If network ressource is not reachable, we stop here for not having hanging issue
	}

	// _wfopen(filename, L"rb") -> fopen with the UTF-8-encoded path.
	FILE* fp = fopen(wstring2string(filename).c_str(), "rb");

	if (!fp)
		return false;

	//Setup scratchtilla for new filedata
	_pscratchTilla->execute(SCI_SETSTATUS, SC_STATUS_OK); // reset error status
	_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, doc);
	bool ro = _pscratchTilla->execute(SCI_GETREADONLY) != 0;
	if (ro)
	{
		_pscratchTilla->execute(SCI_SETREADONLY, false);
	}
	_pscratchTilla->execute(SCI_CLEARALL);
	_pscratchTilla->execute(SCI_SETUNDOCOLLECTION, false); // disable undocollection while loading a file


	if (fileFormat._language < L_EXTERNAL)
	{
		const char* lexerNameID = nppLangNameInfoArray[fileFormat._language]._lexerID;
		_pscratchTilla->execute(SCI_SETILEXER, 0, reinterpret_cast<sptr_t>(_pscratchTilla->createLexer(lexerNameID)));
	}
	// (L_EXTERNAL branch — external lexers arrive with the config phases (35);
	//  no externalLangList yet, so no lexer is installed meanwhile.)

	if (fileFormat._encoding != -1)
		_pscratchTilla->execute(SCI_SETCODEPAGE, SC_CP_UTF8);

	bool success = true;
	EolType format = EolType::unknown;
	int sciStatus = SC_STATUS_OK;
	// __try/__except (Buffer.cpp:2230-2281) -> try/catch; the throw sites are
	// verbatim, the handler maps the two reported message boxes.
	try
	{
		// First allocate enough memory for the whole file (this will reduce memory copy during loading)
		_pscratchTilla->execute(SCI_ALLOCATE, static_cast<uptr_t>(bufferSizeRequested));
		sciStatus = static_cast<int>(_pscratchTilla->execute(SCI_GETSTATUS));
		if ((sciStatus > SC_STATUS_OK) && (sciStatus < SC_STATUS_WARN_START))
			throw std::runtime_error("Scintilla error");

		if (!copyFileContentToScintilla(_pscratchTilla, fp, data, fileSize, unicodeConvertor, fileFormat, format, sciStatus, DocumentFillPolicy::forEditing()))
			success = false;
	}
	catch (const std::exception&)
	{
		if (sciStatus == SC_STATUS_BADALLOC)
		{
			if (_pNotepadPlus)
				_pNotepadPlus->messageBoxOk(
					L"There is probably not enough contiguous free memory for the file being loaded by Notepad++.",
					L"Exception: File memory allocation failed");
		}
		else if (_pNotepadPlus)
		{
			const std::wstring code = std::to_wstring(sciStatus) + L" (Scintilla)";
			_pNotepadPlus->messageBoxOk(L"An error occurred while loading the file!",
			                            (L"Exception code: " + code).c_str());
		}
		success = false;
	}

	fclose(fp);

	// broadcast the format
	if (format == EolType::unknown)
	{
		const NewDocDefaultSettings& ndds = nppParams._newDoc; // for ndds._format

		fileFormat._eolFormat = ndds._format;

		// for empty files, if the default for new files is UTF8, and "Apply to opened ANSI files" is set, apply it
		// if the system code page is UTF-8, empty files without a forced encoding must be UTF8
		if ((fileSize == 0) && (fileFormat._encoding < 1))
		{
			if ((ndds._unicodeMode == uniUTF8_NoBOM && ndds._openAnsiAsUtf8) || nppIsCurrentSystemCodepageUTF8())
				fileFormat._encoding = SC_CP_UTF8;
		}
	}
	else
	{
		fileFormat._eolFormat = format;
	}


	_pscratchTilla->execute(SCI_EMPTYUNDOBUFFER);
	_pscratchTilla->execute(SCI_SETSAVEPOINT);
	_pscratchTilla->execute(SCI_SETUNDOCOLLECTION, true);

	if (ro)
		_pscratchTilla->execute(SCI_SETREADONLY, true);

	_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, _scratchDocDefault);

	return success;
}

bool FileManager::copyFileContentToScintilla(ScintillaEditView* ingestView, void* fp_, char* data, int64_t fileSize, Utf8_16_Read* unicodeConvertor, LoadedFileFormat& fileFormat, EolType& format, int& sciStatus, const DocumentFillPolicy& policy)
{
	// Buffer.cpp:2317-2445. The reference branches on
	// isCurrentSystemCodepageUTF8(); macOS is always UTF-8, so the
	// "Use Unicode UTF-8 for worldwide language support" branch (2402-2429)
	// is the only live one — documented Tier-3 (see the block comment).
	FILE* fp = static_cast<FILE*>(fp_);

	size_t lenFile = 0;
	size_t lenConvert = 0;	//just in case conversion results in 0, but file not empty
	bool isFirstTime = true;
	int incompleteMultibyteChar = 0;
	bool hasBOM = false;

	do
	{
		lenFile = fread(data + incompleteMultibyteChar, 1, blockSize - incompleteMultibyteChar, fp) + incompleteMultibyteChar;
		if (ferror(fp) != 0)
		{
			return false;
		}

		if (lenFile == 0) break;

		if (isFirstTime)
		{
			const NppAppDefaults& nppParamInst = nppAppDefaults();

			//
			// Detect encoding
			//

			// check if file contain any BOM
			if (Utf8_16_Read::determineEncodingFromBOM((unsigned char*)data, lenFile) != uni8Bit)
			{
				// if file contains any BOM, then encoding will be erased,
				// and the document will be interpreted as UTF
				fileFormat._encoding = -1;
				hasBOM = true;
			}
			else if (fileFormat._encoding == -1)
			{
				if (nppParamInst._detectEncoding && !isAutoDetectEncodingDisabled4Loading)
					fileFormat._encoding = detectCodepage(data, lenFile);
			}

			//
			// Detect programming language
			//

			bool isLargeFile = fileSize >= nppParamInst._largeFileRestriction._largeFileSizeDefInByte;
			if (policy._detectLanguageFromContent && !isLargeFile && fileFormat._language == L_TEXT)
			{
				// check the language du fichier
				fileFormat._language = detectLanguageFromTextBeginning((unsigned char *)data, lenFile);
			}

			isFirstTime = false;
		}


		if (fileFormat._encoding != -1)
		{
			if (fileFormat._encoding == SC_CP_UTF8)
			{
				// Pass through UTF-8 (this does not check validity of characters, thus inserting a multi-byte character in two halfs is working)
				ingestView->execute(SCI_APPENDTEXT, lenFile, reinterpret_cast<sptr_t>(data));
			}
			else
			{
				WcharMbcsConvertor& wmc = WcharMbcsConvertor::getInstance();
				int newDataLen = 0;
				const char* newData = wmc.encode(fileFormat._encoding, SC_CP_UTF8, data, static_cast<int32_t>(lenFile), &newDataLen, &incompleteMultibyteChar);
				ingestView->execute(SCI_APPENDTEXT, newDataLen, reinterpret_cast<sptr_t>(newData));
			}

			if (format == EolType::unknown)
				format = getEOLFormatForm(data, lenFile, EolType::unknown);
		}
		else // (fileFormat._encoding == -1) => encoding not found yet or BOM found
		{
			lenConvert = unicodeConvertor->convert(data, lenFile);

			UniMode uniMode = unicodeConvertor->getEncoding();

			if (hasBOM || // uniUTF8, uni16BE, uni16LE
				uniMode == uni16BE_NoBOM || uniMode == uni16LE_NoBOM || uniMode == uniUTF8_NoBOM || uniMode == uni7Bit)
			{
				if (uniMode == uni7Bit)
					fileFormat._encoding = nppCurrentSystemCodepage(); // 65001 on macOS

				ingestView->execute(SCI_APPENDTEXT, lenConvert, reinterpret_cast<sptr_t>(unicodeConvertor->getNewBuf()));

				if (format == EolType::unknown)
					format = getEOLFormatForm(unicodeConvertor->getNewBuf(), unicodeConvertor->getNewSize(), EolType::unknown);
			}
			else // if (uniMode == uni8Bit) — undetected 8-bit data; macOS has no
				 // ANSI codepage, defaultCodepage() == 65001, so the reference's
				 // WcharMbcsConvertor round trip is the UTF-8 pass through
				 // (with the same cut-multibyte-tail carry).
			{
				WcharMbcsConvertor& wmc = WcharMbcsConvertor::getInstance();
				int newDataLen = 0;
				fileFormat._encoding = nppDefaultCodepage(); // 65001 on macOS

				const char* newData = wmc.encode(fileFormat._encoding, SC_CP_UTF8, data, static_cast<int32_t>(lenFile), &newDataLen, &incompleteMultibyteChar);
				ingestView->execute(SCI_APPENDTEXT, newDataLen, reinterpret_cast<sptr_t>(newData));

				if (format == EolType::unknown)
					format = getEOLFormatForm(data, lenFile, EolType::unknown);
			}
		}

		sciStatus = static_cast<int>(ingestView->execute(SCI_GETSTATUS));
		if ((sciStatus > SC_STATUS_OK) && (sciStatus < SC_STATUS_WARN_START))
			throw std::runtime_error("Scintilla error");

		if (incompleteMultibyteChar != 0)
		{
			// copy bytes to next buffer
			memcpy(data, data + blockSize - incompleteMultibyteChar, incompleteMultibyteChar);
		}
	}
	while (lenFile > 0);

	return true;
}

// ---------------------------------------------------------------------------
// Phase 20 — the save pipeline: FileManager::saveBuffer (Buffer.cpp:1549,
// 8.991). The v8.991 reference has no Buffer::saveFile/"safe save" temp file
// (removed in the 8.x refactor): the target is written in place through
// Utf8_16_Write/POSIX_IO_File. Windows mechanisms and their documented
// macOS counterparts (docs/PLATFORM_MAPPING.md):
//   * GetFullPathName/GetLongPathName("~") -> nppGetFullPathName (lexical);
//     8.3 short names are Tier-4 dropped (APFS has none — "~" is literal).
//   * isWin32NamespacePrefixedFileName ("\\?\") -> Tier-4 dropped.
//   * getDiskFreeSpaceWithTimeout (GetDiskFreeSpaceExW + timeout thread) ->
//     nppGetDiskFreeSpace (statvfs; timeout thread Tier-3 dropped).
//   * hidden/system attribute clear/restore around CREATE_ALWAYS -> Tier-4
//     dropped (macOS has no write-blocking hidden/system attribute; the
//     chmod write bit gates access and surfaces as EACCES below).
//   * Win32_IO_File ADS probe / SetFileTime creation-time restore ->
//     Tier-4 dropped (no ADS; O_TRUNC preserves birth/inode, like the
//     TRUNCATE_EXISTING branch).
//   * ERROR_ACCESS_DENIED -> UAC "runas" elevated save (shared-memory
//     mapping + elevated second instance) -> Tier-4 dropped: macOS has no
//     per-save elevation re-exec; an unwritable target fails with
//     SaveOpenFailed and the app layer reports it (a privileged-helper
//     rewrite is a documented future seam, not a Windows-parity item).
//   * isEndSessionCritical() (logoff/shutdown guard) -> inert pre-Phase 45.
//   * ::DeleteFile(backup) -> ::unlink.
// ---------------------------------------------------------------------------

// The reference's file-scope std::mutex save_mutex (Buffer.cpp:1547).
static std::mutex save_mutex;

SavingStatus FileManager::saveBuffer(BufferID id, const wchar_t* filename, bool isCopy)
{
	std::lock_guard<std::mutex> lock(save_mutex);

	if (nppAppDefaults()._isFullReadOnlySavingForbidden)
	{
		// safety check
		// - this code part can be reached in full-read-only mode e.g. when have opened a previous session
		//   with some dirty (snapshot backed-up) file(s) and use the SaveAll
		// (reference comments kept; the SaveAll path lands with Phase 23)
		return SavingStatus::FullReadOnlySavingForbidden;
	}

	Buffer* buffer = getBufferByID(id);

	const std::wstring fullpath = nppGetFullPathName(filename);

	std::wstring dirDest = fullpath;
	pathRemoveFileSpec(dirDest);

	uint64_t freeBytesForUser = 0;
	if (nppGetDiskFreeSpace(dirDest.c_str(), &freeBytesForUser))
	{
		const int64_t fileSize = buffer->getFileLength();
		if (fileSize >= 0 && fullpath == buffer->getFullPathName())
		{
			// plain Save (not Save As): the current file is overwritten, so
			// its bytes count as free again (reference Buffer.cpp:1591-1595)
			freeBytesForUser += static_cast<uint64_t>(fileSize);
		}
		if (freeBytesForUser < buffer->docLength())
			return SavingStatus::NotEnoughRoom;
	}

	UniMode mode = buffer->getUnicodeMode();
	if (mode == uniUTF8_NoBOM)
		mode = uni8Bit;	//set the mode to ANSI to prevent converter from adding BOM and performing conversions, Scintilla's data can be copied directly

	Utf8_16_Write UnicodeConvertor;
	UnicodeConvertor.setEncoding(mode);
	int encoding = buffer->getEncoding();

	_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, buffer->_doc);	//generate new document

	const size_t lengthDoc = _pscratchTilla->getCurrentDocLen();
	char* buf = reinterpret_cast<char*>(_pscratchTilla->execute(SCI_GETCHARACTERPOINTER));	//to get characters directly from Scintilla buffer

	if (!UnicodeConvertor.openFile(fullpath.c_str()))
	{
		// Reference: isEndSessionCritical() -> SaveOpenFailed ("cannot
		// continue to the UAC-prompt at the Windows logoff/reboot/shutdown
		// time", Buffer.cpp:1629-1634); error != ERROR_ACCESS_DENIED ->
		// SaveOpenFailed; ERROR_ACCESS_DENIED -> elevated UAC save (Tier-4
		// dropped above). Phase 71 makes that flag live, and here its answer
		// is reached by construction: with the UAC road dropped, every open
		// failure (EACCES/EISDIR/EROFS/ENAMETOOLONG/...) — critical session
		// end or not — is the plain SaveOpenFailed path, which is exactly
		// what the reference's gate forces.
		_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, _scratchDocDefault);
		return SavingStatus::SaveOpenFailed;
	}

	bool isWrittenSuccessful = false;

	if (encoding == -1) //no special encoding; can be handled directly by Utf8_16_Write
	{
		isWrittenSuccessful = UnicodeConvertor.writeFile(buf, lengthDoc);
		if (lengthDoc == 0)
			isWrittenSuccessful = true;
	}
	else
	{
		if (lengthDoc == 0)
		{
			isWrittenSuccessful = UnicodeConvertor.writeFile(buf, 0);
		}
		else
		{
			WcharMbcsConvertor& wmc = WcharMbcsConvertor::getInstance();
			size_t grabSize = 0;
			for (size_t i = 0; i < lengthDoc; i += grabSize)
			{
				grabSize = lengthDoc - i;
				if (grabSize > blockSize)
					grabSize = blockSize;

				int newDataLen = 0;
				int incompleteMultibyteChar = 0;
				const char* newData = wmc.encode(SC_CP_UTF8, encoding, buf + i, static_cast<int>(grabSize), &newDataLen, &incompleteMultibyteChar);
				grabSize -= incompleteMultibyteChar;
				isWrittenSuccessful = UnicodeConvertor.writeFile(newData, newDataLen);
			}
		}
	}
	UnicodeConvertor.closeFile();

	// Error, we didn't write the entire document to disk.
	if (!isWrittenSuccessful)
	{
		_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, _scratchDocDefault);
		return SavingStatus::SaveWritingFailed;
	}

	if (isCopy) // "Save a Copy As..." command
	{
		_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, _scratchDocDefault);
		return SavingStatus::SaveOK;	//all done - we don't change the current buffer's path to "fullpath", since it's "Save a Copy As..." action.
	}

	buffer->setFileName(fullpath.c_str());

	// if not a large file and language is normal text (not defined)
	// we may try determine its language from its content
	if (!buffer->isLargeFile() && buffer->_lang == L_TEXT)
	{
		LangType detectedLang = detectLanguageFromTextBeginning(reinterpret_cast<const unsigned char*>(buf), lengthDoc);

		// if a language is detected from the content
		if (detectedLang != L_TEXT)
		{
			buffer->_lang = detectedLang;
			buffer->doNotify(BufferChangeFilename | BufferChangeTimestamp | BufferChangeLanguage);
		}
	}
	buffer->setDirty(false);
	buffer->setUnsync(false);
	buffer->setSavePointDirty(false);
	buffer->setStatus(DOC_REGULAR);
	buffer->checkFileState();

	_pscratchTilla->execute(SCI_SETSAVEPOINT);
	_pscratchTilla->execute(SCI_SETDOCPOINTER, 0, _scratchDocDefault);

	std::wstring backupFilePath = buffer->getBackupFileName();
	if (!backupFilePath.empty())
	{
		// delete backup file
		buffer->setBackupFileName(std::wstring());
		::unlink(wstring2string(backupFilePath).c_str());
	}

	return SavingStatus::SaveOK;
}
