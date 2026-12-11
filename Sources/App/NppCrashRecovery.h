// NppCrashRecovery.h — the exception tail of the message loop (Phase 71).
//
// Windows reference: PowerEditor/src/winmain.cpp:388-407 (doException),
// :996-1060 (Win32Exception::installHandler + MiniDumper + the five catch
// clauses around the message loop), PowerEditor/src/Notepad_plus.cpp:6670-6702
// (emergency + dumpFiles, "ONLY CALL IN CASE OF EMERGENCY: EXCEPTION").
//
// The reference's shape: the message loop sits inside a try block, and each
// of its five catch clauses says what the exception was, then runs
// doException() — which removes the crash handler (so the handler itself can
// never crash), asks the user to expect data loss, dumps every dirty buffer
// into <temp>\Notepad++ RECOV as File%03d[_utf8].dump, and reports success
// or failure. Then the process ends.
//
// The port keeps that road with the platform's own crash plumbing:
//
//   Tier-2  the catch clauses. Windows raises C++/SEH exceptions into the
//           message loop and winmain catches them; on macOS an uncaught
//           Objective-C exception runs the process down (NSSetUncaught-
//           ExceptionHandler, then abort), and an uncaught C++ exception
//           reaches std::terminate (std::set_terminate, then abort). The two
//           handlers are the port's catch family: the terminate handler
//           rethrows and runs the reference's five clauses verbatim (int,
//           std::runtime_error, std::exception, ... — Win32Exception itself
//           is Tier-4, the SEH-to-C++ shim this mapping replaces), and the
//           ObjC handler answers the reference's catch(...) tail with the
//           exception's own name and reason attached the way the reference's
//           Win32Exception box attaches its code/type/address.
//   Tier-2  the recovery boxes. ::MessageBox(hwnd, …) → NSAlert runModal on
//           the main thread (the port's universal MessageBox mapping). The
//           texts, titles and icons are verbatim.
//   Tier-2  GetTempPath() + "\\Notepad++ RECOV" → confstr(_CS_DARWIN_USER_-
//           TEMP_DIR) + "/Notepad++ RECOV" — the per-user temp directory,
//           which is what GetTempPath answers on Windows (and what
//           NSTemporaryDirectory wraps).
//   Tier-4  MiniDumper. The reference's own comment calls it "for debugging
//           purposes"; on macOS the OS writes its own crash report (.ips)
//           when the process aborts, and a signal handler that walked
//           Scintilla structures would be the second crash, not the report.
//   Tier-2  what happens after: the reference's catch clauses continue —
//           return from wWinMain, the exit-time updater road runs under
//           !isException. Here the process aborts inside the run loop, so
//           the exit tail is never reached — the same net effect as the
//           reference's isException gate, arrived at by construction (see
//           the comment in main.mm).
//
// Copyright (C)2026 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>

namespace nppcrash
{

// winmain.cpp:397-398 — `tmpDir + L"\\Notepad++ RECOV"` (the reference builds
// it inline in doException; the suite and the QA harness ask for it here).
std::wstring recoveryDir();

// Notepad_plus.cpp:6677-6702 — `dumpFiles(outdir, fileprefix)`, verbatim:
// every dirty buffer is saved as <outdir>/<fileprefix>%03d[_utf8].dump
// (the index is the buffer's index in MainFileManager, the _utf8 suffix
// marks a non-8-bit buffer), and the answer is `somethingsaved ||
// !somedirty` — "something landed, or there was nothing to lose", so a
// second call with nothing dirty answers true. Saved documents are skipped.
// The dump is DESTRUCTIVE (the reference's own warning): saveBuffer is called
// with its default isCopy=false, so each dirty buffer is renamed to its dump
// path and its dirty flag cleared — the reference keeps this, and so does the
// port (the process is about to die anyway, and this is the road the
// reference's crash tail runs). It does NOT create outdir — only emergency
// does (the reference's dumpFiles assumes emergency made the directory).
bool dumpFiles(const wchar_t* outdir, const wchar_t* fileprefix);

// Notepad_plus.cpp:6670-6675 — `emergency(dir)`: create the directory
// (CreateDirectory → mkdir, Tier-3) and dump into it.
bool emergency(const std::wstring& emergencySavedDir);

// winmain.cpp:388-407 — `doException()`: remove the handlers, the "Recovery
// initiating" box, the dump into <temp>/Notepad++ RECOV, then the success or
// failure box with the directory in the text. All five strings verbatim.
void doException();

// winmain.cpp:998-999 — `Win32Exception::installHandler()` + `MiniDumper`.
// The two handler installs above, called from main.mm right before the run
// loop, exactly where the reference installs its pair right before the try.
void install();

} // namespace nppcrash
