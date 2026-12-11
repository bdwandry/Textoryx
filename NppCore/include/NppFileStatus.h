// NppFileStatus.h — portable file-attribute/timestamp layer for the ported
// file-state logic (Buffer::checkFileState / updateTimeStamp / reload /
// getFileLength / getFileTime), replacing the Win32 pair
// WIN32_FILE_ATTRIBUTE_DATA + GetFileAttributesEx(WithTimeout)
// (Windows: Buffer.cpp + Common.h:267).
//
// TIMESTAMP REPRESENTATION: Windows FILETIME is a 64-bit count of
// 100-nanosecond intervals since 1601-01-01 (UTC). The port keeps *exactly*
// that representation (NppFileTime) so the comparison logic ports verbatim
// (CompareFileTime -> nppCompareFileTime) and session.xml timestamp values
// stay byte-compatible with the Windows format (session file interchange is
// a project constraint, PHASE_LOG "Same data formats").
//
// The Windows helper getFileAttributesExWithTimeout() wraps GetFileAttributesEx
// in a worker thread with a timeout purely because network-drive access can
// hang the Win32 API indefinitely; POSIX stat() has no equivalent failure
// mode, so the port is the direct call (documented Tier-3 simplification —
// the bWorkerThreadTerminated logging branch it feeds is inert: the network
// issue log flag is off by default and network drives do not exist here).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <cstdint>
#include <string>

// FILETIME equivalent: 100-ns ticks since 1601-01-01 UTC. 0 == "no timestamp"
// (matches the Windows member-init `_timeStamp = {}` usage).
struct NppFileTime
{
	uint64_t _100nsSince1601 = 0;

	bool operator==(const NppFileTime& rhs) const { return _100nsSince1601 == rhs._100nsSince1601; }
	bool operator!=(const NppFileTime& rhs) const { return _100nsSince1601 != rhs._100nsSince1601; }
};

// kernel32 CompareFileTime semantics: -1 lpFile1 < lpFile2, 0 equal, +1 greater.
int nppCompareFileTime(const NppFileTime& a, const NppFileTime& b);

// GetSystemTimeAsFileTime equivalent.
NppFileTime nppFileTimeNow();

// Format for display (Buffer::getTimeString): Windows GetDateFormat +
// GetTimeFormat with the locale's default short date/time patterns ->
// strftime("%x %X") in the C locale environment (documented Tier-3: locale
// source differs, both yield the user's locale date + time).
std::wstring nppFileTimeToLocaleString(const NppFileTime& ft);

// Common.cpp:2487 fileTimeToYMD — local-time YYYYMMDD integer of a FILETIME
// (Parameters.cpp:2240 compares the *.model.xml mtime date against the
// modelFileLastModifiedDate attribute in the user XMLs — Phase 35). Tier-3:
// FileTimeToSystemTime + SystemTimeToTzSpecificLocalTime -> time_t +
// localtime_r (same wall-clock result, no Win32 tz API).
bool nppFileTimeToYMD(const NppFileTime& ft, int& yyyymmdd);

// GetDiskFreeSpaceExW(FreeBytesAvailableToCaller) equivalent (Phase 20,
// FileManager::saveBuffer's space pre-check Buffer.cpp:1584-1599): statvfs()
// of the containing directory, f_bavail * f_frsize. The reference wraps the
// call in a DEFAULT_MILLISEC-timeout worker thread (Common.cpp:2141) because
// SMB/CIFS shares can hang the Win32 API; macOS I/O on mounted volumes is
// handled by the kernel's mounted-volume layer and statvfs returns promptly
// (or errors for a dead mount) — the timeout thread is a documented Tier-3
// drop. Returns false when the directory cannot be resolved (the Windows
// failure path — the caller then skips the space check).
bool nppGetDiskFreeSpace(const wchar_t* dirPath, uint64_t* freeBytesOut);

// The subset of dwFileAttributes the ported logic tests (FILE_ATTRIBUTE_*
// names/values kept for grep-ability; NPP_ prefix avoids claiming the Win32
// identifiers).
inline constexpr uint32_t NPP_INVALID_FILE_ATTRIBUTES = 0xFFFFFFFF;      // INVALID_FILE_ATTRIBUTES
inline constexpr uint32_t NPP_FILE_ATTRIBUTE_READONLY  = 0x00000001;     // FILE_ATTRIBUTE_READONLY
inline constexpr uint32_t NPP_FILE_ATTRIBUTE_DIRECTORY = 0x00000010;     // FILE_ATTRIBUTE_DIRECTORY

// WIN32_FILE_ATTRIBUTE_DATA — the fields the ported code reads.
struct NppFileAttributeData
{
	uint32_t dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
	int64_t  nFileSize = -1;
	NppFileTime ftCreationTime{};    // st_birthtimespec (macOS birth time)
	NppFileTime ftLastWriteTime{};   // st_mtimespec
	NppFileTime ftLastAccessTime{};  // st_atimespec
};

// GetFileAttributesEx(GetFileExInfoStandard) equivalent on stat().
// Returns true when the stat() call itself succeeded (the file exists);
// on failure dwFileAttributes stays NPP_INVALID_FILE_ATTRIBUTES, matching
// the Windows sentinel the ported code checks. Read-only = not writable by
// the effective user (access(W_OK)), the POSIX notion of Windows' R/O bit.
bool nppGetFileAttributesEx(const wchar_t* filePath, NppFileAttributeData& fileAttr);

// Common.cpp:2240 doesFileExist / :2247 doesDirectoryExist — attribute check
// minus the directory bit. The Windows milliSec2wait/isTimeoutReached pair
// (network-drive hang guard, getFileAttributesExWithTimeout) is dropped with
// the same documented reasoning as nppGetFileAttributesEx above: macOS stat
// on local and mounted paths does not hang the way a dead SMB/RDP redirect
// can on Windows, so the timeout thread is inert.
inline bool nppDoesFileExist(const wchar_t* filePath)
{
	NppFileAttributeData attributes{};
	attributes.dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
	nppGetFileAttributesEx(filePath, attributes);
	return (attributes.dwFileAttributes != NPP_INVALID_FILE_ATTRIBUTES &&
	        !(attributes.dwFileAttributes & NPP_FILE_ATTRIBUTE_DIRECTORY));
}

inline bool nppDoesDirectoryExist(const wchar_t* dirPath)
{
	NppFileAttributeData attributes{};
	attributes.dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
	nppGetFileAttributesEx(dirPath, attributes);
	return (attributes.dwFileAttributes != NPP_INVALID_FILE_ATTRIBUTES &&
	        (attributes.dwFileAttributes & NPP_FILE_ATTRIBUTE_DIRECTORY));
}

// Phase 23 — FileManager::deleteFile's Tier-2 backend (Buffer.cpp:1191,
// SHFileOperation FO_DELETE + FOF_ALLOWUNDO): move a file to the Finder
// Trash via NSFileManager trashItemAtURL (NppFileOps.mm). Returns false when
// the item could not be trashed (mirrors SHFileOperation != 0).
bool nppTrashFile(const wchar_t* filePath);
