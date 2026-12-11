// NppInstanceHandoff.cpp — the single-instance engine (winmain.cpp:723-972 +
// NppBigSwitch.cpp:876-966 + Common.cpp:2633-2651), Phase 68. See the header for
// the Windows behaviour each block stands for and for the two documented
// differences (the lock's location and the sun_path fallback).
//
// The wire format is the port's own, because macOS gives no window to message:
//
//   frame = "NPPC" (4 bytes) | tag (uint64, little endian) | cbData (uint32,
//           little endian) | cbData bytes of payload
//
// which is COPYDATASTRUCT's { dwData, lpData, cbData } triple in the same order
// and with the same meaning, including the reference's rule that the payload is
// only ever read as far as cbData goes (NppBigSwitch.cpp:947-957 rejects a
// payload that is not NUL-terminated within cbData — ported below, in the
// receiver's file-name branch). Every message is confirmed by a second frame
// carrying NPP_COPYDATA_CONFIRM + the SHA-256 of the first, and the sender
// answers with a third frame whose tag is NPP_CONFIRM_MAGIC; the reference's
// 1000 ms SendMessageTimeout becomes a 1000 ms poll, and an unconfirmed message
// is dropped rather than dispatched.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
// <libproc.h> (proc_pidpath, the peer's executable path) is part of the full
// Darwin surface rather than the strictly POSIX one, so it has to be requested —
// before every system header, including the ones the port's own headers pull in.
#define _DARWIN_C_FULL 1

#include "NppInstanceHandoff.h"

#include <poll.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/un.h>
#include <fcntl.h>
#include <unistd.h>

#include <libproc.h>

#include <cstdarg>
#include <cstring>
#include <cerrno>
#include <cstdio>
#include <cstdlib>

#include <CoreFoundation/CoreFoundation.h>
#include <CommonCrypto/CommonDigest.h>
#include <mach-o/dyld.h>

#include "NppCommon.h"        // string2wstring / wstring2string
#include "Parameters.h"       // CmdLineParamsDTO (the one POD the handoff carries)

