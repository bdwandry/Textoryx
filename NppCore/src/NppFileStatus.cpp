// NppFileStatus.cpp — see NppFileStatus.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#include "NppFileStatus.h"

#include "NppCommon.h" // wstring2string

#include <sys/stat.h>
#include <sys/statvfs.h>
#include <unistd.h>

#include <cerrno>
#include <clocale>
#include <cstdio>
#include <ctime>

namespace
{
	// 100-ns intervals between 1601-01-01 (FILETIME epoch) and 1970-01-01
	// (Unix epoch) — same constant as the Windows Buffer.cpp anonymous helper.
	static constexpr uint64_t EPOCH_DIFF = 116444736000000000ULL;

	NppFileTime fileTimeFromTimespec(const struct timespec& ts)
	{
		NppFileTime ft;
		ft._100nsSince1601 = static_cast<uint64_t>(ts.tv_sec) * 10000000ULL
		                   + EPOCH_DIFF
		                   + static_cast<uint64_t>(ts.tv_nsec) / 100ULL;
		return ft;
	}
}

int nppCompareFileTime(const NppFileTime& a, const NppFileTime& b)
{
	if (a._100nsSince1601 < b._100nsSince1601) return -1;
	if (a._100nsSince1601 > b._100nsSince1601) return 1;
	return 0;
}

NppFileTime nppFileTimeNow()
{
	struct timespec ts{};
	::clock_gettime(CLOCK_REALTIME, &ts);
	return fileTimeFromTimespec(ts);
}

std::wstring nppFileTimeToLocaleString(const NppFileTime& ft)
{
	if (ft._100nsSince1601 == 0)
		return std::wstring();

	// FILETIME -> time_t (seconds) -> local broken-down time, then the C
	// library's locale date/time formats (GetDateFormat/GetTimeFormat
	// counterpart; documented in NppFileStatus.h).
	const time_t secs = static_cast<time_t>(ft._100nsSince1601 / 10000000ULL - EPOCH_DIFF / 10000000ULL);
	struct tm tmLocal{};
	::localtime_r(&secs, &tmLocal);

	char buf[256] = { '\0' };
	::strftime(buf, sizeof(buf), "%x %X", &tmLocal);
	return string2wstring(buf);
}

// Common.cpp:2487 fileTimeToYMD — verbatim arithmetic (year*10000 +
// month*100 + day of the local date). Tier-3: FILETIME -> time_t ->
// localtime_r replaces FileTimeToSystemTime + SystemTimeToTzSpecificLocalTime
// (same local wall-clock date); the Win32 failure branch (a FILETIME outside
// the SYSTEMTIME range) is reproduced by the MAXFILETIME bound.
bool nppFileTimeToYMD(const NppFileTime& ft, int& yyyymmdd)
{
	static constexpr uint64_t MAXFILETIME = 2650467743999999999ULL; // 30827-12-31
	if (ft._100nsSince1601 > MAXFILETIME)
		return false;

	const time_t secs = static_cast<time_t>(ft._100nsSince1601 / 10000000ULL - EPOCH_DIFF / 10000000ULL);
	struct tm tmLocal{};
	if (!::localtime_r(&secs, &tmLocal))
		return false;

	yyyymmdd = ((tmLocal.tm_year + 1900) * 10000) + ((tmLocal.tm_mon + 1) * 100) + tmLocal.tm_mday;
	return true;
}

bool nppGetFileAttributesEx(const wchar_t* filePath, NppFileAttributeData& fileAttr)
{
	const std::string path = wstring2string(filePath);
	if (path.empty())
		return false;

	struct stat st{};
	if (::stat(path.c_str(), &st) != 0)
	{
		// Windows: GetFileAttributesExW fails (FALSE) and the caller-supplied
		// struct keeps its INVALID_FILE_ATTRIBUTES sentinel.
		return false;
	}

	fileAttr.nFileSize = static_cast<int64_t>(st.st_size);
	fileAttr.ftLastWriteTime  = fileTimeFromTimespec(st.st_mtimespec);
	fileAttr.ftLastAccessTime = fileTimeFromTimespec(st.st_atimespec);
	fileAttr.ftCreationTime   = fileTimeFromTimespec(st.st_birthtimespec); // macOS tracks birth time

	uint32_t attrs = 0;
	if (S_ISDIR(st.st_mode))
		attrs |= NPP_FILE_ATTRIBUTE_DIRECTORY;
	if (::access(path.c_str(), W_OK) != 0) // not writable -> read-only bit
		attrs |= NPP_FILE_ATTRIBUTE_READONLY;
	fileAttr.dwFileAttributes = attrs;

	return true;
}

bool nppGetDiskFreeSpace(const wchar_t* dirPath, uint64_t* freeBytesOut)
{
	const std::string path = wstring2string(dirPath);
	if (path.empty())
		return false;

	struct statvfs vfs{};
	if (::statvfs(path.c_str(), &vfs) != 0)
	{
		// Windows: GetDiskFreeSpaceExW returns FALSE (e.g. the directory
		// does not exist) and FileManager::saveBuffer skips the space check.
		return false;
	}

	if (freeBytesOut)
		*freeBytesOut = static_cast<uint64_t>(vfs.f_bavail) * static_cast<uint64_t>(vfs.f_frsize);
	return true;
}
