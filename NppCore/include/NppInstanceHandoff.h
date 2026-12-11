// NppInstanceHandoff.h — single instance, and the second instance's handoff to
// the first (winmain.cpp:723-972 + NppBigSwitch.cpp:876-966), Phase 68.
//
// Windows behaviour this models, in the reference's own order:
//
//   1. `CreateMutex(NULL, FALSE, L"nppInstance")` at winmain.cpp:723-727, before
//      anything else happens. `ERROR_ALREADY_EXISTS` means "someone is already
//      here" and sets `TheFirstOne = false`. The name has no `Global\` or
//      `Session\` prefix, so it is one instance per logon session — not per
//      settings directory, not per document.
//   2. The command line is parsed (NppCmdLine.h), and `-multiInst` /
//      `-export=functionList` / `-quickPrint` / the notepad-style flag / the
//      Preferences ▸ Multi-Instance "multiple instances" choice can all force
//      this process to become its own instance instead (winmain.cpp:846-869).
//   3. Otherwise, if the first instance is not us (winmain.cpp:892-972): find the
//      first instance's window (`FindWindow`, retried 5 × 100 ms), restore it
//      (`NPPM_INTERNAL_RESTOREFROMMINIMIZED`, then `IsZoomed`/`IsIconic`), bring
//      it to the front, and if there are files to open (or a `-pluginMessage=`)
//      send three `WM_COPYDATA` messages in this order:
//        COPYDATA_PARAMS      (0) — the CmdLineParamsDTO
//        COPYDATA_FULL_CMDLINE(3) — the raw command line, wchar_t[]
//        COPYDATA_FILENAMESW  (2) — the quoted file list, wchar_t[]
//      then `return 0`. The second process never creates a window.
//   4. The receiver (NppBigSwitch.cpp:876-966) rejects the payload unless the
//      sender is another instance of the same binary (`isSenderTrusted`), then
//      proves the bytes are what the sender meant by a SHA-256 challenge: it
//      hashes (dwData, cbData, bytes), sends the digest back as
//      NPP_COPYDATA_CONFIRM, and waits 1000 ms for the sender's window procedure
//      to answer NPP_CONFIRM_MAGIC for that exact digest. No answer, no dispatch.
//      (That handshake is the reference's anti-spoofing layer; the values are
//      Common.h:355-357 and Common.cpp:2633-2651.)
//
// The macOS mapping (docs/PLATFORM_MAPPING.md, "Single instance"):
//
//   Windows                                     macOS port
//   CreateMutex(L"nppInstance") + the last-error
//                                 ->            flock(LOCK_EX|LOCK_NB) on
//                                               <appSupport>/nppInstance.lock
//   FindWindow + SendMessage       ->            connect() to
//                                               <appSupport>/nppInstance.sock
//   WM_COPYDATA (synchronous, on the
//   receiver's message loop)       ->            one framed message on that
//                                               socket, dispatched from a
//                                               CFSocket run-loop source on the
//                                               MAIN thread — the same thread
//                                               guarantee that makes
//                                               processOpenFiles safe on Windows
//   isSenderTrusted: GetWindowThreadProcessId
//   + OpenProcess + token integrity
//   >= Medium + the module path      ->          LOCAL_PEERCRED (pid + uid) +
//                                               proc_pidpath == our own
//                                               executable path
//   SendMessageTimeout(1000) + the
//   digest reply                    ->            the same digest challenge,
//                                               reply frame + ack frame, with a
//                                               1000 ms poll
//
// Two deliberate differences, both documented:
//   * The lock lives in the user's Application Support folder, NOT in
//     `<userPath>`: the reference's mutex is independent of the settings
//     directory, and `-settingsDir=` must not change who counts as "already
//     running" (on Windows a second instance with a different settings dir still
//     hands its files to the first one). NPP_QA_INSTANCE_DIR overrides the
//     folder for QA runs only — see the harness note in the .cpp.
//   * A socket path longer than `sun_path` (104 bytes) cannot be bound; the port
//     then falls back to a fixed name under the system temporary directory,
//     derived from a digest of the intended path (so it is still the same socket
//     for the same folder, and still not reachable by another user).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <array>
#include <cstdint>
#include <functional>
#include <string>
#include <vector>

#include "NppConstants.h"   // NppDockPoint etc. (and the header's own contract)

// ---------------------------------------------------------------------------
// The payload tags (NppConstants.h:281-285, verbatim values). The reference's
// enum is unscoped with explicit numbers and COPYDATA_FILENAMES is the retired
// ANSI one — kept in the list so the numbers stay the reference's.
// ---------------------------------------------------------------------------
enum CopyDataKind
{
	COPYDATA_PARAMS = 0,
	COPYDATA_FILENAMES = 1,      // the retired ANSI variant (never sent by this version)
	COPYDATA_FILENAMESW = 2,
	COPYDATA_FULL_CMDLINE = 3,

