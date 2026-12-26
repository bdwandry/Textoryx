// qa/phase109/stubhost.c — the mirror host: a Windows process that knows nothing
// about editing and answers every plugin call by asking the daemon behind a
// loopback socket, which answers from the REAL native editor.
//
// The plugin sees a Notepad++: two HWNDs (a frame and a "Scintilla"), a function
// list, notifications, messages. None of that is real here — the frame window
// forwards every WM_USER-range message it receives as a RAW code over TCP to the
// daemon, which runs it against the native Scintilla document and returns the
// answer. The stub never interprets a single message code, which is exactly why
// it can host any plugin without knowing what a plugin is.
//
// One stub process per plugin: the isolation boundary contract item 4 measures.
// A plugin that crashes takes its own process with it and the others keep
// answering, because the daemon — not the stub — holds the document.
//
// Protocol (newline-terminated ASCII, loopback TCP):
//   stub -> daemon:  READY | INFO name=.. funcs=.. ids=.. | SCI <c> <w> <l> |
//                    NPPM <c> <w> <l> | DONE cmd=.. | CRASH cmd=.. exc=..
//   daemon -> stub:  RESULT <v> | INVOKE <cmd> | NOTIFY <code> | PING | QUIT
//
// Build: x86_64-w64-mingw32-gcc -O1 -o stubhost.exe stubhost.c -lws2_32
#include <winsock2.h>
#include <windows.h>
#include <direct.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <stdint.h>
#include "abi.h"

static SOCKET g_sock = INVALID_SOCKET;
static HWND g_frame = NULL, g_sci = NULL;

// ---- socket line helpers ----------------------------------------------------
static int send_line(const char *fmt, ...)
{
	char buf[4096];
	va_list ap;
	va_start(ap, fmt);
	int n = vsnprintf(buf, sizeof buf, fmt, ap);
	va_end(ap);
	if (n <= 0 || n >= (int)sizeof buf)
		return -1;
	int sent = 0;
	while (sent < n) {
		int k = send(g_sock, buf + sent, n - sent, 0);
		if (k <= 0)
			return -1;
		sent += k;
	}
	return 0;
}

// Read one newline-terminated line; NULL on failure.
static char *recv_line(void)
{
	static char buf[8192];
	int used = 0;
	for (;;) {
		char c;
		int k = recv(g_sock, &c, 1, 0);
		if (k <= 0)
			return NULL;
		if (c == '\n' || used == (int)sizeof buf - 1) {
			buf[used] = '\0';
			if (buf[used - 1] == '\r')
				buf[used - 1] = '\0';
			return buf;
		}
		buf[used++] = c;
	}
}

// Synchronous request: send a line, read the answer. "RESULT <v>" is a value;
// "STR <text>" is the heap rule of phase 110 — the string arrives BY VALUE and
// the stub allocates the UTF-16 copy here, on the Wine heap the plugin's own
// free() releases. No pointer ever crosses the boundary in either direction.
static LRESULT_T fwd(const char *kind, unsigned int code, WPARAM_T w, LPARAM_T l)
{
	if (send_line("%s %u %llu %lld\n", kind, code, (unsigned long long)w,
	              (long long)l) != 0)
		return 0;
	char *r = recv_line();
	if (!r)
		return 0;
	if (!strncmp(r, "STRBUF ", 7)) {
		// Buffer-passing host messages: ptr and capacity arrive as numbers,
		// the text rides as UTF-8, and the UTF-16 copy is written INTO THE
		// CALLER'S OWN BUFFER in this process. Nothing is allocated here, so
		// nothing is ever freed across two heaps — the cross-heap question the
		// by-value STR rule raised dissolves with it. (Measured against the
		// plugin's source: NppMessager.cpp:89-91 passes capacity+pointer.)
		unsigned long long ptr = 0, cap = 0;
		sscanf(r + 7, "%llu %llu ", &ptr, &cap);
		const char *text = strchr(r + 7, ' ');
		text = strchr(text ? text + 1 : r + 7, ' ');
		text = text ? text + 1 : r + 7;
		if (ptr && cap) {
			wchar_t *buf = (wchar_t *)(uintptr_t)ptr;
			int n = MultiByteToWideChar(CP_UTF8, 0, text, -1, buf,
			                            (int)cap > 0 ? (int)cap - 1 : 0);
			if (n <= 0 || (unsigned)n >= cap)
				buf[0] = L'\0';
			else
				buf[n] = L'\0';
		}
		return 1;
	}
	if (!strncmp(r, "STR ", 4)) {
		const char *s = r + 4;
		int wn = MultiByteToWideChar(CP_UTF8, 0, s, -1, NULL, 0);
		if (wn <= 0)
			return 0;
		wchar_t *buf = (wchar_t *)malloc((size_t)wn * sizeof(wchar_t));
		if (!buf)
			return 0;
		MultiByteToWideChar(CP_UTF8, 0, s, -1, buf, wn);
		return (LRESULT_T)(uintptr_t)buf;
	}
	return (LRESULT_T)strtoll(r + 7, NULL, 10);   // "RESULT "
}

