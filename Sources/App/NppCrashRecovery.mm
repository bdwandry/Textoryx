// NppCrashRecovery.mm — the exception tail of the message loop (Phase 71).
// See NppCrashRecovery.h for the Tier map; the line references below are the
// reference's.
//
// Copyright (C)2026 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppCrashRecovery.h"

#import <AppKit/AppKit.h>

#include <atomic>
#include <cstdlib>
#include <cstring>
#include <cwchar>
#include <exception>

#include <sys/param.h>	// MAXPATHLEN
#include <sys/stat.h>	// mkdir
#include <unistd.h>		// confstr

#include "Buffer.h"        // MainFileManager, Buffer, SavingStatus
#include "NppCommon.h"     // string2wstring, wstring2string
#include "NppConstants.h"  // uni8Bit

namespace
{

// The single-recovery claim: the reference removes its crash handler as
// doException()'s first statement ("we don't want corrupt data structures to
// crash the exception handler", winmain.cpp:389), so a second fault runs
// into nothing. The flag is that rule on this side: whoever claims it first
// runs the recovery, every later handler aborts straight away.
bool claimRecovery()
{
	static std::atomic<bool> started{false};
	bool expected = false;
	return started.compare_exchange_strong(expected, true);
}

// The reference's boxes, with the icon it uses: MB_ICONINFORMATION and
// MB_ICONERROR are NSAlert styles (Tier-1), the texts are verbatim, and the
// parent HWND is dropped the way every MessageBox parent is. The UTF-32
// wchar_t text hops through UTF-8 the way every wstring does here
// (wstring2string + stringWithUTF8String — the dispatcher's NppNSStringFromW
// pattern; this file is the only other place that needs it).
void recoveryBox(const wchar_t* text, const wchar_t* title, BOOL isError)
{
	// The handler can run on a non-main thread (a C++ exception from a
	// worker reaches std::terminate there); NSAlert needs the main thread.
	// When the crash is ON the main thread, runModal is exactly what the
	// reference's modal MessageBox does there — its message loop is
	// unwound too, and the catch clauses run modal-less.
	void (^show)(void) = ^{
		NSAlert *alert = [[NSAlert alloc] init];
		alert.messageText = [NSString stringWithUTF8String:wstring2string(std::wstring(title)).c_str()];
		alert.informativeText = [NSString stringWithUTF8String:wstring2string(std::wstring(text)).c_str()];
		[alert addButtonWithTitle:@"OK"];
		alert.alertStyle = isError ? NSAlertStyleCritical : NSAlertStyleInformational;
		[alert runModal];
	};
	if ([NSThread isMainThread])
		show();
	else
		dispatch_sync(dispatch_get_main_queue(), show);
}

// winmain.cpp:392-393 — `GetTempPath(1024, tmpDir); emergencySavedDir =
// tmpDir + L"\\Notepad++ RECOV"`. confstr(_CS_DARWIN_USER_TEMP_DIR) is the
// per-user temp directory GetTempPath answers (the same path
// NSTemporaryDirectory wraps, reached without Foundation); the separator is
// this platform's, the folder name is the reference's.
std::wstring recoveryDir()
{
	char buf[MAXPATHLEN]{};
	const size_t n = ::confstr(_CS_DARWIN_USER_TEMP_DIR, buf, sizeof(buf) - 1);
	std::wstring dir = n > 0 ? string2wstring(std::string(buf)) : std::wstring(L"/tmp");
	if (!dir.empty() && dir.back() != L'/')
		dir += L'/';
	dir += L"Notepad++ RECOV";
	return dir;
}

// doException()'s body without the claim — the handlers hold the claim by
// the time they get here (their own boxes come first, the reference's order:
// the clause box, then doException).
void doExceptionBody()
{
	// Win32Exception::removeHandler() — disable exception handler after
	// exception, we don't want corrupt data structures to crash the
	// exception handler (reference comment, verbatim).
	::NSSetUncaughtExceptionHandler(nil);

	recoveryBox(L"Notepad++ will attempt to save any unsaved data. However, data loss is very likely.",
	            L"Recovery initiating", NO);	// MB_OK | MB_ICONINFORMATION

	const std::wstring emergencySavedDir = recoveryDir();

	const bool res = nppcrash::emergency(emergencySavedDir);
	if (res)
	{
		std::wstring displayText =
			L"Notepad++ was able to successfully recover some unsaved documents, or nothing to be saved could be found.\r\nYou can find the results at :\r\n";
		displayText += emergencySavedDir;
		recoveryBox(displayText.c_str(), L"Recovery success", NO);	// MB_OK | MB_ICONINFORMATION
	}
	else
		recoveryBox(L"Unfortunately, Notepad++ was not able to save your work. We are sorry for any lost data.",
		            L"Recovery failure", YES);	// MB_OK | MB_ICONERROR
}

} // namespace

