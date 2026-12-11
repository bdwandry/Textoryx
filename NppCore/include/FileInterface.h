// FileInterface.h — POSIX port of PowerEditor/src/MISC/Common/FileInterface.h
//
// Windows reference: `Win32_IO_File` — a thin wrapper over CreateFileW /
// WriteFile / FlushFileBuffers / CloseHandle used by Utf8_16_Write (and later
// NppIO) for all file writing.
//
// macOS port: `POSIX_IO_File` — identical interface and semantics, implemented
// with open(2) / write(2) / fsync(2) / close(2).
//
// Windows-only behaviours in the reference constructor and their macOS mapping:
//   • CREATE_ALWAYS vs TRUNCATE_EXISTING chosen by Alternate-Data-Stream probe
//       → macOS has no ADS; O_CREAT | O_TRUNC is always the CREATE_ALWAYS
//         equivalent, so the probe is dropped (documented, no logic change).
//   • PathIsNetworkPath + timeout guard (network-hang workaround)
//       → no Win32 hang class on macOS; dropped (documented).
//   • SetFileTime/SetFileAttributes restore-after-create
//       → no creation-date-destroyed-by-create semantics on APFS create path;
//         dropped (documented).
//   • GetLastError() error codes
//       → errno, stored in _dwErrorCode.
//
// Everything else (write-until-complete loop, flush-on-close, error capture
// order, non-copyable, close-on-destruct) is a 1:1 port.
#pragma once

#include <string>
#include <cstdint>
#include "NppBaseTypes.h"

#include <fcntl.h>

// Win32 error-space constant used by the ported Utf8_16/file code.
#ifndef NO_ERROR
#define NO_ERROR 0
#endif

class POSIX_IO_File final
{
public:
	explicit POSIX_IO_File(const wchar_t *fname);

	POSIX_IO_File() = delete;
	POSIX_IO_File(const POSIX_IO_File&) = delete;
	POSIX_IO_File& operator=(const POSIX_IO_File&) = delete;

	~POSIX_IO_File() {
		close();
	}

	bool isOpened() const {
		return (_hFile != -1);
	}

	void close();

	bool write(const void *wbuf, size_t buf_size);

	bool writeStr(const std::string& str) {
		return write(str.c_str(), str.length());
	}

	bool writeStr(const char *str, size_t length) {
		return write(str, length);
	}

	DWORD getLastErrorCode() const {
		return _dwErrorCode;
	}

private:
	int		_hFile		{-1};          // POSIX fd; -1 == not open (Win32: INVALID_HANDLE_VALUE)
	bool	_written	{false};
	std::string _path;                  // UTF-8 path (same as Windows port)

	const int _accessParam  { O_RDWR }; // Win32: GENERIC_READ | GENERIC_WRITE
	const mode_t _modeParam { S_IRUSR | S_IWUSR | S_IRGRP | S_IROTH }; // ~ FILE_ATTRIBUTE_NORMAL

	DWORD _dwErrorCode{ 0 };            // errno value; 0 == no error (Win32: NO_ERROR)
};
