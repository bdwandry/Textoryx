// qa/phase109/bridgedaemon.mm — the native half of the mirror host.
//
// The daemon holds the ONLY real editor in the prototype: a native Scintilla
// document in an offscreen window, driven through the vendored cocoa frontend
// exactly the way the port's own editor view drives it ([sv message:wParam:
// lParam:]). Stub processes behind loopback sockets send RAW message codes —
// their plugins' NPPM_* and Scintilla messages — and the daemon answers them
// from that document. The plugin therefore edits a real buffer through three
// layers it cannot see: its PE code in Wine, the stub's forwarding, this
// daemon's native call.
//
// Threading: one reader thread per connection; editor calls hop to the main
// thread (Scintilla is not thread-safe and the cocoa frontend lives there) via
// dispatch_sync, and the answer goes back on the connection's own thread. The
// main thread runs the AppKit loop so the view stays real.
//
// Two listeners: the data port (stub connections) and the control port (the
// harness). Every forwarded call is logged — which codes a real plugin actually
// uses is the measurement this phase exists for, not a guess about it.
//
// The native NPPM model is deliberately tiny: NPPM_GETNPPVERSION answers,
// everything else is logged UNIMPL and answered 0. The report names what the
// three plugins asked for; phase 110 grows the model from that measurement
// instead of from a guess.
#import <Cocoa/Cocoa.h>
#import "ScintillaView.h"

#include <dispatch/dispatch.h>
#include <pthread.h>
#include <signal.h>
#include <spawn.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <arpa/inet.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <unistd.h>

static FILE *g_log = NULL;
static ScintillaView *g_sv = NULL;
static int g_dataPort = 0, g_ctrlPort = 0;
static const char *g_wineBin = NULL, *g_stubExe = NULL;
static pthread_mutex_t g_lock = PTHREAD_MUTEX_INITIALIZER;

#define WM_USER_W 0x0400
#define NPPM_GETNPPVERSION (WM_USER_W + 1050)   // NPPMSG(=WM_USER+1000) + 50

struct Stub {
	int id;
	pid_t pid;
	int sock;
	char name[192];
	char ids[256];
	char cmds[128];
	int funcs;
	int exports;
	int alive;
};
static Stub g_stubs[8];
static int g_nstubs = 0;

static void logline(const char *fmt, ...)
{
	char buf[2048];
	va_list ap;
	va_start(ap, fmt);
	vsnprintf(buf, sizeof buf, fmt, ap);
	va_end(ap);
	pthread_mutex_lock(&g_lock);
	fprintf(g_log, "%s\n", buf);
	fflush(g_log);
	fprintf(stdout, "%s\n", buf);
	fflush(stdout);
	pthread_mutex_unlock(&g_lock);
}

// ---- native editor (main thread only) ---------------------------------------
static sptr_t sci(unsigned int code, uptr_t w, sptr_t l)
{
	@try {
		return [g_sv message:code wParam:w lParam:l];
	} @catch (NSException *e) {
		return -1;
	}
}

static sptr_t sci_main(unsigned int code, uptr_t w, sptr_t l)
{
	__block sptr_t r = -1;
	dispatch_sync(dispatch_get_main_queue(), ^{
		r = sci(code, w, l);
	});
	return r;
}

static sptr_t nppm(unsigned int code, uptr_t w, sptr_t l)
{
	(void)w; (void)l;
	switch (code) {
	case NPPM_GETNPPVERSION:
		return (8 << 24) | (9 << 16) | (9 << 8) | 1;   // 8.9.9.1, the ported release
	// NPPM_GETCURRENTSCINTILLA (NPPMSG+4): the value is opaque to everything
	// but the caller, which uses it to pick a Scintilla handle it already
	// holds from setInfo — the stub's windows forward SCI whatever the value
	// is, so 1 (main) is answerable safely. Measured 2026-12-25: AutoDetect
	// Indention bailed silent until this existed.
	case 2028:
		return 1;
	// NPPM_SETMENUITEMCHECK (NPPMSG+40): a setter; the check state the bridge
	// does not own, answered TRUE so the plugin's bookkeeping proceeds.
	case 2070:
		return 1;
	// NPPM_GETPLUGINSCONFIGDIR (NPPMSG+46) is deliberately NOT answered: it
	// returns an allocated string the caller frees, and the daemon cannot
	// allocate on Wine's heap — answering across that boundary is a heap-
	// ownership decision, phase 110's first work item, measured here as the
	// code IndentByFold queried before it faulted.
	default:
		return 0;
	}
}