namespace nppcrash
{

// Notepad_plus.cpp:6677-6702 — dumpFiles, verbatim including the answer
// rule. The wsprintf template L"%s\\%s%03d%s.dump" keeps its shape with the
// platform's separator.
bool dumpFiles(const wchar_t* outdir, const wchar_t* fileprefix)
{
	//start dumping unsaved files to recovery directory (reference comment, verbatim)
	bool somethingsaved = false;
	bool somedirty = false;
	wchar_t savePath[NPP_MAX_PATH] = { '\0' };

	//rescue primary (reference comment, verbatim)
	for (size_t i = 0; i < MainFileManager.getNbBuffers(); ++i)
	{
		Buffer * docbuf = MainFileManager.getBufferByIndex(i);
		if (!docbuf->isDirty())	//skip saved documents (reference comment, verbatim)
			continue;
		else
			somedirty = true;

		const wchar_t * unitext = (docbuf->getUnicodeMode() != uni8Bit) ? L"_utf8" : L"";
		// Tier-2: %ls, not %s — Apple's libc swprintf consumes %s arguments as
		// BYTE strings (each UTF-32 wchar_t then ends at its first NUL byte,
		// so L"File" would print "F") and %ls as wide strings; glibc/Windows
		// wsprintf take %s wide. The produced path is the reference's.
		::swprintf(savePath, NPP_MAX_PATH - 1, L"%ls/%ls%03d%ls.dump", outdir, fileprefix,
		           static_cast<int>(i), unitext);

		const SavingStatus res = MainFileManager.saveBuffer(docbuf->getID(), savePath);

		NSLog(@"p71-dbg: i=%zu dirty=1 res=%d path=%s", i, (int)res,
		      wstring2string(savePath).c_str());	// TEMPORARY DIAGNOSTIC

		somethingsaved |= (res == SaveOK);
	}

	return somethingsaved || !somedirty;
}

// Notepad_plus.cpp:6670-6675 — emergency. CreateDirectory → mkdir (Tier-3);
// an existing directory is the same non-event there and here.
bool emergency(const std::wstring& emergencySavedDir)
{
	::mkdir(wstring2string(emergencySavedDir).c_str(), 0755);
	return dumpFiles(emergencySavedDir.c_str(), L"File");
}

// winmain.cpp:388-407 — doException, verbatim road and verbatim strings.
void doException()
{
	if (!claimRecovery())
		return;
	doExceptionBody();
}

namespace
{

// The terminate road: the reference's catch clauses (winmain.cpp:1021-1059),
// in order, verbatim — reproduced by rethrowing the exception std::terminate
// was called for. Win32Exception's clause is Tier-4: that class exists to
// turn SEH faults into catchable C++ exceptions, and the faults themselves
// are Tier-4 above (the OS writes the .ips).
void terminateHandler()
{
	if (!claimRecovery())
		std::abort();	// second fault mid-recovery: the reference's
						// removed-handler state, this platform's form
	if (std::current_exception() == nullptr)
	{
		// terminate() called with nothing in flight (no reference clause
		// for that — it cannot happen inside its try block; the honest
		// answer is the catch(...) words).
		recoveryBox(L"An exception that we did not yet found its name is just caught",
		            L"Unknown Exception", NO);
	}
	else try
	{
		throw;	// std::terminate is only called with an exception in flight
	}
	catch (int i)
	{
		wchar_t str[50] = L"God Damned Exception:";
		wchar_t code[10];
		::swprintf(code, 9, L"%d", i);
		::wcscat(str, code);
		recoveryBox(str, L"Int Exception", NO);
	}
	catch (std::runtime_error & ex)
	{
		recoveryBox(string2wstring(std::string(ex.what())).c_str(), L"Runtime Exception", NO);
	}
	catch (std::exception & ex)
	{
		recoveryBox(string2wstring(std::string(ex.what())).c_str(), L"General Exception", NO);
	}
	catch (...) // this shouldn't ever have to happen (reference comment, verbatim)
	{
		recoveryBox(L"An exception that we did not yet found its name is just caught",
		            L"Unknown Exception", NO);
	}
	doExceptionBody();
	std::abort();	// the reference returns from wWinMain; here the process
					// ends (the exit-time updater road is gated by
					// isException there and by construction here — see
					// main.mm)
}

// The ObjC road: the reference has no ObjC exception family, and its
// catch(...) is the clause that says "we did not yet find its name" — so
// this is that clause, with the exception's own name and reason attached the
// way the reference's Win32Exception clause attaches code/type/address.
void uncaughtExceptionHandler(NSException *ex)
{
	if (!claimRecovery())
		std::abort();
	const std::string detail = [[NSString stringWithFormat:
		@"An exception that we did not yet found its name is just caught\r\n%@\r\n%@",
		ex.name ?: @"?", ex.reason ?: @"?"] UTF8String] ?: "";
	recoveryBox(string2wstring(detail).c_str(), L"Unknown Exception", NO);
	doExceptionBody();
	// Foundation calls abort() after the handler returns — the crash report
	// (the .ips, MiniDumper's Tier-4 counterpart) is written by the OS.
}

} // namespace

void install()
{
	// winmain.cpp:998 — Win32Exception::installHandler(): the SEH filter
	// that turns OS faults into the catch(...) family. Its port equivalents
	// are the two handlers below; MiniDumper (:999) is Tier-4 (the OS
	// reports aborts itself).
	::NSSetUncaughtExceptionHandler(&uncaughtExceptionHandler);
	::std::set_terminate(&terminateHandler);
}

} // namespace nppcrash