// ---- the two fake windows ---------------------------------------------------
// Scintilla's direct-function mechanism cannot cross a process boundary: the
// pointer our editor hands out points into OUR address space, and a plugin
// calling through it in this process faults — measured, c0000005, the exact
// fault IndentByFold raised on SCI_GETDIRECTFUNCTION/SCI_GETDIRECTPOINTER
// (2184/2185, Scintilla.h:591/593). So those two codes are answered HERE, with
// a trampoline of this process's own: the plugin calls through it, it marshals
// the message over the socket, and the editor's answer comes back. The pointer
// never crosses the boundary; only the message does. (Reentrancy note: the
// proxy runs on the thread calling the plugin, which is the command loop's own
// thread — the main loop is blocked inside the plugin call, so one socket, one
// user at a time, as long as a plugin does not call from its own threads.)
#define SCI_GETDIRECTFUNCTION_ 2184
#define SCI_GETDIRECTPOINTER_  2185

static LRESULT_T CALLBACK p110_proxy_sci(intptr_t ptr, unsigned int msg,
                                         uintptr_t w, intptr_t l)
{
	(void)ptr;
	if (send_line("SCI %u %llu %lld\n", msg, (unsigned long long)w,
	              (long long)l) != 0)
		return 0;
	char *r = recv_line();
	if (!r || strncmp(r, "RESULT ", 7) != 0)
		return 0;
	return (LRESULT_T)strtoll(r + 7, NULL, 10);
}

static LRESULT_T CALLBACK wndproc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp)
{
	if (msg >= WM_USER) {
		int which = (int)(DWORD_PTR)GetWindowLongPtr(hwnd, GWLP_USERDATA);
		if (which == 2 && msg == SCI_GETDIRECTFUNCTION_)
			return (LRESULT_T)(uintptr_t)p110_proxy_sci;
		if (which == 2 && msg == SCI_GETDIRECTPOINTER_)
			return 0;   // the token the proxy ignores; nothing to hand out
		return fwd(which == 2 ? "SCI" : "NPPM", msg, (WPARAM_T)wp, (LPARAM_T)lp);
	}
	return DefWindowProc(hwnd, msg, wp, lp);
}

static HWND make_window(const char *cls, int which)
{
	WNDCLASS wc = {0};
	wc.lpfnWndProc = wndproc;
	wc.hInstance = GetModuleHandle(NULL);
	wc.lpszClassName = cls;
	RegisterClass(&wc);
	return CreateWindow(cls, "", WS_POPUP, 0, 0, 1, 1, NULL, NULL,
	                    GetModuleHandle(NULL), NULL);
}

// ---- the plugin side --------------------------------------------------------
static wchar_t *g_name = NULL;
static FuncItem *g_funcs = NULL;
static int g_nfuncs = 0;

static void wide_to_utf8(const wchar_t *w, char *out, int cap)
{
	int n = WideCharToMultiByte(CP_UTF8, 0, w, -1, out, cap, NULL, NULL);
	if (n <= 0 || n > cap) {
		out[0] = '\0';
		return;
	}
	out[n - 1] = '\0';
}

static PFN_beNotified g_beNotified = NULL;