	// PORT TAG (Tier-2, not a reference number). winmain.cpp:905-921 restores and
	// foregrounds the first instance's window with direct calls —
	// NPPM_INTERNAL_RESTOREFROMMINIMIZED, IsZoomed, IsIconic, SetForegroundWindow —
	// which is exactly what a macOS process cannot do to another process's window.
	// So the sender asks for it and the receiver performs the same three steps on
	// itself (-restoreForHandoff). The value is the first free one after the
	// reference's four; the reference's receiver has no branch for it, and the
	// port's tray half is Tier-4 with the tray itself (Phase 70).
	COPYDATA_RESTORE = 4
};

// Common.h:355-357 — the digest challenge's tag and magic, verbatim.
constexpr uint64_t NPP_COPYDATA_CONFIRM = 0x4E50C0DE;   // must differ from the COPYDATA_* values
constexpr int64_t  NPP_CONFIRM_MAGIC    = 0x4E504F4B;   // "yes, I sent exactly that"; TRUE/1 is not accepted as a yes

// Common.h:358 — SHA-256, 32 bytes.
using NppDigest = std::array<uint8_t, 32>;

// Common.cpp:2633-2651 — SHA-256 over (dwData, cbData, bytes), which binds the
// message type and the length as well as the content: a sender cannot be talked
// into confirming a different message than the one it sent, and a truncated
// payload hashes differently. The port's digest is CommonCrypto's CC_SHA256,
// byte-identical to the reference's bundled sha-256.cpp (the same pairing the
// Tools ▸ MD5/SHA dialogs already rely on since Phase 34).
bool nppCopyDataDigest(uint64_t dwData, const void* data, uint32_t cb, NppDigest& out);

// The identity check: does the peer of this socket run the same executable as we
// do, as another process, as the same user? (isSenderTrusted's three questions,
// ported: another process, an acceptable trust level, the same module path.)
// Declared here because NppInstanceServer's default policy is exactly this.
bool nppPeerIsSameBinary(int connFd);

// This executable's path, resolved (the reference's module path, which
// isSenderTrusted compares against the sender's).
std::string nppSelfExecutablePath();

// ---------------------------------------------------------------------------
// One message on the wire: a tag plus its raw bytes. The three handoff messages
// are built exactly as winmain.cpp:937-952 builds the COPYDATASTRUCTs — the DTO
// by value, the two strings as wchar_t[] including the terminating NUL, and
// cbData = (length + 1) * sizeof(wchar_t).
// ---------------------------------------------------------------------------
struct NppHandoffMessage
{
	uint64_t _tag = COPYDATA_PARAMS;
	std::vector<uint8_t> _data;

	static NppHandoffMessage fromWideString(uint64_t tag, const std::wstring& text);
	// A four-byte payload — the shape COPYDATA_RESTORE uses (the reference's
	// restore carries no data either; its NPPM_INTERNAL_RESTOREFROMMINIMIZED passes
	// 0/0 and answers "were you in the tray").
	static NppHandoffMessage fromU32(uint64_t tag, uint32_t value);
	template <typename Pod>
	static NppHandoffMessage fromPod(uint64_t tag, const Pod& pod);
};

// ---------------------------------------------------------------------------
// The mutex (winmain.cpp:723-727). Held for the process's lifetime; flock is
// released by the kernel when the process dies, which is the same guarantee
// CreateMutex gives for an abandoned mutex.
// ---------------------------------------------------------------------------
class NppInstanceLock
{
public:
	NppInstanceLock() = default;
	~NppInstanceLock();
	NppInstanceLock(const NppInstanceLock&) = delete;
	NppInstanceLock& operator=(const NppInstanceLock&) = delete;

	// Creates the file if needed and takes LOCK_EX|LOCK_NB. Returns TRUE when
	// this process is the first one (the reference's `TheFirstOne`), FALSE when
	// the lock was already held (its ERROR_ALREADY_EXISTS). A failure to create
	// or lock at all (an unwritable folder) also answers FALSE for the *mutex*
	// question but leaves the reason in `errorText()` — the reference has no such
	// branch: CreateMutex simply succeeds for the first caller.
	bool acquire(const std::wstring& instanceDir, std::string* errorText = nullptr);

	bool isHeld() const { return _fd >= 0; }
	void release();

private:
	int _fd = -1;
};

// ---------------------------------------------------------------------------
// The receiver (the first instance). start() binds the socket, listens, and
// attaches it to the MAIN run loop; every complete, confirmed message is handed
// to the callback on that thread, in the order the sender sent them, exactly as
// WM_COPYDATA arrives on the reference's message loop.
// ---------------------------------------------------------------------------
class NppInstanceServer
{
public:
	using PayloadHandler = std::function<void (uint64_t tag, const std::vector<uint8_t>& payload)>;

	bool start(const std::wstring& instanceDir, PayloadHandler handler);
	void stop();

	bool isRunning() const { return _listenFd >= 0; }

	// Where the socket actually is (for the suite's diagnostics and for the
	// sun_path fallback above).
	const std::string& socketPath() const { return _socketPath; }