// ---- line IO ----------------------------------------------------------------
static int send_line(int sock, const char *fmt, ...)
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
		int k = send(sock, buf + sent, n - sent, 0);
		if (k <= 0)
			return -1;
		sent += k;
	}
	return 0;
}

struct Conn {
	int sock;
	int isStub;
	int stubIdx;
	char buf[8192];
	int used;
};

static Stub *stub_for_idx(int i)
{
	Stub *s = NULL;
	pthread_mutex_lock(&g_lock);
	s = (i >= 0 && i < g_nstubs) ? &g_stubs[i] : NULL;
	pthread_mutex_unlock(&g_lock);
	return s;
}

static void handle_data_line(Conn *c, const char *line)
{
	if (!strncmp(line, "INFO ", 5)) {
		const char *n = strstr(line, "name=");
		const char *f = strstr(line, "funcs=");
		const char *e = strstr(line, "exports=");
		const char *cm = strstr(line, "cmds=");
		const char *i = strstr(line, "ids=");
		pthread_mutex_lock(&g_lock);
		Stub *s = (c->stubIdx >= 0 && c->stubIdx < g_nstubs) ? &g_stubs[c->stubIdx] : NULL;
		if (s) {
			snprintf(s->name, sizeof s->name, "%s", n ? n + 5 : "?");
			s->funcs = f ? atoi(f + 6) : 0;
			s->exports = e ? atoi(e + 8) : 0;
			snprintf(s->cmds, sizeof s->cmds, "%s", cm ? cm + 5 : "");
			snprintf(s->ids, sizeof s->ids, "%s", i ? i + 4 : "");
		}
		pthread_mutex_unlock(&g_lock);
		logline("INFO stub=%d name=%s funcs=%d exports=%d cmds=%s ids=%s", c->stubIdx,
		        s ? s->name : "?", s ? s->funcs : 0, s ? s->exports : 0,
		        s ? s->cmds : "", i ? i + 4 : "");
		return;
	}
	if (!strncmp(line, "SCI ", 4) || !strncmp(line, "NPPM ", 5)) {
		int isSci = line[0] == 'S';
		unsigned int code = 0;
		unsigned long long w = 0, l = 0;
		sscanf(line + (isSci ? 4 : 5), "%u %llu %llu", &code, &w, &l);
		sptr_t res = isSci ? sci_main(code, (uptr_t)w, (sptr_t)l)
		                   : nppm(code, (uptr_t)w, (sptr_t)l);
		if (!isSci && res == 0)
			logline("UNIMPL stub=%d nppm=%u w=%llu l=%llu", c->stubIdx, code, w, l);
		logline("CALL stub=%d %s=%u w=%llu l=%llu res=%lld", c->stubIdx,
		        isSci ? "sci" : "nppm", code, w, l, (long long)res);
		send_line(c->sock, "RESULT %lld\n", (long long)res);
		return;
	}
	if (!strncmp(line, "DONE ", 5)) {
		logline("DONE stub=%d cmd=%s", c->stubIdx, line + 9);
		return;
	}
	if (!strncmp(line, "CRASH ", 6)) {
		logline("CRASH stub=%d %s", c->stubIdx, line + 6);
		Stub *s = stub_for_idx(c->stubIdx);
		if (s)
			s->alive = 0;
		return;
	}
	if (!strcmp(line, "BYE")) {
		Stub *s = stub_for_idx(c->stubIdx);
		if (s)
			s->alive = 0;
		logline("STUBDOWN stub=%d bye=1", c->stubIdx);
		return;
	}
}