// invoke one command. A plugin that faults faults HERE: its process dies, the
// daemon sees the socket close and marks the stub down, and the other stubs
// keep answering — the process is the isolation boundary. The catch is not
// only isolation: an unhandled exception inside the Wine process is what raises
// Wine's own "Program Error" dialog on the user's desktop (owner report,
// 2026-12-26), so a plugin that faults is caught here, reported, and the
// process exits on its own terms — Wine never sees an abnormal end.
static void do_invoke(int cmd)
{
	for (int i = 0; i < g_nfuncs; ++i) {
		if (g_funcs[i]._cmdID != cmd)
			continue;
		printf("STUB invoke cmd=%d\n", cmd);
		fflush(stdout);
		// No __try here: mingw's C does not support SEH keywords at all
		// (measured — the build failed on them). The process-wide
		// SetUnhandledExceptionFilter above catches faults on every thread,
		// reports and exits cleanly, which is the same protection without a
		// keyword the toolchain does not have.
		if (g_funcs[i]._pFunc)
			g_funcs[i]._pFunc();
		send_line("DONE cmd=%d\n", cmd);
		return;
	}
	send_line("DONE cmd=%d\n", cmd);   // unknown id: nothing to run, nothing broke
}

static void do_notify(int code)
{
	SCNotificationStub scn;
	memset(&scn, 0, sizeof scn);
	scn._hwnd = g_frame;
	scn._code = code;
	scn._position = 0;
	scn._ch = 0;
	if (g_beNotified)
		g_beNotified(&scn);
}

// The process-wide belt: an unhandled exception on ANY thread — a plugin's
// own worker, a builtin DLL's internals — is caught here before Wine's crash
// handler ever sees it, reported, and the process exits on its own terms.
// Wine's "Program Error" dialog is raised by its handler for unhandled
// exceptions; a filter set last wins, so the desktop stays quiet even for
// faults the __try blocks around known calls cannot reach. (Owner report
// 2026-12-26: the dialog appeared; the per-call SEH alone was not enough.)
static LONG CALLBACK p110_unhandled_filter(EXCEPTION_POINTERS *exc)
{
	printf("STUB unhandled exception %08x — exiting cleanly so Wine raises "
	       "nothing\n", exc->ExceptionRecord->ExceptionCode);
	fflush(stdout);
	send_line("CRASH filter exc=%08x\n", (unsigned)exc->ExceptionRecord->ExceptionCode);
	ExitProcess(0);
	return EXCEPTION_EXECUTE_HANDLER;
}