namespace {

// The frame header. The reference's COPYDATASTRUCT is { DWORD cbData,
// ULONG_PTR dwData, VOID* lpData } — the same three facts, in tag/length/payload
// order here because a stream has to say the size before the bytes.
constexpr char kFrameMagic[4] = { 'N', 'P', 'P', 'C' };
constexpr size_t kFrameHeaderSize = sizeof(kFrameMagic) + 8 + 4;

// The reference's timeouts: winmain.cpp:894-898 retries FindWindow 5 times with
// Sleep(100) between attempts; NppBigSwitch.cpp:900-903 waits 1000 ms for the
// confirmation reply.
constexpr int kConnectAttempts = 5;
constexpr int kConnectRetryMs = 100;
constexpr int kConfirmTimeoutMs = 1000;
// A sender that connected but never wrote a frame (or was killed mid-write). The
// reference cannot express this — SendMessage is synchronous and the kernel owns
// the queue — so the port needs a number of its own: longer than the sender's
// whole retry budget, so a slow-but-live sender is never cut off.
constexpr int kFirstFrameTimeoutMs = 5000;
constexpr int kFollowUpFrameTimeoutMs = 2000;

// The largest payload the port will accept. The reference has no explicit cap:
// WM_COPYDATA's size is bounded by the OS (and by the reference's own
// 2048-wchar_t _pluginMessage / MAX_PATH _udlName arrays). 1 MiB is far above
// anything the three message kinds can legitimately hold (a command line of
// 32k arguments at most on macOS) and keeps a hostile peer from making the app
// allocate without bound.
constexpr uint32_t kMaxPayload = 1024 * 1024;

void putU64(uint8_t* p, uint64_t v)
{
	for (int i = 0; i < 8; ++i)
		p[i] = static_cast<uint8_t>((v >> (8 * i)) & 0xFF);
}

void putU32(uint8_t* p, uint32_t v)
{
	for (int i = 0; i < 4; ++i)
		p[i] = static_cast<uint8_t>((v >> (8 * i)) & 0xFF);
}

uint64_t getU64(const uint8_t* p)
{
	uint64_t v = 0;
	for (int i = 0; i < 8; ++i)
		v |= static_cast<uint64_t>(p[i]) << (8 * i);
	return v;
}

uint32_t getU32(const uint8_t* p)
{
	uint32_t v = 0;
	for (int i = 0; i < 4; ++i)
		v |= static_cast<uint32_t>(p[i]) << (8 * i);
	return v;
}

// read()/write() helpers that survive partial transfers and, where the reference
// has a timeout, enforce it.
bool readSome(int fd, void* buf, size_t len, int timeoutMs)
{
	size_t done = 0;
	while (done < len)
	{
		struct pollfd pfd{};
		pfd.fd = fd;
		pfd.events = POLLIN;
		const int pr = ::poll(&pfd, 1, timeoutMs);
		if (pr <= 0)
			return false;

		const ssize_t n = ::read(fd, static_cast<uint8_t*>(buf) + done, len - done);
		if (n == 0)
			return false;              // peer closed: the reference's "no window" answer
		if (n < 0)
		{
			// The accepted descriptor inherits the listening socket's O_NONBLOCK, so
			// a spurious readiness (or a peer that closed between poll and read) can
			// answer EAGAIN/EWOULDBLOCK: go back to poll rather than calling it a
			// failed transfer. EINTR is the reference's own retry case.
			if (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK)
				continue;
			return false;
		}
		done += static_cast<size_t>(n);
	}
	return true;
}

bool writeSome(int fd, const void* buf, size_t len, int timeoutMs)
{
	size_t done = 0;
	while (done < len)
	{
		struct pollfd pfd{};
		pfd.fd = fd;
		pfd.events = POLLOUT;
		const int pr = ::poll(&pfd, 1, timeoutMs);
		if (pr <= 0)
			return false;

		const ssize_t n = ::write(fd, static_cast<const uint8_t*>(buf) + done, len - done);
		if (n < 0)
		{
			if (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK)
				continue;
			return false;
		}
		done += static_cast<size_t>(n);
	}
	return true;
}

bool sendFrame(int fd, uint64_t tag, const void* payload, uint32_t cb, int timeoutMs)
{
	uint8_t header[kFrameHeaderSize];
	std::memcpy(header, kFrameMagic, sizeof(kFrameMagic));
	putU64(header + 4, tag);
	putU32(header + 4 + 8, cb);

	if (!writeSome(fd, header, sizeof(header), timeoutMs))
		return false;
	if (cb == 0)
		return true;
	return writeSome(fd, payload, cb, timeoutMs);
}

bool recvFrame(int fd, uint64_t& tag, std::vector<uint8_t>& payload, int timeoutMs)
{
	uint8_t header[kFrameHeaderSize];
	if (!readSome(fd, header, sizeof(header), timeoutMs))
		return false;
	if (std::memcmp(header, kFrameMagic, sizeof(kFrameMagic)) != 0)
		return false;

	tag = getU64(header + 4);
	const uint32_t cb = getU32(header + 4 + 8);
	if (cb > kMaxPayload)
		return false;

	payload.clear();
	if (cb != 0)
	{
		payload.resize(cb);
		if (!readSome(fd, payload.data(), cb, timeoutMs))
			return false;
	}
	return true;
}

std::string lastSocketError()
{
	return std::string(strerror(errno) ? strerror(errno) : "unknown");
}

// The port's C++ core never logs (all of its diagnostics reach the host through
// return values and the app layer's NSLog), but the handoff is the one place where
// "why did my file not arrive" cannot be answered from the outside: three
// independent checks (identity, framing, digest) can each drop a message silently,
// exactly as they do in the reference (isSenderTrusted, the malformed-payload guard
// and the 1000 ms confirm timeout all simply return without acting). So the core
// grows one opt-in trace, on the same convention as every other QA seam:
// NPP_QA_IPC_DEBUG=1 in the environment makes the four decision points say what
// they decided, to stderr, where the harness reads it. Off by default, the port
// stays as quiet as the reference.
bool nppIpcTraceEnabled()
{
	static const bool enabled = getenv("NPP_QA_IPC_DEBUG") != nullptr;
	return enabled;
}

void nppIpcTrace(const char* fmt, ...)
{
	if (!nppIpcTraceEnabled())
		return;

	va_list ap;
	::va_start(ap, fmt);
	std::fputs("NppIpc: ", stderr);
	std::vfprintf(stderr, fmt, ap);
	std::fputc('\n', stderr);
	::va_end(ap);
}

// The lock file / socket names. The reference's mutex is literally
// L"nppInstance" (winmain.cpp:725); the port keeps that stem for both of its
// files, so a `lsof`/`ls` of the folder says the same thing the Windows kernel
// object name says.
const char* const kLockFileName = "nppInstance.lock";
const char* const kSocketFileName = "nppInstance.sock";

// sun_path is 104 bytes on macOS and the trailing NUL must fit.
bool socketPathFitsSunPath(const std::string& path)
{
	return path.size() + 1 <= sizeof(((struct sockaddr_un*)nullptr)->sun_path);
}

// The sun_path fallback (header): a digest of the intended path, so the same
// folder always maps to the same socket name, and the name is not guessable from
// the folder by another user (who could not connect anyway — the socket is 0600
// and the trust check compares the peer's executable).
std::string fallbackSocketPath(const std::string& intended)
{
	uint8_t digest[32]{};
	::CC_SHA256(intended.data(), CC_LONG(intended.size()), digest);

	char suffix[17]{};
	for (int i = 0; i < 8; ++i)
		std::snprintf(suffix + i * 2, 3, "%02x", digest[i]);

	std::string tmp = getenv("TMPDIR") ? getenv("TMPDIR") : "/tmp";
	if (!tmp.empty() && tmp.back() == '/')
		tmp.pop_back();
	return tmp + "/nppInstance-" + std::to_string(::getuid()) + "-" + suffix + ".sock";
}

// Binds an AF_UNIX stream socket. Removes a stale socket file (the port was
// SIGKILLed: flock is gone but the file is not) — proven stale by the fact that
// nothing accepts a connection to it.
int bindInstanceSocket(const std::string& path)
{
	const int fd = ::socket(AF_UNIX, SOCK_STREAM, 0);
	if (fd < 0)
		return -1;

	struct sockaddr_un addr{};
	addr.sun_family = AF_UNIX;
	if (path.size() + 1 > sizeof(addr.sun_path))
	{
		::close(fd);
		errno = ENAMETOOLONG;
		return -1;
	}
	std::strncpy(addr.sun_path, path.c_str(), sizeof(addr.sun_path) - 1);

	if (::bind(fd, reinterpret_cast<struct sockaddr*>(&addr), sizeof(addr)) != 0)
	{
		if (errno != EADDRINUSE)
		{
			::close(fd);
			return -1;
		}

		// Something is at that path. If it listens, the first instance really is
		// there (the lock says so too); if it does not, the file is a leftover.
		const int probe = ::socket(AF_UNIX, SOCK_STREAM, 0);
		bool live = false;
		if (probe >= 0)
		{
			struct sockaddr_un probeAddr{};
			probeAddr.sun_family = AF_UNIX;
			std::strncpy(probeAddr.sun_path, path.c_str(), sizeof(probeAddr.sun_path) - 1);
			live = ::connect(probe, reinterpret_cast<struct sockaddr*>(&probeAddr),
			                 sizeof(probeAddr)) == 0;
			::close(probe);
		}
		if (live)
		{
			::close(fd);
			errno = EADDRINUSE;
			return -1;
		}
		::unlink(path.c_str());
		if (::bind(fd, reinterpret_cast<struct sockaddr*>(&addr), sizeof(addr)) != 0)
		{
			::close(fd);
			return -1;
		}
	}

	// 0600: the reference's mutex is reachable by any process in the session, but
	// its payload is protected by the trust + digest handshake. A socket file is
	// a filesystem object, so the port restricts it at the filesystem as well —
	// the same answer the handshake would give, one layer earlier.
	::chmod(path.c_str(), S_IRUSR | S_IWUSR);

	if (::listen(fd, 8) != 0)
	{
		::close(fd);
		return -1;
	}

	const int flags = ::fcntl(fd, F_GETFL, 0);
	if (flags >= 0)
		::fcntl(fd, F_SETFL, flags | O_NONBLOCK);

	return fd;
}

void cfsocketReadCallback(CFSocketRef /*s*/, CFSocketCallBackType type,
                          const CFDataRef /*address*/, const void* /*data*/, void* ctx)
{
	if (type != kCFSocketReadCallBack)
		return;
	NppInstanceServer* server = static_cast<NppInstanceServer*>(ctx);
	if (!server || !server->isRunning())
		return;

	// Accept everything that is waiting: a burst of second instances must all be
	// served, not just the first one.
	for (;;)
	{
		const int connFd = ::accept(server->listenFdForAccept(), nullptr, nullptr);
		if (connFd < 0)
			break;
		server->handleConnectionPublic(connFd);
	}
}

} // anonymous namespace