	// Counters the suite asserts on (they are the port's own instrumentation,
	// like the reference's g_pendingIpcDigests is): messages accepted, messages
	// rejected by the trust check, and messages dropped by the digest handshake.
	size_t nbDelivered() const { return _nbDelivered; }
	size_t nbRejectedUntrusted() const { return _nbRejectedUntrusted; }
	size_t nbDroppedUnconfirmed() const { return _nbDroppedUnconfirmed; }

	// The accept loop needs these two; they are public for that reason only.
	int listenFdForAccept() const { return _listenFd; }
	void handleConnectionPublic(int connFd) { handleConnection(connFd); }

	// The one instance the port has (the process is either the first instance or
	// a short-lived second one). nppInstanceServer() below is the spelling the
	// rest of the port uses.
	static NppInstanceServer& instance();

	// PORT SEAM: the identity check, split out so the suite can prove both
	// halves — the real one (a peer that is the same binary) and a forged peer
	// (a different binary, or this same process, both rejected). Defaults to
	// nppPeerIsSameBinary(); a test may replace it to drive the protocol over a
	// socketpair() (which has no peer pid at all) or to force a rejection.
	using TrustPredicate = std::function<bool (int connFd)>;
	void setTrustPredicate(TrustPredicate predicate) { _trust = std::move(predicate); }

	// PORT SEAM: the delivery callback, for the same reason as above — the suite
	// drives the protocol over a socketpair() and must record what arrived instead
	// of acting on it (a test's COPYDATA_FILENAMESW must not open files in the
	// user's window). Both halves are here because swapping the handler on the one
	// server the process has means putting the real one back afterwards.
	PayloadHandler payloadHandler() const { return _handler; }
	void setPayloadHandler(PayloadHandler handler) { _handler = std::move(handler); }

	// Test/QA seam: an already-connected socket to serve (the suite drives the
	// protocol without a second process). Handles it to completion, then closes it.
	bool serveOneConnectionForTest(int connFd);

private:
	NppInstanceServer() = default;
	~NppInstanceServer();
	NppInstanceServer(const NppInstanceServer&) = delete;
	NppInstanceServer& operator=(const NppInstanceServer&) = delete;

	bool _peerTrusted(int connFd) const
	{
		return _trust ? _trust(connFd) : nppPeerIsSameBinary(connFd);
	}

	int _listenFd = -1;
	void* _cfSocket = nullptr;      // CFSocketRef (kept opaque so the header stays C++)
	void* _runLoopSource = nullptr; // CFRunLoopSourceRef
	std::string _socketPath;
	std::string _instanceDir;
	PayloadHandler _handler;
	TrustPredicate _trust;
	size_t _nbDelivered = 0;
	size_t _nbRejectedUntrusted = 0;
	size_t _nbDroppedUnconfirmed = 0;

	bool handleConnection(int connFd);
};

// The process-wide receiver (the port has exactly one first instance per
// process). main.mm/AppDelegate own its lifetime through these.
NppInstanceServer& nppInstanceServer();

// ---------------------------------------------------------------------------
// The sender (the second instance). winmain.cpp:892-972's client side:
// retry the connect 5 times with 100 ms between attempts (the reference's
// FindWindow loop), then send the messages in order. Answers TRUE when the
// first instance took the payload — the caller then exits, as the reference does
// with `return 0`.
//
// The restore-and-foreground step (the reference's
// NPPM_INTERNAL_RESTOREFROMMINIMIZED + IsZoomed + IsIconic +
// SetForegroundWindow) is NOT in here: it belongs to the receiver (it is the
// first instance touching its own window), and the port delivers it as the
// first thing the server does when a handoff arrives, because the sender cannot
// reach another process's windows. `restoreRequest` carries that intent so the
// receiver can distinguish "wake up and open these" from a bare
// applicationShouldHandleReopen:.
// ---------------------------------------------------------------------------
bool nppSendToFirstInstance(const std::wstring& instanceDir,
                            const std::vector<NppHandoffMessage>& messages,
                            std::string* reason = nullptr);

// The folder the lock and socket live in: NPP_QA_INSTANCE_DIR when set (QA
// isolation), otherwise the user's Application Support directory — the port's
// stable per-login location, deliberately independent of -settingsDir= (see the
// header). A run that skips the self-test (NPP_QA_SKIP_SELFTEST, the marker of the
// port's whole QA harness) without naming a folder gets a private one under the
// temporary directory instead, so a harness process can neither hand its files to
// the user's running instance nor steal the lock from it. Returns an empty string
// when the folder cannot be created.
std::wstring nppInstanceDir();

// A payload that is meant to be a wchar_t[] (COPYDATA_FILENAMESW and
// COPYDATA_FULL_CMDLINE). Answers false for the reference's malformed case —
// "if (stringLen >= maxChars) ... Malformed or malicious input: drop/reject the
// message" (NppBigSwitch.cpp:943-951): the bytes must contain their terminating
// NUL inside cbData. Nothing past that NUL is read, and the NUL itself is not part
// of the returned string.
bool nppWideStringFromPayload(const std::vector<uint8_t>& payload, std::wstring& out);