int main(int argc, char **argv)
{
	int port = 0;
	const char *plugin = NULL;
	for (int i = 1; i < argc; ++i) {
		if (!strcmp(argv[i], "--port") && i + 1 < argc)
			port = atoi(argv[++i]);
		else if (!strcmp(argv[i], "--plugin") && i + 1 < argc)
			plugin = argv[++i];
	}
	if (!port || !plugin) {
		fprintf(stderr, "usage: stubhost --port N --plugin path.dll\n");
		return 2;
	}
	// Line-buffered from the first byte: the harness reads this process's
	// stdout live, and a buffered printf lost in a killed Wine process is a
	// measurement that never happened.
	setvbuf(stdout, NULL, _IOLBF, 0);

	WSADATA wsadata;
	WSAStartup(MAKEWORD(2, 2), &wsadata);
	g_sock = socket(AF_INET, SOCK_STREAM, 0);
	struct sockaddr_in addr;
	memset(&addr, 0, sizeof addr);
	addr.sin_family = AF_INET;
	addr.sin_port = htons((unsigned short)port);
	addr.sin_addr.s_addr = inet_addr("127.0.0.1");
	if (connect(g_sock, (struct sockaddr *)&addr, sizeof addr) != 0) {
		printf("STUB connect-failed\n");
		return 3;
	}
	printf("STUB stage=connected\n");
	DWORD timeout = 60000;
	setsockopt(g_sock, SOL_SOCKET, SO_RCVTIMEO, (const char *)&timeout,
	           sizeof timeout);
	// Identify by the plugin we were spawned with: the app's bridge has several
	// stubs connecting to one port and connection order is not spawn order —
	// measured in phase 110, two slots swapped names. The path is the identity.
	send_line("HELLO %s\n", plugin);

	SetUnhandledExceptionFilter(p110_unhandled_filter);

	g_frame = make_window("TextoryxStubFrame", 1);
	g_sci = make_window("TextoryxStubSci", 2);
	SetWindowLongPtr(g_frame, GWLP_USERDATA, 1);
	SetWindowLongPtr(g_sci, GWLP_USERDATA, 2);

	// LoadLibrary retries: a prefix that is still settling (wineboot's last
	// moments, wineserver's first) makes a plugin's dependency look missing
	// for one window of time — err 0x7e, measured — and the retry walks past
	// it instead of failing the measurement on a race.
	HMODULE dll = NULL;
	for (int attempt = 0; attempt < 30 && !dll; ++attempt) {
		dll = LoadLibraryA(plugin);
		if (!dll) {
			printf("STUB retry=%d err=%08x\n", attempt, (unsigned)GetLastError());
			fflush(stdout);
			Sleep(1000);
		}
	}
	printf("STUB stage=loadlibrary\n");
	if (!dll) {
		char cwd[1024];
		_getcwd(cwd, sizeof cwd);
		printf("STUB load-failed err=%08x\n", (unsigned)GetLastError());
		printf("STUB diag plugin-len=%d plugin=%s\n", (int)strlen(plugin), plugin);
		printf("STUB diag prefix=%s\n", getenv("WINEPREFIX") ? getenv("WINEPREFIX") : "?");
		printf("STUB diag cwd=%s\n", cwd);
		return 4;
	}
	PFN_setInfo setInfo = (PFN_setInfo)(void *)GetProcAddress(dll, "setInfo");
	PFN_getName getName = (PFN_getName)(void *)GetProcAddress(dll, "getName");
	PFN_getFuncsArray getFuncs = (PFUNCGETFUNCSARRAY)(void *)GetProcAddress(dll, "getFuncsArray");
	g_beNotified = (PFN_beNotified)(void *)GetProcAddress(dll, "beNotified");
	PMESSAGEPROC messageProc = (PMESSAGEPROC)(void *)GetProcAddress(dll, "messageProc");
	PISUNICODE isUnicode = (PISUNICODE)(void *)GetProcAddress(dll, "isUnicode");
	if (!setInfo || !getName || !getFuncs) {
		printf("STUB missing-exports\n");
		return 5;
	}
	printf("STUB stage=exports\n");
	(void)messageProc;
	(void)isUnicode;

	NppData data;
	data._nppHandle = g_frame;
	data._scintillaMainHandle = g_sci;
	data._scintillaSecondHandle = NULL;
	setInfo(data);
	printf("STUB stage=setinfo\n");
	g_name = (wchar_t *)getName();
	printf("STUB stage=name\n");
	g_funcs = getFuncs(&g_nfuncs);
	printf("STUB stage=funcs\n");

	char namebuf[256];
	wide_to_utf8(g_name ? g_name : L"", namebuf, sizeof namebuf);
	char ids[2048];
	ids[0] = '\0';
	char cmds[512];
	cmds[0] = '\0';
	int nexports = 0;
	if (setInfo)
		nexports++;
	if (getName)
		nexports++;
	if (getFuncs)
		nexports++;
	if (g_beNotified)
		nexports++;
	if (messageProc)
		nexports++;
	if (isUnicode)
		nexports++;
	for (int i = 0; i < g_nfuncs && (size_t)(strlen(ids) + 24) < sizeof ids; ++i) {
		char fn[256];
		wide_to_utf8(g_funcs[i]._itemName, fn, sizeof fn);
		strncat(ids, fn, sizeof ids - strlen(ids) - 1);
		strncat(ids, "|", sizeof ids - strlen(ids) - 1);
	}
	for (int i = 0; i < g_nfuncs && (size_t)(strlen(cmds) + 12) < sizeof cmds; ++i) {
		char num[16];
		snprintf(num, sizeof num, "%d,", g_funcs[i]._cmdID);
		strncat(cmds, num, sizeof cmds - strlen(cmds) - 1);
	}
	printf("STUB ready name=%s funcs=%d exports=%d cmds=%s\n",
	       namebuf, g_nfuncs, nexports, cmds);
	fflush(stdout);
	send_line("INFO funcs=%d exports=%d cmds=%s ids=%s name=%s\n",
	          g_nfuncs, nexports, cmds, ids, namebuf);

	// Command loop: the daemon drives this process; nothing else needs a pump
	// because the plugin's SendMessages to our windows are same-process calls
	// that land in wndproc on the calling thread.
	for (;;) {
		char *line = recv_line();
		if (!line)
			break;                       // daemon gone: the isolation boundary is
		if (!strcmp(line, "PING"))       // this loop's exit, not a crash
			continue;
		if (!strncmp(line, "INVOKE ", 7))
			do_invoke(atoi(line + 7));
		else if (!strncmp(line, "NOTIFY ", 7))
			do_notify(atoi(line + 7));
		else if (!strcmp(line, "QUIT"))
			break;
	}
	send_line("BYE\n");
	closesocket(g_sock);
	WSACleanup();
	return 0;
}