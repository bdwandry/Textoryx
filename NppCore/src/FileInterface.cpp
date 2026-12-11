// FileInterface.cpp — POSIX port of PowerEditor/src/MISC/Common/FileInterface.cpp
// See FileInterface.h for the Windows→macOS mapping table.
#include "FileInterface.h"

#include <cerrno>
#include <cstdio>
#include <cstring>
#include <unistd.h>

POSIX_IO_File::POSIX_IO_File(const wchar_t *fname)
{
	if (fname)
	{
		// Windows reference converts the wide path to UTF-8 for _path and uses
		// CreateFileW(fname, ...). macOS open(2) takes UTF-8 directly; wchar_t is
		// U+32 (UTF-32) on macOS, so encode UTF-32→UTF-8 (standard algorithm,
		// same output as Windows WideCharToMultiByte(CP_UTF8, ...)).
		std::wstring fn(fname);
		_path.clear();
		for (const wchar_t wc : fn)
		{
			const uint32_t cp = static_cast<uint32_t>(wc);
			if (cp < 0x80) {
				_path.push_back(static_cast<char>(cp));
			} else if (cp < 0x800) {
				_path.push_back(static_cast<char>(0xC0 | ((cp >> 6) & 0x1F)));
				_path.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
			} else if (cp < 0x10000) {
				_path.push_back(static_cast<char>(0xE0 | ((cp >> 12) & 0x0F)));
				_path.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
				_path.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
			} else {
				_path.push_back(static_cast<char>(0xF0 | ((cp >> 18) & 0x07)));
				_path.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
				_path.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
				_path.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
			}
		}

		// Win32 CREATE_ALWAYS == O_CREAT | O_TRUNC (see header for why the
		// ADS-probe alternative dispParam=TRUNCATE_EXISTING is not needed).
		// open() takes the UTF-8 path we just encoded into _path.
		_hFile = ::open(_path.c_str(), _accessParam | O_CREAT | O_TRUNC, _modeParam);

		if (_hFile == -1)
			_dwErrorCode = errno; // store (Win32: GetLastError())
	}
}

void POSIX_IO_File::close()
{
	_dwErrorCode = 0; // reset (Win32: NO_ERROR)

	if (isOpened())
	{
		int flushError = 0;
		if (_written)
		{
			// Win32: FlushFileBuffers(_hFile) — commit cache to storage.
			// macOS: fsync(). Windows shows a MessageBox on failure via
			// NppParameters::isEndSessionCritical(); that UI decision belongs to
			// the app layer (Phase 20 save pipeline), which reads this error via
			// getLastErrorCode(). Phase 71: the flag is live, and the app-layer
			// box it gates is the doSave: SaveWritingFailed alert — suppressed
			// during a forced session end exactly like the reference's
			// FileInterface.cpp:102 gate. Semantics (error captured, close
			// proceeds) are ported 1:1.
			if (::fsync(_hFile) != 0)
				flushError = errno;
		}

		_dwErrorCode = flushError; // store possible flushing error 1st

		if (::close(_hFile) != 0)
		{
			if (!flushError)
				_dwErrorCode = errno; // store
		}

		_hFile = -1;
	}
}

bool POSIX_IO_File::write(const void *wbuf, size_t buf_size)
{
	_dwErrorCode = 0; // reset

	if (!isOpened() || (wbuf == nullptr))
		return false;

	// Win32 reference splits >4GB writes because WriteFile takes a DWORD count.
	// write(2) takes size_t, but partial writes must still be looped until the
	// whole buffer lands — the same completion contract the Windows loop has.
	size_t total_bytes_written = 0;
	size_t bytes_left_to_write = buf_size;

	while (bytes_left_to_write > 0)
	{
		const ssize_t written = ::write(_hFile,
		                                static_cast<const char *>(wbuf) + total_bytes_written,
		                                bytes_left_to_write);
		if (written < 0)
		{
			if (errno == EINTR)
				continue; // retry on signal interruption (Win32 WriteFile blocks too)
			_dwErrorCode = errno; // store
			return false;
		}
		total_bytes_written += static_cast<size_t>(written);
		bytes_left_to_write -= static_cast<size_t>(written);
	}

	_written = true;

	return (total_bytes_written == buf_size);
}