// ---------------------------------------------------------------------------
// nppCopyDataDigest — Common.cpp:2633-2651, verbatim layout ("tag | length |
// data" hashed as one buffer), with the reference's own guard.
// ---------------------------------------------------------------------------
bool nppCopyDataDigest(uint64_t dwData, const void* data, uint32_t cb, NppDigest& out)
{
	if (cb != 0 && data == nullptr)
		return false;

	// CC_SHA256 hashes one contiguous buffer, so build "tag | length | data" first
	const uint64_t tag = dwData;
	const uint32_t len = cb;

	std::vector<uint8_t> buf(sizeof(tag) + sizeof(len) + cb);
	std::memcpy(buf.data(), &tag, sizeof(tag));
	std::memcpy(buf.data() + sizeof(tag), &len, sizeof(len));
	if (cb != 0)
		std::memcpy(buf.data() + sizeof(tag) + sizeof(len), data, cb);

	::CC_SHA256(buf.data(), CC_LONG(buf.size()), out.data());
	return true;
}

// ---------------------------------------------------------------------------
// NppHandoffMessage
// ---------------------------------------------------------------------------
NppHandoffMessage NppHandoffMessage::fromWideString(uint64_t tag, const std::wstring& text)
{
	NppHandoffMessage msg;
	msg._tag = tag;
	// winmain.cpp:944-952: cbData = (length + 1) * sizeof(wchar_t) — the
	// terminating NUL travels with the string, which is what lets the receiver
	// tell a well-formed payload from a truncated one.
	const size_t bytes = (text.length() + 1) * sizeof(wchar_t);
	msg._data.resize(bytes);
	if (!text.empty())
		std::memcpy(msg._data.data(), text.data(), text.length() * sizeof(wchar_t));
	std::memset(msg._data.data() + text.length() * sizeof(wchar_t), 0, sizeof(wchar_t));
	return msg;
}