static void handle_ctrl_line(Conn *c, const char *line)
{
	if (!strncmp(line, "REGISTER ", 9)) {
		pthread_mutex_lock(&g_lock);
		if (g_nstubs >= 8) {
			pthread_mutex_unlock(&g_lock);
			send_line(c->sock, "ERR full\n");
			return;
		}
		Stub *s = &g_stubs[g_nstubs];
		memset(s, 0, sizeof *s);
		s->id = g_nstubs;
		s->sock = -1;
		s->alive = 1;
		snprintf(s->name, sizeof s->name, "%s", line + 9);
		int id = s->id;
		g_nstubs++;
		pthread_mutex_unlock(&g_lock);
		// The daemon does NOT launch the stub. A wine process spawned from
		// this Cocoa daemon fails the plugin's LoadLibrary with err 0x7e in
		// this environment — measured across env, path, prefix, binary,
		// fork-vs-spawn and fd-inheritance variations — while a harness- or
		// shell-spawned one loads cleanly every time. The harness launches;
		// the daemon registers and answers. Phase 110 owns the launch path
		// before anything of this ships inside the app.
		logline("STUBREGISTER stub=%d plugin=%s", id, line + 9);
		send_line(c->sock, "OK stub=%d\n", id);
		return;
	}
	if (!strncmp(line, "INVOKE ", 7) || !strncmp(line, "NOTIFY ", 7)) {
		int isInv = line[0] == 'I';
		int id = 0, arg = 0;
		sscanf(line + 7, "%d %d", &id, &arg);
		Stub *s = stub_for_idx(id);
		if (s && s->sock >= 0) {
			send_line(s->sock, "%s %d\n", isInv ? "INVOKE" : "NOTIFY", arg);
			send_line(c->sock, "OK sent\n");
		} else {
			send_line(c->sock, "ERR nostub\n");
		}
		return;
	}
	if (!strncmp(line, "QUERY", 5)) {
		send_line(c->sock, "QUERY len=%lld caret=%lld indent=%lld lines=%lld\n",
		          (long long)sci_main(SCI_GETLENGTH, 0, 0),
		          (long long)sci_main(SCI_GETCURRENTPOS, 0, 0),
		          (long long)sci_main(SCI_GETINDENT, 0, 0),
		          (long long)sci_main(SCI_GETLINECOUNT, 0, 0));
		return;
	}
	if (!strncmp(line, "KILL ", 5)) {
		int id = 0;
		sscanf(line + 5, "%d", &id);
		Stub *s = stub_for_idx(id);
		// The harness launches the stubs now, so the daemon holds no pid for
		// them; a kill(0, ...) here would mean the whole process group, which
		// is how this harness died three times before the pid was guarded.
		if (s && s->alive && s->pid > 0) {
			kill(s->pid, SIGKILL);
			s->alive = 0;
			logline("STUBDOWN stub=%d killed=1", s->id);
			send_line(c->sock, "OK killed\n");
		} else {
			send_line(c->sock, "ERR nopid\n");
		}
		return;
	}
	if (!strcmp(line, "SHUTDOWN")) {
		logline("SHUTDOWN\n");
		exit(0);
	}
}

static void *reader_thread(void *arg)
{
	Conn *c = (Conn *)arg;
	for (;;) {
		char tmp[4096];
		ssize_t k = recv(c->sock, tmp, sizeof tmp, 0);
		if (k <= 0)
			break;
		for (ssize_t i = 0; i < k; ++i) {
			if (c->used < (int)sizeof c->buf - 1)
				c->buf[c->used++] = tmp[i];
			if (tmp[i] == '\n' || c->used == (int)sizeof c->buf - 1) {
				c->buf[c->used] = '\0';
				if (c->isStub)
					handle_data_line(c, c->buf);
				else
					handle_ctrl_line(c, c->buf);
				c->used = 0;
			}
		}
	}
	if (c->isStub) {
		Stub *s = stub_for_idx(c->stubIdx);
		if (s)
			s->alive = 0;
		logline("STUBDOWN stub=%d eof=1", c->stubIdx);
	}
	close(c->sock);
	free(c);
	return NULL;
}

static pthread_t spawn_reader(int sock, int isStub, int stubIdx)
{
	Conn *c = (Conn *)calloc(1, sizeof(Conn));
	c->sock = sock;
	c->isStub = isStub;
	c->stubIdx = stubIdx;
	pthread_t t;
	pthread_create(&t, NULL, reader_thread, c);
	pthread_detach(t);
	return t;
}