template <typename Pod>
NppHandoffMessage NppHandoffMessage::fromPod(uint64_t tag, const Pod& pod)
{
	NppHandoffMessage msg;
	msg._tag = tag;
	const uint8_t* first = reinterpret_cast<const uint8_t*>(&pod);
	msg._data.assign(first, first + sizeof(Pod));
	return msg;
}

NppHandoffMessage NppHandoffMessage::fromU32(uint64_t tag, uint32_t value)
{
	return NppHandoffMessage::fromPod<uint32_t>(tag, value);
}

// The DTO is the only POD the handoff sends, and the reference checks its size
// on arrival (NppBigSwitch.cpp:921-924: "make sure the structure is the same"),
// so the instantiation lives here, in the one file that knows both sides.
template NppHandoffMessage NppHandoffMessage::fromPod<CmdLineParamsDTO>(uint64_t, const CmdLineParamsDTO&);

// mkdir -p for the instance folder. The port has no CreateDirectory port in
// NppCommon (nothing else in the core needs one), so the recursion lives here.
static bool nppMakeInstanceDir(const std::string& path)
{
	if (path.empty())
		return false;

	std::string built;
	size_t i = 0;
	if (path[0] == '/')
		built = '/';

	for (;;)
	{
		while (i < path.size() && path[i] == '/')
			++i;
		const size_t start = i;
		while (i < path.size() && path[i] != '/')
			++i;
		if (start == i)
			break;
		if (built.size() > 1 && built.back() != '/')
			built += '/';
		built += path.substr(start, i - start);

		if (::mkdir(built.c_str(), 0755) != 0 && errno != EEXIST)
			return false;
	}
	return !built.empty();
}

// ---------------------------------------------------------------------------
// The instance folder. The reference needs no folder: a named kernel object
// costs nothing. The port needs a writable directory that (a) exists for every
// real run, (b) does not move when -settingsDir= moves <userPath>, and (c) is not
// shared with another user. Application Support is that folder.
//
// NPP_QA_INSTANCE_DIR is a QA-only seam (the same convention as
// NPP_QA_SKIP_SELFTEST): the harness runs several instances on purpose, and it
// must be able to do that without taking the lock of whatever the user has open,
// or handing its own files to the user's window.
// ---------------------------------------------------------------------------
std::wstring nppInstanceDir()
{
	if (const char* overrideDir = getenv("NPP_QA_INSTANCE_DIR"))
	{
		if (overrideDir[0] != '\0')
		{
			const std::string named = overrideDir;
			// Made if it is not there: a harness that names a folder it has not
			// created gets a working instance, not one that cannot ask who is running.
			if (!nppMakeInstanceDir(named))
				nppIpcTrace("cannot create the instance folder %s", named.c_str());
			return string2wstring(overrideDir);
		}
	}

	// A QA run is isolated by default. NPP_QA_SKIP_SELFTEST is the marker of every
	// harness launch in this port, and a harness process that took the REAL
	// instance lock would (a) hand its files to, or restore, the user's own running
	// Notepad++ and (b) make the user's next launch hand ITS files to the harness
	// process and then exit without a window. Neither is acceptable on a machine
	// someone is working on, and neither is what the harness means to test. So a
	// self-test-skipping run that did not name a folder gets a private one under the
	// temporary directory, named after the user (the same 0600/peer-credential
	// protections still apply).
	//
	// Phase 68's own harness modes set NPP_QA_INSTANCE_DIR explicitly, because they
	// need two processes to share one folder.
	const bool isQaRun = getenv("NPP_QA_SKIP_SELFTEST") != nullptr;

	// The same folder the port's own <userPath> lives in, minus the Notepad++
	// leaf: Sources/App/AppDelegate.mm builds <userPath> as
	// "<Application Support>/Notepad++", and the port has no NSApplication
	// here (main.mm calls this before the app is built), so the search is done
	// through the platform's own C API.
	const char* home = getenv("HOME");
	if (!isQaRun && (!home || home[0] == '\0'))
		return std::wstring();

	std::string dir;
	if (isQaRun)
	{
		const char* tmp = getenv("TMPDIR");
		dir = (tmp && tmp[0] != '\0') ? tmp : "/tmp";
		while (dir.size() > 1 && dir.back() == '/')
			dir.pop_back();
		dir += "/nppInstance-qa-" + std::to_string(::getuid());
	}
	else
	{
		dir = std::string(home) + "/Library/Application Support";
	}

	if (!nppMakeInstanceDir(dir))
		return std::wstring();

	return string2wstring(dir);
}