struct AA { int port; int isStub; };

static void accept_loop(int port, int isStub);

static void *accept_thread(void *arg)
{
	struct AA *a = (struct AA *)arg;
	accept_loop(a->port, a->isStub);
	return NULL;
}

static void accept_loop(int port, int isStub)
{
	int sock = socket(AF_INET, SOCK_STREAM, 0);
	int one = 1;
	setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
	struct sockaddr_in a;
	memset(&a, 0, sizeof a);
	a.sin_family = AF_INET;
	a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
	a.sin_port = htons((unsigned short)port);
	if (bind(sock, (struct sockaddr *)&a, sizeof a) != 0) {
		logline("BIND-FAIL port=%d", port);
		exit(3);
	}
	listen(sock, 8);
	for (;;) {
		int cs = accept(sock, NULL, NULL);
		if (cs < 0)
			continue;
		if (isStub) {
			pthread_mutex_lock(&g_lock);
			int idx = -1;
			for (int k = 0; k < g_nstubs; ++k)
				if (g_stubs[k].sock < 0) {
					idx = k;
					break;
				}
			pthread_mutex_unlock(&g_lock);
			if (idx >= 0 && idx < 8) {
				g_stubs[idx].sock = cs;
				spawn_reader(cs, 1, idx);
			} else {
				send_line(cs, "ERR noid\n");
				close(cs);
			}
		} else {
			spawn_reader(cs, 0, -1);
		}
	}
}

int main(int argc, char **argv)
{
	const char *logpath = NULL, *wine = NULL, *stub = NULL;
	for (int i = 1; i < argc; ++i) {
		if (!strcmp(argv[i], "--port") && i + 1 < argc)
			g_dataPort = atoi(argv[++i]);
		else if (!strcmp(argv[i], "--control") && i + 1 < argc)
			g_ctrlPort = atoi(argv[++i]);
		else if (!strcmp(argv[i], "--log") && i + 1 < argc)
			logpath = argv[++i];
		else if (!strcmp(argv[i], "--wine") && i + 1 < argc)
			wine = argv[++i];
		else if (!strcmp(argv[i], "--stubexe") && i + 1 < argc)
			stub = argv[++i];
	}
	if (!g_dataPort || !g_ctrlPort || !logpath || !wine || !stub) {
		fprintf(stderr, "usage: bridgedaemon --port P --control C --log L "
		                "--wine W --stubexe S\n");
		return 2;
	}
	g_wineBin = wine;
	g_stubExe = stub;
	g_log = fopen(logpath, "w");
	setvbuf(g_log, NULL, _IOLBF, 0);

	@autoreleasepool {
		[NSApplication sharedApplication];
		[NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];

		NSWindow *win = [[NSWindow alloc]
			initWithContentRect:NSMakeRect(0, 0, 800, 600)
			          styleMask:NSWindowStyleMaskTitled
			          backing:NSBackingStoreBuffered defer:NO];
		g_sv = [[ScintillaView alloc] initWithFrame:NSMakeRect(0, 0, 800, 600)];
		[win setContentView:g_sv];

		const char *doc = "alpha\n  beta\n\tgamma\n";
		sci(SCI_SETTEXT, 0, (sptr_t)doc);
		sci(SCI_EMPTYUNDOBUFFER, 0, 0);

		logline("DAEMON up port=%d control=%d", g_dataPort, g_ctrlPort);

		// Accept threads start only once the view and the main loop exist, so
		// their first editor hop lands on a live main thread.
		struct AA *d = (struct AA *)calloc(1, sizeof *d);
		struct AA *c = (struct AA *)calloc(1, sizeof *c);
		d->port = g_dataPort; d->isStub = 1;
		c->port = g_ctrlPort; c->isStub = 0;
		pthread_t t1, t2;
		pthread_create(&t1, NULL, accept_thread, d);
		pthread_create(&t2, NULL, accept_thread, c);
		pthread_detach(t1);
		pthread_detach(t2);

		[NSApp run];
	}
	return 0;
}