// ---------------------------------------------------------------------------
// NppInstanceLock — CreateMutex(NULL, FALSE, L"nppInstance") + the
// ERROR_ALREADY_EXISTS test (winmain.cpp:723-727). Note the reference's
// placement: it runs before the command line is even parsed, so the answer never
// depends on a flag.
// ---------------------------------------------------------------------------
NppInstanceLock::~NppInstanceLock()
{
	release();
}

void NppInstanceLock::release()
{
	if (_fd >= 0)
	{
		::flock(_fd, LOCK_UN);
		::close(_fd);
		_fd = -1;
	}
}

bool NppInstanceLock::acquire(const std::wstring& instanceDir, std::string* errorText)
{
	if (instanceDir.empty())
	{
		if (errorText)
			*errorText = "no instance folder";
		return false;
	}

	const std::string path = wstring2string(instanceDir) + "/" + kLockFileName;

	// O_CLOEXEC: the reference's mutex handle is not inherited either
	// (CreateMutex's bInheritHandle is FALSE).
	const int fd = ::open(path.c_str(), O_RDWR | O_CREAT | O_CLOEXEC, 0600);
	if (fd < 0)
	{
		if (errorText)
			*errorText = "open " + path + ": " + lastSocketError();
		return false;
	}

	if (::flock(fd, LOCK_EX | LOCK_NB) != 0)
	{
		// ERROR_ALREADY_EXISTS: someone else holds it. The descriptor is closed
		// without unlocking, which is what the reference does too — its handle is
		// closed at process exit, and the mutex stays owned by the first process.
		::close(fd);
		if (errorText)
			*errorText = "already running";
		return false;
	}

	_fd = fd;
	return true;
}

// ---------------------------------------------------------------------------
// Identity (NppBigSwitch.cpp:167-215). The reference asks three questions of the
// process that owns the sender window: is it another process, is its integrity
// level Medium or better, and is its image path the same file as ours. The
// kernel's socket credentials answer the first two (a peer's uid; a foreign uid
// is the macOS case that has no integrity-level analogue but the same "not this
// user's app" meaning), and KERN_PROC_PATHNAME answers the third.
// ---------------------------------------------------------------------------
std::string nppSelfExecutablePath()
{
	char buf[PATH_MAX]{};
	uint32_t size = sizeof(buf) - 1;
	if (::_NSGetExecutablePath(buf, &size) != 0)
		return std::string();

	char resolved[PATH_MAX]{};
	if (!::realpath(buf, resolved))
		return std::string(buf);
	return std::string(resolved);
}

static std::string executablePathOfPid(pid_t pid)
{
	char buf[PATH_MAX]{};
	// proc_pidpath's third argument is the WHOLE buffer: ask it for
	// sizeof(buf) - 1 and it answers 0 with ENOMEM for every pid, because the size
	// has to cover the path and its terminator. (Observed, not documented loudly.)
	const int n = ::proc_pidpath(static_cast<int>(pid), buf, sizeof(buf));
	if (n <= 0)
		return std::string();
	buf[sizeof(buf) - 1] = '\0';   // n excludes the terminator; belt and braces

	// realpath on both sides of the comparison: the same binary can be reached by
	// two spellings (a symlinked app folder, a case-insensitive volume), and the
	// reference compares full paths it got from the same kind of API.
	char resolved[PATH_MAX]{};
	if (!::realpath(buf, resolved))
		return std::string(buf);
	return std::string(resolved);
}

bool nppPeerIsSameBinary(int connFd)
{
	// The kernel's own answer to "who is on the other end of this socket".
	// LOCAL_PEERPID is the pid; getpeereid() is the real/effective uid pair.
	pid_t peerPid = 0;
	socklen_t pidLen = sizeof(peerPid);
	if (::getsockopt(connFd, SOL_LOCAL, LOCAL_PEERPID, &peerPid, &pidLen) != 0)
	{
		nppIpcTrace("reject: LOCAL_PEERPID failed (%s)", lastSocketError().c_str());
		return false;
	}
	if (peerPid <= 0)
	{
		nppIpcTrace("reject: peer pid %d", (int)peerPid);
		return false;
	}

	// "same-process - the same Notepad++ instance never send itself WM_COPYDATA -
	// could be fake -> reject" (NppBigSwitch.cpp:176-178).
	if (peerPid == ::getpid())
	{
		nppIpcTrace("reject: peer is this process (%d)", (int)peerPid);
		return false;
	}

	// The integrity-level floor (NppBigSwitch.cpp:191-205). A same-user peer is
	// the normal case; a peer running as another user is not "this app", and a
	// sandboxed/foreign process cannot reach the 0600 socket file anyway.
	uid_t peerUid = 0;
	uid_t peerEuid = 0;
	if (::getpeereid(connFd, &peerUid, &peerEuid) != 0)
	{
		nppIpcTrace("reject: getpeereid failed (%s)", lastSocketError().c_str());
		return false;
	}
	if (peerUid != ::geteuid())
	{
		nppIpcTrace("reject: peer uid %u is not ours (%u)", (unsigned)peerUid, (unsigned)::geteuid());
		return false;
	}

	const std::string peerPath = executablePathOfPid(peerPid);
	if (peerPath.empty())
	{
		nppIpcTrace("reject: no executable path for peer pid %d", (int)peerPid);
		return false;
	}

	const std::string selfPath = nppSelfExecutablePath();
	const bool same = (peerPath == selfPath);
	nppIpcTrace("%s: peer %s self %s", same ? "accept" : "reject", peerPath.c_str(), selfPath.c_str());
	return same;
}

// ---------------------------------------------------------------------------
// nppWideStringFromPayload — NppBigSwitch.cpp:941-951. The reference's guard is
// the second half of the sender's contract (fromWideString above sends the NUL):
// a payload whose NUL is missing is not read past cbData and is not dispatched.
// ---------------------------------------------------------------------------
bool nppWideStringFromPayload(const std::vector<uint8_t>& payload, std::wstring& out)
{
	out.clear();
	if (payload.size() < sizeof(wchar_t))
		return false;

	const wchar_t* w = reinterpret_cast<const wchar_t*>(payload.data());
	const size_t maxChars = payload.size() / sizeof(wchar_t);
	const size_t len = ::wcsnlen(w, maxChars);
	if (len >= maxChars)
		return false;

	out.assign(w, len);
	return true;
}

// ---------------------------------------------------------------------------
// NppInstanceServer
// ---------------------------------------------------------------------------
NppInstanceServer::~NppInstanceServer()
{
	stop();
}

bool NppInstanceServer::start(const std::wstring& instanceDir, PayloadHandler handler)
{
	stop();
	_instanceDir = wstring2string(instanceDir);
	_handler = std::move(handler);

	const std::string intended = wstring2string(instanceDir) + "/" + kSocketFileName;
	std::string path = intended;
	if (!socketPathFitsSunPath(path))
		path = fallbackSocketPath(intended);

	const int fd = bindInstanceSocket(path);
	if (fd < 0)
	{
		_socketPath.clear();
		return false;
	}

	_listenFd = fd;
	_socketPath = path;

	// The run-loop source: kCFSocketReadCallBack fires when a peer is waiting to
	// be accepted, and the callback runs on the thread whose run loop the source
	// is attached to — the main thread, which is the whole point (WM_COPYDATA is
	// delivered on the receiver's message loop, and the handlers it drives —
	// loadCommandlineParams, dropFiles, the window restore — are not
	// thread-safe there either).
	CFSocketContext ctx{};
	ctx.info = this;
	CFSocketRef sock = ::CFSocketCreateWithNative(kCFAllocatorDefault,
	                                              static_cast<CFSocketNativeHandle>(fd),
	                                              kCFSocketReadCallBack,
	                                              &cfsocketReadCallback,
	                                              &ctx);
	if (!sock)
	{
		::close(_listenFd);
		_listenFd = -1;
		_socketPath.clear();
		return false;
	}

	// CFSocketCreateWithNative's default flag set is kCFSocketCloseOnInvalidate —
	// it would close the descriptor this class owns. The port's own flags: keep
	// the read callback armed, and leave the descriptor's lifetime here (stop()
	// closes it, and bindInstanceSocket has to be able to probe a stale path).
	::CFSocketSetSocketFlags(sock, kCFSocketAutomaticallyReenableReadCallBack);

	CFRunLoopSourceRef source = ::CFSocketCreateRunLoopSource(kCFAllocatorDefault, sock, 0);
	if (!source)
	{
		::CFSocketInvalidate(sock);
		::CFRelease(sock);
		::close(_listenFd);
		_listenFd = -1;
		_socketPath.clear();
		return false;
	}

	::CFRunLoopAddSource(::CFRunLoopGetMain(), source, kCFRunLoopDefaultMode);

	_cfSocket = sock;
	_runLoopSource = source;
	return true;
}

void NppInstanceServer::stop()
{
	if (_runLoopSource)
	{
		::CFRunLoopRemoveSource(::CFRunLoopGetMain(),
		                        static_cast<CFRunLoopSourceRef>(_runLoopSource),
		                        kCFRunLoopDefaultMode);
		::CFRelease(static_cast<CFRunLoopSourceRef>(_runLoopSource));
		_runLoopSource = nullptr;
	}
	if (_cfSocket)
	{
		::CFSocketInvalidate(static_cast<CFSocketRef>(_cfSocket));
		::CFRelease(static_cast<CFSocketRef>(_cfSocket));
		_cfSocket = nullptr;
	}
	if (_listenFd >= 0)
	{
		// The socket file is left in place (removing it on exit would race with a
		// second instance that is mid-connect); bindInstanceSocket proves a
		// leftover dead before reusing the name.
		::close(_listenFd);
		_listenFd = -1;
	}
}

bool NppInstanceServer::handleConnection(int connFd)
{
	bool servedAny = false;

	for (;;)
	{
		uint64_t tag = 0;
		std::vector<uint8_t> payload;
		const int timeout = servedAny ? kFollowUpFrameTimeoutMs : kFirstFrameTimeoutMs;
		if (!recvFrame(connFd, tag, payload, timeout))
			break;

		// A peer that sends the confirmation back at us is not a sender: the
		// reference answers TRUE and does nothing (NppBigSwitch.cpp:891-892).
		if (tag == NPP_COPYDATA_CONFIRM)
		{
			nppIpcTrace("drop: a sender's confirmation came back to us (tag 0x%llx)",
			            (unsigned long long)tag);
			continue;
		}

		// isSenderTrusted, per message (the reference checks it per message too).
		if (!_peerTrusted(connFd))
		{
			++_nbRejectedUntrusted;
			nppIpcTrace("reject: the peer is not another copy of this binary — the message is not even hashed (tag 0x%llx)",
			            (unsigned long long)tag);
			break;
		}

		if (payload.empty())
		{
			nppIpcTrace("drop: empty payload (tag 0x%llx)", (unsigned long long)tag);
			continue;                        // lpData == nullptr || cbData == 0 -> invalid
		}

		NppDigest dg{};
		if (!nppCopyDataDigest(tag, payload.data(), static_cast<uint32_t>(payload.size()), dg))
			continue;

		// The challenge: prove to the sender that these exact bytes arrived, and
		// take its word for it before acting on them.
		if (!sendFrame(connFd, NPP_COPYDATA_CONFIRM, dg.data(), static_cast<uint32_t>(dg.size()),
		               kConfirmTimeoutMs))
		{
			++_nbDroppedUnconfirmed;
			nppIpcTrace("drop: the challenge could not be sent (tag 0x%llx)", (unsigned long long)tag);
			break;
		}

		uint64_t ackTag = 0;
		std::vector<uint8_t> ackPayload;
		if (!recvFrame(connFd, ackTag, ackPayload, kConfirmTimeoutMs) || ackTag != NPP_CONFIRM_MAGIC)
		{
			// "we will wait for the response NPP_CONFIRM_MAGIC for 1 second, then we
			// will give up and ignore the data" (NppBigSwitch.cpp:900).
			++_nbDroppedUnconfirmed;
			nppIpcTrace("drop: no NPP_CONFIRM_MAGIC within %d ms (tag 0x%llx)",
			            kConfirmTimeoutMs, (unsigned long long)tag);
			continue;
		}

		nppIpcTrace("deliver: tag 0x%llx cb %zu", (unsigned long long)tag, payload.size());

		servedAny = true;
		++_nbDelivered;
		if (_handler)
			_handler(tag, payload);
	}

	::close(connFd);
	return servedAny;
}

bool NppInstanceServer::serveOneConnectionForTest(int connFd)
{
	return handleConnection(connFd);
}

NppInstanceServer& NppInstanceServer::instance()
{
	static NppInstanceServer server;
	return server;
}

NppInstanceServer& nppInstanceServer()
{
	return NppInstanceServer::instance();
}

// ---------------------------------------------------------------------------
// nppSendToFirstInstance — the client half of winmain.cpp:892-972. The reference
// looks the window up first (5 tries, 100 ms apart) because the first instance
// may still be creating it; the port retries connect() for the same reason and
// for the same budget.
// ---------------------------------------------------------------------------
bool nppSendToFirstInstance(const std::wstring& instanceDir,
                            const std::vector<NppHandoffMessage>& messages,
                            std::string* reason)
{
	if (instanceDir.empty())
	{
		if (reason)
			*reason = "no instance folder";
		return false;
	}

	const std::string intended = wstring2string(instanceDir) + "/" + kSocketFileName;
	std::string path = intended;
	if (!socketPathFitsSunPath(path))
		path = fallbackSocketPath(intended);

	struct sockaddr_un addr{};
	addr.sun_family = AF_UNIX;
	if (path.size() + 1 > sizeof(addr.sun_path))
	{
		if (reason)
			*reason = "socket path too long";
		return false;
	}
	std::strncpy(addr.sun_path, path.c_str(), sizeof(addr.sun_path) - 1);

	int connFd = -1;
	for (int i = 0; i < kConnectAttempts; ++i)
	{
		connFd = ::socket(AF_UNIX, SOCK_STREAM, 0);
		if (connFd < 0)
		{
			if (reason)
				*reason = "socket: " + lastSocketError();
			return false;
		}
		// SOCK_CLOEXEC does not exist on macOS (it is a Linux extension); the
		// reference's SendMessage handle is not inheritable either, so the port
		// sets the same property the platform does provide.
		::fcntl(connFd, F_SETFD, FD_CLOEXEC);
		if (::connect(connFd, reinterpret_cast<struct sockaddr*>(&addr), sizeof(addr)) == 0)
			break;
		::close(connFd);
		connFd = -1;
		if (i + 1 < kConnectAttempts)
		{
			struct timespec ts{};
			ts.tv_nsec = kConnectRetryMs * 1000000L;
			::nanosleep(&ts, nullptr);     // the reference's Sleep(100)
		}
	}

	if (connFd < 0)
	{
		// No first instance to talk to. winmain.cpp:900's `if (hNotepad_plus)`
		// falls through in exactly this case and the process starts its own
		// window, so this is a FALSE answer, not an error the caller should
		// report.
		if (reason)
			*reason = "no first instance at " + path;
		return false;
	}

	// SIGPIPE is the default-fatal way to learn the first instance walked away
	// mid-handoff. The reference cannot meet that case (SendMessage is synchronous
	// and answers NULL when the receiver's window is gone), so the port has to make
	// the same situation a return value instead of a signal: SO_NOSIGPIPE turns the
	// write into an EPIPE failure, which the loop below reports in `reason`.
	{
		const int nosigpipe = 1;
		::setsockopt(connFd, SOL_SOCKET, SO_NOSIGPIPE, &nosigpipe, sizeof(nosigpipe));
	}

	// Every message must be confirmed; the reference sends all three
	// unconditionally once the window exists, and the receiver dispatches each
	// one it can confirm on its own.
	bool anyConfirmed = false;
	for (const NppHandoffMessage& msg : messages)
	{
		if (!sendFrame(connFd, msg._tag, msg._data.data(),
		               static_cast<uint32_t>(msg._data.size()), kConfirmTimeoutMs))
		{
			if (reason)
				*reason = "send failed: " + lastSocketError();
			nppIpcTrace("send failed: tag 0x%llx (%s)", (unsigned long long)msg._tag,
			            lastSocketError().c_str());
			::close(connFd);
			return anyConfirmed;
		}

		uint64_t replyTag = 0;
		std::vector<uint8_t> reply;
		if (!recvFrame(connFd, replyTag, reply, kConfirmTimeoutMs) || replyTag != NPP_COPYDATA_CONFIRM)
		{
			if (reason)
				*reason = "no confirmation";
			continue;
		}

		NppDigest expected{};
		if (!nppCopyDataDigest(msg._tag, msg._data.data(),
		                       static_cast<uint32_t>(msg._data.size()), expected)
		    || reply.size() != expected.size()
		    || std::memcmp(reply.data(), expected.data(), expected.size()) != 0)
		{
			// IpcSenderProc (winmain.cpp:639-658): a digest that is not one of the
			// pending ones answers 0, and the receiver then ignores the message.
			// The port says the same thing by not sending NPP_CONFIRM_MAGIC.
			if (reason)
				*reason = "digest mismatch";
			continue;
		}

		if (!sendFrame(connFd, NPP_CONFIRM_MAGIC, nullptr, 0, kConfirmTimeoutMs))
		{
			if (reason)
				*reason = "ack failed";
			continue;
		}
		anyConfirmed = true;
	}

	::close(connFd);
	return anyConfirmed;
}
