// NppPluginBridge.mm — the bridge provider, in the application.
//
// Phase 110. The prototype of phase 109 proved the shape on real PE plugins:
// a stub process under Wine forwards every Win32-range message a plugin sends
// as a raw code over a loopback socket, and the native half answers from the
// real editor. This file is that native half, living in the app: the stubs are
// spawned and supervised here, the answers go into the LIVE document (the
// active NppEditorView — the Scintilla the user is typing in), the provider
// list sits beside the native loader's list without touching it, and a stub
// that dies dies alone.
//
// Threading: one reader thread per stub connection; every editor call hops to
// the main thread (Scintilla is not thread-safe and the cocoa frontend lives
// there) through dispatch_sync, and the answer goes back on the connection's
// own thread. The main thread runs the app's own loop — there is no second
// run loop here, which is the difference from the prototype's daemon.
//
// The heap rule for string-returning NPPM messages (phase 109's first work
// item): the manager sends the string BY VALUE ("STR <text>"), the stub
// allocates the UTF-16 copy on the Wine heap, and the plugin frees it with its
// own free(). No pointer ever crosses the boundary. NPPM_GETPLUGINSCONFIGDIR
// — the message Indent By Fold dereferenced a zero answer from in phase 109 —
// is answered by it, and qa/phase110 verifies with that very plugin surviving
// its first command.
#import "NppPluginBridge.h"
#import <CommonCrypto/CommonDigest.h>
#import "NppViewManager.h"
#import "NppEditorView.h"

#include "Parameters.h"

#include <arpa/inet.h>
#include <dispatch/dispatch.h>
#include <netinet/in.h>
#include <pthread.h>
#include <signal.h>
#include <spawn.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

#define WM_USER_W 0x0400
// The NPPM ids live above the NPPMSG base (WM_USER+1000): GETNPPVERSION is
// NPPMSG+50 = 2074, not WM_USER+50. Measured the hard way in phase 111: the
// bridge's first defines omitted the base, so the plugin's NPPM_GETPLUGINCONFIGDIR
// (2070) fell into the UNIMPL default, answered 0 — and Indent By Fold faulted
// on the zero exactly as it did in phase 109. The fault was never cross-heap
// and never a missing host surface: it was this offset.
#define NPPMSG_OFF 1000
#define NPPM_GETNPPVERSION (WM_USER_W + NPPMSG_OFF + 50)     // 2074
#define NPPM_GETCURRENTSCINTILLA (WM_USER_W + NPPMSG_OFF + 4) // 2028
#define NPPM_SETMENUITEMCHECK (WM_USER_W + NPPMSG_OFF + 40)   // 2064
#define NPPM_GETPLUGINSCONFIGDIR (WM_USER_W + NPPMSG_OFF + 46) // 2070
#define NPPN_FILEOPENED 1004
// The synthetic menu-id range the bridge's rows carry: slot * 0x10000 + the
// command's index in the plugin's own list. Chosen far above every IDM_ so no
// native command can collide; nppInvoke: routes this range to the bridge.
#define NPP_BRIDGE_CMD_BASE 0x70000000

struct P110Stub {
	int id;
	pid_t pid;
	int sock;
	char name[192];
	char path[1024];
	int funcs;
	int alive;
	// Phase 111 — the command surface: the plugin's own FuncItem list, names
	// and ids in order, plus the check state the plugin sets with
	// NPPM_SETMENUITEMCHECK. The menu rebuild reads these; nothing here
	// interprets them beyond carrying them.
	int cmdIds[64];
	int ncmds;
	char cmdNames[64][128];
	int checkIds[64];
	int checkVals[64];
	int nchecks;
};

struct P110Accept {
	NppPluginBridge *self;
	int sock;        // the listener start() already bound; the thread accepts on it
	int isStub;
};

@interface NppPluginBridge () {
	struct P110Stub _stubs[8];
	int _nstubs;
	NSString *_wineBin;
	NSString *_stubExe;
	int _dataPort;
	NSString *_islLastState;
	pthread_mutex_t _lock;
	int _dataSock;
	int _ctrlSock;
	BOOL _running;
}
- (NSString *)frameWineString;
- (void)sendFrameToAllStubs;
- (void)p110_ctrl:(NSString *)line;
@end

@implementation NppPluginBridge

+ (instancetype)shared
{
	static NppPluginBridge *once = nil;
	static dispatch_once_t token;
	dispatch_once(&token, ^{
		once = [[NppPluginBridge alloc] init];
	});
	return once;
}

- (instancetype)init
{
	if ((self = [super init])) {
		pthread_mutex_init(&_lock, NULL);
		_nstubs = 0;
		_dataSock = _ctrlSock = -1;
		_running = NO;
	}
	return self;
}

- (void)dealloc
{
	[self stop];
}

// ---- logging: the harness reads stderr, the way every harness here does -----
static void blog(NSString *fmt, ...)
{
	char buf[1024];
	va_list ap;
	va_start(ap, fmt);
	vsnprintf(buf, sizeof buf, [fmt UTF8String], ap);
	va_end(ap);
	fprintf(stderr, "bridge: %s\n", buf);
	fflush(stderr);
}

// ---- socket line helpers ----------------------------------------------------
static int p110_send(int sock, const char *fmt, ...)
{
	char buf[8192];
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

// ---- the live editor, on the main thread ------------------------------------
static long p110_sci_live(unsigned int code, unsigned long long w, long long l)
{
	__block long r = -1;
	dispatch_sync(dispatch_get_main_queue(), ^{
		NppViewManager *vm = (NppViewManager *)NppPluginBridge.shared.activeViewManager;
		NppEditorView *view = vm.editView;
		if (!view) {
			r = -1;
			return;
		}
		@try {
			r = (long)[view message:code wParam:(uptr_t)w lParam:(sptr_t)l];
		} @catch (NSException *e) {
			r = -1;
		}
	});
	return r;
}

static long p110_nppm(unsigned int code, long long w, long long l)
{
	(void)w; (void)l;
	switch (code) {
	case NPPM_GETNPPVERSION:
		return (8 << 24) | (9 << 16) | (9 << 8) | 1;   // 8.9.9.1, the ported release
	case NPPM_GETCURRENTSCINTILLA:
		return 1;                       // opaque to the caller; main is the one
	case NPPM_SETMENUITEMCHECK:
		return 1;                       // a setter; the check state is the menu's
	default:
		return 0;
	}
}

// ---- one stub connection ----------------------------------------------------
static void p110_handle_line(struct P110Stub *s, const char *line)
{
	if (!strncmp(line, "INFO ", 5)) {
		const char *n = strstr(line, "name=");
		const char *f = strstr(line, "funcs=");
		const char *cm = strstr(line, "cmds=");
		const char *ids = strstr(line, " ids=");
		pthread_mutex_lock(&NppPluginBridge.shared->_lock);
		if (s) {
			// The name field is LAST on the INFO line, so the remainder of the
			// line is the name whole — spaces included ("&Indent By Fold",
			// "Auto Detect Indention"). Cutting at the first space put "&Indent"
			// in the menu (measured); the stub's line order is the contract.
			const char *np = n ? n + 5 : "?";
			int nl = (int)strlen(np);
			// The remainder is the name whole, but a trailing newline or space
			// riding the line would split every log line this name lands on
			// (measured: the prov lines arrived broken after the name, twice,
			// across two rebuilds, and the culprit was a \n inside the name).
			while (nl > 0 && (np[nl - 1] == '\n' || np[nl - 1] == '\r' ||
			                  np[nl - 1] == ' ' || np[nl - 1] == '\t'))
				nl--;
			if (nl > (int)sizeof s->name - 1)
				nl = (int)sizeof s->name - 1;
			memcpy(s->name, np, nl);
			s->name[nl] = '\0';
			s->funcs = f ? atoi(f + 6) : 0;
			if (cm) {
				const char *q = cm + 5;
				while (*q && s->ncmds < 64) {
					s->cmdIds[s->ncmds++] = (int)strtol(q, (char **)&q, 10);
					if (*q == ',')
						q++;
				}
			}
			if (ids) {
				// '|'-separated names; an empty entry is a separator row, not a
				// command, and the menu rebuild skips those as separators.
				const char *q = ids + 5;
				int ni = 0;
				while (*q && ni < 64) {
					const char *bar = strchr(q, '|');
					size_t len = bar ? (size_t)(bar - q) : strlen(q);
					if (len > 127)
						len = 127;
					memcpy(s->cmdNames[ni], q, len);
					s->cmdNames[ni][len] = '\0';
					ni++;
					if (!bar)
						break;
					q = bar + 1;
				}
				s->ncmds = ni;
			}
		}
		pthread_mutex_unlock(&NppPluginBridge.shared->_lock);
		blog(@"stub=%d loaded name=%s funcs=%d", s ? s->id : -1,
		     n ? n + 5 : "?", f ? atoi(f + 6) : 0);
		return;
	}
	if (!strncmp(line, "ISL ", 4)) {
		// A plugin window: the island registry's report. Log it and answer with
		// the app's frame in Wine coordinates so the stub can clamp the island
		// inside it — the discipline of 2026-12-25, applied to plugin windows.
		const char *sp = strchr(line + 4, ' ');
		NSString *hwnd = sp ? [NSString stringWithUTF8String:
		                       std::string(line + 4, sp).c_str()] : @"?";
		NSString *title = sp ? [NSString stringWithUTF8String:sp + 1] : @"";
		blog(@"isl stub=%d hwnd=%s title=%s", s ? s->id : -1,
		     hwnd.UTF8String, title.UTF8String);
		p110_send(s->sock, "FRAME %s\n", [[NppPluginBridge.shared frameWineString] UTF8String]);
		return;
	}
	if (!strncmp(line, "SCI ", 4) || !strncmp(line, "NPPM ", 5)) {
		int isSci = line[0] == 'S';
		unsigned int code = 0;
		unsigned long long w = 0, l = 0;
		sscanf(line + (isSci ? 4 : 5), "%u %llu %llu", &code, &w, &l);
		if (!isSci && code == NPPM_GETPLUGINSCONFIGDIR) {
			// The measured convention, from the plugin's own source
			// (ffes/indentbyfold, NppMessager.cpp:89-91): the caller passes a
			// buffer and its capacity (wParam) and a pointer (lParam), and the
			// HOST WRITES INTO IT. Nothing is allocated, nothing is freed, and
			// no pointer crosses the boundary: the stub writes the UTF-16 copy
			// into the caller's own buffer in its own process. The old by-value
			// STR rule was wrong for this message and for this class of
			// message; measured against the plugin that faulted on the zero.
			std::string cfg(std::begin(NppParameters::getInstance().getCmdSettingsDir()),
			                std::end(NppParameters::getInstance().getCmdSettingsDir()));
			p110_send(s->sock, "STRBUF %llu %llu %s\n", (unsigned long long)l,
			          (unsigned long long)w, cfg.c_str());
			blog(@"stub=%d nppm=%u res=STRBUF(into-caller-buffer)", s ? s->id : -1, code);
			return;
		}
		if (!isSci && code == 2064) {
			// NPPM_SETMENUITEMCHECK: the plugin sets the check state of one of
			// its own commands (w = cmdID, l = checked). Record it and announce
			// it with the SYNTHETIC menu id the rebuild uses, so the tick lands
			// on the bridge's row and nowhere else.
			struct P110Stub *cs = s;
			int synth = -1;
			pthread_mutex_lock(&NppPluginBridge.shared->_lock);
			if (cs) {
				for (int k = 0; k < cs->ncmds; ++k)
					if (cs->cmdIds[k] == (int)w)
						synth = NPP_BRIDGE_CMD_BASE + cs->id * 0x10000 + k;
				for (int k = 0; k < cs->nchecks; ++k)
					if (cs->checkIds[k] == (int)w) {
						cs->checkVals[k] = (int)l;
						break;
					}
				if (cs->nchecks < 64 && synth >= 0) {
					cs->checkIds[cs->nchecks] = (int)w;
					cs->checkVals[cs->nchecks] = (int)l;
					cs->nchecks++;
				}
			}
			pthread_mutex_unlock(&NppPluginBridge.shared->_lock);
			if (synth >= 0)
				[[NSNotificationCenter defaultCenter]
				    postNotificationName:@"NppPluginBridgeCheckChanged"
				    object:nil
				    userInfo:@{@"cmd": @(synth), @"checked": @(l != 0)}];
			blog(@"stub=%d nppm=2064 cmd=%d checked=%d -> synth=%d",
			     s ? s->id : -1, (int)w, (int)l, synth);
			p110_send(s->sock, "RESULT 1\n");
			return;
		}
		long res = isSci ? p110_sci_live(code, w, (long long)l)
		                 : p110_nppm(code, (long long)w, (long long)l);
		if (isSci)
			blog(@"stub=%d sci=%u res=%ld", s ? s->id : -1, code, res);
		else if (res == 0)
			blog(@"stub=%d nppm=%u UNIMPL res=0", s ? s->id : -1, code);
		else
			blog(@"stub=%d nppm=%u res=%ld", s ? s->id : -1, code, res);
		p110_send(s->sock, "RESULT %ld\n", res);
		return;
	}
	if (!strncmp(line, "DONE ", 5)) {
		blog(@"stub=%d done cmd=%s", s ? s->id : -1, line + 9);
		return;
	}
	if (!strncmp(line, "CRASH ", 6) || !strcmp(line, "BYE")) {
		blog(@"stub=%d down (crash or bye) — isolated, the app does not feel it",
		     s ? s->id : -1);
		pthread_mutex_lock(&NppPluginBridge.shared->_lock);
		if (s)
			s->alive = 0;
		pthread_mutex_unlock(&NppPluginBridge.shared->_lock);
		return;
	}
}

struct P110Conn {
	int sock;
	NppPluginBridge *self;
};

// Claim a slot for a connection by the plugin path its stub announced with
// HELLO: connection order is not spawn order (measured in phase 110 — two
// slots swapped names), the path is. A stub that never says HELLO falls back
// to the next free slot, so an old stub still behaves.
static struct P110Stub *p110_claim_slot(NppPluginBridge *self, const char *path)
{
	pthread_mutex_lock(&self->_lock);
	struct P110Stub *found = NULL;
	if (path && *path) {
		char clean[1024];
		snprintf(clean, sizeof clean, "%s", path);
		if (!strncmp(clean, "Z:", 2))
			memmove(clean, clean + 2, strlen(clean) - 1);
		// Basename, not the whole path: the announced path and the configured
		// one differ by prefix or symlink expansion in ways no comparison
		// should have to survive, and the file name is unique per plugin.
		const char *bn = strrchr(clean, '/');
		bn = bn ? bn + 1 : clean;
		for (int k = 0; k < self->_nstubs; ++k) {
			const char *sb = strrchr(self->_stubs[k].path, '/');
			sb = sb ? sb + 1 : self->_stubs[k].path;
			if (!strcmp(sb, bn)) {
				found = &self->_stubs[k];
				break;
			}
		}
	}
	if (!found) {
		for (int k = 0; k < self->_nstubs; ++k)
			if (self->_stubs[k].sock < 0) {
				found = &self->_stubs[k];
				break;
			}
		if (!found && self->_nstubs < 8)
			found = &self->_stubs[self->_nstubs++];
	}
	pthread_mutex_unlock(&self->_lock);
	return found;
}

static void *p110_reader(void *arg)
{
	struct P110Conn *cc = (struct P110Conn *)arg;
	NppPluginBridge *self = cc->self;
	struct P110Stub *s = NULL;
	char rb[4096];
	char sb[8192];
	int used = 0;
	BOOL attached = NO;
	for (;;) {
		ssize_t k = recv(cc->sock, rb, sizeof rb, 0);
		if (k <= 0)
			break;
		for (ssize_t i = 0; i < k; ++i) {
			if (used < (int)sizeof sb - 1)
				sb[used++] = rb[i];
			if (rb[i] == '\n' || used == (int)sizeof sb - 1) {
				sb[used] = '\0';
				if (!attached) {
					attached = YES;
					if (!strncmp(sb, "HELLO ", 6)) {
						s = p110_claim_slot(self, sb + 6);
						pthread_mutex_lock(&self->_lock);
						if (s) {
							s->sock = cc->sock;
							s->alive = 1;
						}
						pthread_mutex_unlock(&self->_lock);
						blog(@"stub=%d attached by path=%s", s ? s->id : -1, sb + 6);
					} else {
						s = p110_claim_slot(self, NULL);
						pthread_mutex_lock(&self->_lock);
						if (s) {
							s->sock = cc->sock;
							s->alive = 1;
						}
						pthread_mutex_unlock(&self->_lock);
					}
					if (s) {
						used = 0;
						continue;
					}
				}
				p110_handle_line(s, sb);
				used = 0;
			}
		}
	}
	blog(@"stub=%d eof — marked down", s ? s->id : -1);
	if (s) {
		pthread_mutex_lock(&self->_lock);
		s->alive = 0;
		s->sock = -1;
		pthread_mutex_unlock(&self->_lock);
	}
	close(cc->sock);
	free(cc);
	return NULL;
}

// ---- listeners --------------------------------------------------------------
static int p110_listen(int port)
{
	int sock = socket(AF_INET, SOCK_STREAM, 0);
	int one = 1;
	setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
	struct sockaddr_in a;
	memset(&a, 0, sizeof a);
	a.sin_family = AF_INET;
	a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
	a.sin_port = htons((unsigned short)port);
	if (bind(sock, (struct sockaddr *)&a, sizeof a) != 0 || listen(sock, 8) != 0) {
		close(sock);
		return -1;
	}
	return sock;
}

static int p110_port_of(int sock)
{
	struct sockaddr_in a;
	socklen_t alen = sizeof a;
	getsockname(sock, (struct sockaddr *)&a, &alen);
	return ntohs(a.sin_port);
}

static void *p110_accept_thread(void *arg)
{
	struct P110Accept *aa = (struct P110Accept *)arg;
	NppPluginBridge *self = aa->self;
	int sock = aa->sock;
	for (;;) {
		int cs = accept(sock, NULL, NULL);
		if (cs < 0)
			continue;
		if (aa->isStub) {
			struct P110Conn *cc = (struct P110Conn *)calloc(1, sizeof *cc);
			cc->sock = cs;
			cc->self = self;
			pthread_t t;
			pthread_create(&t, NULL, p110_reader, cc);
			pthread_detach(t);
		} else {
			// control channel: one connection, newline-terminated commands,
			// read until the peer closes — the harness sends several commands
			// on one connection, and a reader that closed after the first
			// batch broke the pipe on the second (measured).
			char rb[4096];
			char sb[4096];
			int used = 0;
			for (;;) {
				ssize_t k = recv(cs, rb, sizeof rb, 0);
				if (k <= 0)
					break;
				for (ssize_t i = 0; i < k; ++i) {
					if (used < (int)sizeof sb - 1)
						sb[used++] = rb[i];
					if (rb[i] == '\n') {
						sb[used] = '\0';
						[self p110_ctrl:[NSString stringWithUTF8String:sb]];
						used = 0;
					}
				}
			}
			if (used > 0) {
				sb[used] = '\0';
				[self p110_ctrl:[NSString stringWithUTF8String:sb]];
			}
			close(cs);
		}
	}
}

// ---- control channel (the harness and phase 111's routing drive it) ---------
// Replies ride on the log: one surface for every claim, like every harness
// here, rather than a second protocol nobody else reads.
- (void)p110_ctrl:(NSString *)line
{
	if ([line hasPrefix:@"LIST"]) {
		for (NSDictionary *p in [self providers])
			blog(@"ctrl provider name=%s alive=%d funcs=%d",
			     [p[@"name"] UTF8String], [p[@"alive"] intValue],
			     [p[@"funcs"] intValue]);
		return;
	}
	if ([line hasPrefix:@"INVOKE "]) {
		int id = 0, cmd = 0;
		sscanf([line UTF8String], "INVOKE %d %d", &id, &cmd);
		pthread_mutex_lock(&_lock);
		BOOL ok = id >= 0 && id < _nstubs && _stubs[id].alive && _stubs[id].sock >= 0;
		if (ok)
			p110_send(_stubs[id].sock, "INVOKE %d\n", cmd);
		pthread_mutex_unlock(&_lock);
		blog(@"ctrl invoke id=%d cmd=%d ok=%d", id, cmd, ok);
		return;
	}
	if ([line hasPrefix:@"NOTIFY "]) {
		int code = 0;
		sscanf([line UTF8String], "NOTIFY %d", &code);
		pthread_mutex_lock(&_lock);
		for (int k = 0; k < _nstubs; ++k)
			if (_stubs[k].alive && _stubs[k].sock >= 0)
				p110_send(_stubs[k].sock, "NOTIFY %d\n", code);
		pthread_mutex_unlock(&_lock);
		blog(@"ctrl notify code=%d broadcast", code);
		return;
	}
	if ([line hasPrefix:@"KILL "]) {
		int id = 0;
		sscanf([line UTF8String], "KILL %d", &id);
		pthread_mutex_lock(&_lock);
		if (id >= 0 && id < _nstubs) {
			struct P110Stub *s = &_stubs[id];
			if (s->sock >= 0) {
				shutdown(s->sock, SHUT_RDWR);
				close(s->sock);
				s->sock = -1;
			}
			blog(@"ctrl kill id=%d graceful-first", id);
		}
		pthread_mutex_unlock(&_lock);
		usleep(700000);
		pthread_mutex_lock(&_lock);
		if (id >= 0 && id < _nstubs && _stubs[id].pid > 0) {
			kill(_stubs[id].pid, SIGKILL);
			_stubs[id].alive = 0;
			blog(@"ctrl kill id=%d signal-after-grace", id);
		}
		pthread_mutex_unlock(&_lock);
		return;
	}
	if ([line hasPrefix:@"INSTALL "]) {
		// INSTALL <name> <repository> <version> — the same road the Admin
		// dialog's button drives; the harness drives it headlessly and reads
		// the log, which is the claim surface.
		NSString *rest = [line substringFromIndex:8];
		NSArray *parts = [rest componentsSeparatedByString:@" "];
		if (parts.count >= 3)
			[self installCatalogName:parts[0] repository:parts[1] version:parts[2]
			                completion:^(NSString *status) {
			blog(@"install: completion name=%s status=%s",
			     [parts[0] UTF8String], status.UTF8String);
			}];
		return;
	}
	if ([line hasPrefix:@"REMOVE "]) {
		NSString *trimmed = [[line substringFromIndex:7]
		                     stringByTrimmingCharactersInSet:
		                         [NSCharacterSet whitespaceAndNewlineCharacterSet]];
		const char *tb = [trimmed UTF8String];
		size_t tl = tb ? strlen(tb) : 0;
		blog(@"install: remove ctrl line-len=%zu trimmed-len=%zu last-byte=%02x",
		     [line length], tl, tl ? (unsigned char)tb[tl - 1] : 0);
		[self removeInstalled:trimmed];
		return;
	}
	if ([line hasPrefix:@"MOVEFRAME "]) {
		// Phase 113's seam: move the app window; the move notification sends the
		// new frame to every stub, and the stubs clamp their islands into it.
		int dx = 0, dy = 0;
		sscanf([line UTF8String] + 10, "%d %d", &dx, &dy);
		// AppKit on the main thread, measured the hard way: setFrameOrigin from
		// the control reader thread hung that thread where it stood, and every
		// command after it went unread.
		dispatch_async(dispatch_get_main_queue(), ^{
			NSWindow *w = [NSApp mainWindow] ?: [NSApp orderedWindows].firstObject;
			if (w) {
				NSRect r = [w frame];
				[w setFrameOrigin:NSMakePoint(r.origin.x + dx, r.origin.y + dy)];
			}
		});
		blog(@"isl moveframe dx=%d dy=%d", dx, dy);
		return;
	}
	if ([line hasPrefix:@"PROV"]) {
		for (NSDictionary *p in [self providers]) {
			// Assembled with plain snprintf and written with fputs: blog()'s
			// variadic path truncated this line after the name twice (measured,
			// twice, across two rebuilds), and a claim whose transport cannot be
			// trusted is not a claim. One format, one buffer, one write.
			char linebuf[2048];
			NSMutableString *checks = [NSMutableString string];
			for (NSDictionary *c in p[@"checks"])
				[checks appendFormat:@"%d:%d ", [c[@"id"] intValue], [c[@"checked"] boolValue]];
			// One buffer, one write, newline included: fputs and fputc are two
			// locked calls, and a reader thread's log line landed between them
			// (measured — the prov lines arrived split across two log lines, and
			// a claim read line-wise could never see its own tail).
			snprintf(linebuf, sizeof linebuf,
			         "prov2: name=%s alive=%d cmds=%lu checks=[%s]\n",
			         [p[@"name"] UTF8String] ?: "?",
			         (int)[p[@"alive"] boolValue],
			         (unsigned long)[p[@"names"] count],
			         [checks UTF8String] ?: "");
			fputs(linebuf, stderr);
			fflush(stderr);
		}
		return;
	}
	if ([line hasPrefix:@"SET "]) {
		// Put text in the live document so a harness can prove a bridged
		// command edits the buffer the user is looking at, not a shadow.
		NSString *txt = [line substringFromIndex:4];
		// The control channel is line-based, so newlines ride escaped and are
		// unescaped here — a multi-line document over one line of protocol.
		txt = [txt stringByReplacingOccurrencesOfString:@"\\n" withString:@"\n"];
		p110_sci_live(SCI_SETTEXT, 0, (long long)[txt UTF8String]);
		p110_sci_live(SCI_EMPTYUNDOBUFFER, 0, 0);
		blog(@"ctrl set chars=%lu", (unsigned long)[txt length]);
		return;
	}
	if ([line hasPrefix:@"DOC"]) {
		blog(@"ctrl doc len=%ld lines=%ld indent0=%ld indent1=%ld",
		     p110_sci_live(SCI_GETLENGTH, 0, 0),
		     p110_sci_live(SCI_GETLINECOUNT, 0, 0),
		     p110_sci_live(SCI_GETLINEINDENTATION, 0, 0),
		     p110_sci_live(SCI_GETLINEINDENTATION, 1, 0));
		return;
	}
	blog(@"ctrl unknown line");
}

// ---- lifecycle --------------------------------------------------------------
- (void)start
{
	if (_running)
		return;
	_running = YES;
	const std::wstring &dir = NppParameters::getInstance().getCmdSettingsDir();
	if (dir.empty()) {
		blog(@"start: no settings dir — no bridge");
		return;
	}
	std::string base(dir.begin(), dir.end());
	std::string cfgPath = base + "/bridge.json";
	NSDictionary *json = nil;
	NSData *data = [NSData dataWithContentsOfFile:
	                 [NSString stringWithUTF8String:cfgPath.c_str()]];
	if (data)
		json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
	NSArray *plugins = json[@"plugins"];
	if (![plugins isKindOfClass:[NSArray class]]) {
		blog(@"start: no bridge.json or no plugins — native path only");
		return;
	}

	// Wine: env first (tests and the dev copy), then the bundle's Resources/wine
	// (phase 110's packaging). A missing Wine is logged, not fatal — the native
	// path never depended on this file existing.
	NSString *wine = getenv("NPP_QA_P110_WINE") ?
		[NSString stringWithUTF8String:getenv("NPP_QA_P110_WINE")] : nil;
	NSString *bundleWine = [[NSBundle mainBundle] pathForResource:@"wine" ofType:nil];
	if (!wine && bundleWine)
		wine = [bundleWine stringByAppendingPathComponent:@"bin/wine"];
	NSString *stubexe = getenv("NPP_QA_P110_STUB") ?
		[NSString stringWithUTF8String:getenv("NPP_QA_P110_STUB")] :
		[[NSBundle mainBundle] pathForResource:@"stubhost" ofType:@"exe"];
	if (!wine || ![[NSFileManager defaultManager] fileExistsAtPath:wine]) {
		blog(@"start: no Wine available — bridged plugins stay dark");
		return;
	}
	if (!stubexe || ![[NSFileManager defaultManager] fileExistsAtPath:stubexe]) {
		blog(@"start: no stubhost.exe available — bridged plugins stay dark");
		return;
	}

	_dataSock = p110_listen(0);
	_ctrlSock = p110_listen(0);
	if (_dataSock < 0 || _ctrlSock < 0) {
		blog(@"start: listeners failed");
		return;
	}
	int dataPort = p110_port_of(_dataSock);
	[self islRegisterObservers];
	// The install road spawns stubs too, long after boot: the resolved paths
	// and the port are instance state, not locals of start() (measured: the
	// install road's first spawn failed rc=14 on a nil wine path because the
	// assignment lived only in a patch that never landed).
	_dataPort = dataPort;
	_wineBin = wine;
	_stubExe = stubexe;

	// Two passes, because a stub can connect the moment it spawns: every slot
	// must exist before any stub is alive, or a fast stub's HELLO finds an
	// unfinished table and falls back into the wrong slot (measured: the two
	// plugins swapped names between runs). Pass one builds the table; pass two
	// spawns.
	int enabled[8];
	int n_enabled = 0;
	for (NSDictionary *p in plugins) {
		if (![p[@"enabled"] boolValue])
			continue;
		if (_nstubs >= 8)
			break;
		struct P110Stub *s = &_stubs[_nstubs];
		memset(s, 0, sizeof *s);
		s->id = _nstubs;
		s->alive = 1;
		s->sock = -1;
		snprintf(s->path, sizeof s->path, "%s", [p[@"path"] UTF8String] ?: "");
		snprintf(s->name, sizeof s->name, "%s", [p[@"name"] UTF8String] ?: "?");
		enabled[n_enabled++] = _nstubs;
		_nstubs++;
	}

	for (int k = 0; k < n_enabled; ++k)
		[self spawnStub:&_stubs[enabled[k]]];

	struct P110Accept *d = (struct P110Accept *)calloc(1, sizeof *d);
	d->self = self; d->sock = _dataSock; d->isStub = 1;
	struct P110Accept *c = (struct P110Accept *)calloc(1, sizeof *c);
	c->self = self; c->sock = _ctrlSock; c->isStub = 0;
	pthread_t t1, t2;
	pthread_create(&t1, NULL, p110_accept_thread, d);
	pthread_create(&t2, NULL, p110_accept_thread, c);
	pthread_detach(t1);
	pthread_detach(t2);
	blog(@"start: bridge up, %d slot(s), data port %d ctrl port %d",
	     _nstubs, dataPort, p110_port_of(_ctrlSock));
}

// One stub's spawn, shared by boot and by the install road: the wine binary,
// the stub host, the port and the plugin path, one process, logged. HOME rides
// in the env: Wine's loader fails early without it and the failure is Wine's
// "Program Error" dialog on the user's desktop (owner report, 2026-12-26).
- (void)spawnStub:(struct P110Stub *)s
{
	char winpath[1280];
	snprintf(winpath, sizeof winpath, "Z:%s", s->path);
	char portbuf[16];
	snprintf(portbuf, sizeof portbuf, "%d", _dataPort);
	std::string base(NppParameters::getInstance().getCmdSettingsDir().begin(),
                 NppParameters::getInstance().getCmdSettingsDir().end());
	std::string prefix = base + "/wine-prefix";
	std::string wp = "WINEPREFIX=" + prefix;
	char *argv[8] = {(char *)[_wineBin fileSystemRepresentation],
	                 (char *)[_stubExe fileSystemRepresentation],
	                 (char *)"--port", portbuf, (char *)"--plugin", winpath, NULL};
	char *envp[6];
	envp[0] = (char *)wp.c_str();
	envp[1] = (char *)"WINEDEBUG=-all";
	envp[2] = (char *)"PATH=/usr/bin:/bin";
	std::string hm = "HOME=" + base;
	envp[3] = (char *)hm.c_str();
	std::string sd = "NPP_QA_P110_SETTINGS=" + base;
	envp[4] = (char *)sd.c_str();
	envp[5] = NULL;
	pid_t pid = -1;
	int sprc = posix_spawn(&pid, argv[0], NULL, NULL, argv, envp);
	if (sprc != 0) {
		s->alive = 0;
		blog(@"start: spawn failed rc=%d for %s", sprc, s->path);
	} else {
		s->pid = pid;
		blog(@"start: stub=%d pid=%d plugin=%s", s->id, (int)pid, s->path);
	}
}

- (void)stop
{
	if (!_running)
		return;
	_running = NO;
	pthread_mutex_lock(&_lock);
	for (int k = 0; k < _nstubs; ++k) {
		// Graceful first: closing the socket ends the stub's recv loop and it
		// exits on its own terms; a SIGKILLed wine process is an abnormal end
		// as far as Wine is concerned, and abnormal ends are what raise Wine's
		// error dialogs. The signal is the last resort after the grace.
		if (_stubs[k].sock >= 0) {
			shutdown(_stubs[k].sock, SHUT_RDWR);
			close(_stubs[k].sock);
			_stubs[k].sock = -1;
		}
	}
	pthread_mutex_unlock(&_lock);
	usleep(500000);
	pthread_mutex_lock(&_lock);
	for (int k = 0; k < _nstubs; ++k) {
		if (_stubs[k].pid > 0)
			kill(_stubs[k].pid, SIGKILL);
	}
	_nstubs = 0;
	pthread_mutex_unlock(&_lock);
	if (_dataSock >= 0)
		close(_dataSock);
	if (_ctrlSock >= 0)
		close(_ctrlSock);
	_dataSock = _ctrlSock = -1;
	blog(@"stop: stubs killed");
}

- (NSArray<NSDictionary *> *)providers
{
	NSMutableArray *out = [NSMutableArray array];
	pthread_mutex_lock(&_lock);
	for (int k = 0; k < _nstubs; ++k) {
		NSMutableArray *names = [NSMutableArray array];
		NSMutableArray *ids = [NSMutableArray array];
		NSMutableArray *checks = [NSMutableArray array];
		for (int i = 0; i < _stubs[k].ncmds; ++i) {
			[names addObject:[NSString stringWithUTF8String:_stubs[k].cmdNames[i]]];
			[ids addObject:@(_stubs[k].cmdIds[i])];
		}
		for (int i = 0; i < _stubs[k].nchecks; ++i)
			[checks addObject:@{@"id": @(_stubs[k].checkIds[i]),
			                    @"checked": @(_stubs[k].checkVals[i] != 0)}];
		[out addObject:@{@"name": [NSString stringWithUTF8String:_stubs[k].name],
		                 @"path": [NSString stringWithUTF8String:_stubs[k].path],
		                 @"alive": @(_stubs[k].alive),
		                 @"funcs": @(_stubs[k].funcs),
		                 @"slot": @(k),
		                 @"names": names,
		                 @"cmdIds": ids,
		                 @"checks": checks}];
	}
	pthread_mutex_unlock(&_lock);
	return out;
}

- (void)notifyDocumentOpened
{
	pthread_mutex_lock(&_lock);
	for (int k = 0; k < _nstubs; ++k)
		if (_stubs[k].alive && _stubs[k].sock >= 0)
			p110_send(_stubs[k].sock, "NOTIFY %d\n", NPPN_FILEOPENED);
	pthread_mutex_unlock(&_lock);
}

// ---- phase 112 — the install road ------------------------------------------
- (NSString *)bridgeJsonPath
{
	std::string base(NppParameters::getInstance().getCmdSettingsDir().begin(),
                 NppParameters::getInstance().getCmdSettingsDir().end());
	return [NSString stringWithUTF8String:(base + "/bridge.json").c_str()];
}

- (NSDictionary *)readBridgeJson
{
	NSData *d = [NSData dataWithContentsOfFile:[self bridgeJsonPath]];
	if (!d)
		return nil;
	id j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
	return [j isKindOfClass:[NSDictionary class]] ? j : nil;
}

- (void)writeBridgeJson:(NSDictionary *)dict
{
	NSData *d = [NSJSONSerialization dataWithJSONObject:dict options:NSJSONWritingPrettyPrinted error:nil];
	[d writeToFile:[self bridgeJsonPath] atomically:YES];
}

- (void)installCatalogName:(NSString *)name repository:(NSString *)repository
                   version:(NSString *)version
                completion:(void (^)(NSString *status))done
{
	// The catalog's version strings carry trailing newlines (measured); the
	// pin compares the bytes it records, so they are trimmed at the door.
	version = [version stringByTrimmingCharactersInSet:
	           [NSCharacterSet whitespaceAndNewlineCharacterSet]];
	name = [name stringByTrimmingCharactersInSet:
	        [NSCharacterSet whitespaceAndNewlineCharacterSet]];
	dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
		blog(@"install: start name=%s version=%s url=%s",
		     name.UTF8String ?: "?", version.UTF8String ?: "?", repository.UTF8String ?: "?");
		std::string base(NppParameters::getInstance().getCmdSettingsDir().begin(),
		                 NppParameters::getInstance().getCmdSettingsDir().end());
		// 1. fetch
		NSData *zip = [NSData dataWithContentsOfURL:[NSURL URLWithString:repository]
		                                    options:0 error:nil];
		if (!zip.length) {
			blog(@"install: fetch-failed name=%s", name.UTF8String ?: "?");
			if (done) done(@"fetch-failed");
			return;
		}
		// 2. the pin: trust on first use, enforced thereafter. A later download
		// of the same version whose hash moved is refused — the tamper road —
		// and a different version re-pins, because an upgrade is a new package.
		unsigned char md[32];
		CC_SHA256([zip bytes], (CC_LONG)[zip length], md);
		NSMutableString *sha = [NSMutableString stringWithCapacity:64];
		for (int i = 0; i < 32; ++i)
			[sha appendFormat:@"%02x", md[i]];
		NSMutableDictionary *json = [[self readBridgeJson] mutableCopy] ?: [NSMutableDictionary dictionary];
		NSMutableDictionary *installs = [json[@"installs"] mutableCopy] ?: [NSMutableDictionary dictionary];
		NSDictionary *rec = installs[name];
		if (rec && [rec[@"version"] isEqualToString:version] &&
		    ![rec[@"sha256"] isEqualToString:sha]) {
			blog(@"install: refused pin-mismatch name=%s recorded=%s fetched=%s",
			     name.UTF8String ?: "?", [rec[@"sha256"] UTF8String] ?: "?", [sha UTF8String]);
			if (done) done(@"refused-pin-mismatch");
			return;
		}
		// 3. extract under the sandbox, the dll the package carries
		NSString *dir = [NSString stringWithFormat:@"%s/bridge-installed/%s",
		                 base.c_str(), name.UTF8String ?: "pkg"];
		[[NSFileManager defaultManager] createDirectoryAtPath:dir
		                      withIntermediateDirectories:YES attributes:nil error:nil];
		NSString *zipPath = [NSTemporaryDirectory() stringByAppendingPathComponent:
		                     [NSString stringWithFormat:@"p112-%@.zip", name]];
		[zip writeToFile:zipPath atomically:YES];
		NSTask *task = [[NSTask alloc] init];
		task.launchPath = @"/usr/bin/unzip";
		task.arguments = @[@"-o", @"-q", zipPath, @"-d", dir];
		[task launch];
		[task waitUntilExit];
		NSArray *items = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:nil];
		NSString *dll = nil;
		for (NSString *it in items)
			if ([it.pathExtension.lowercaseString isEqualToString:@"dll"])
				dll = [dir stringByAppendingPathComponent:it];
		if (!dll) {
			blog(@"install: no-dll-in-package name=%s", name.UTF8String ?: "?");
			if (done) done(@"no-dll");
			return;
		}
		// 4. record, register, spawn live
		installs[name] = @{@"sha256": sha, @"url": repository, @"version": version,
		                   @"path": dll};
		NSMutableArray *plugins = [json[@"plugins"] mutableCopy] ?: [NSMutableArray array];
		NSMutableArray *kept = [NSMutableArray array];
		for (NSDictionary *pl in plugins)
			if (![pl[@"name"] isEqualToString:name])
				[kept addObject:pl];
		[kept addObject:@{@"name": name, @"path": dll, @"enabled": @YES}];
		json[@"plugins"] = kept;
		json[@"installs"] = installs;
		[self writeBridgeJson:json];
		pthread_mutex_lock(&_lock);
		if (_nstubs < 8) {
			struct P110Stub *st = &_stubs[_nstubs];
			memset(st, 0, sizeof *st);
			st->id = _nstubs;
			st->alive = 1;
			st->sock = -1;
			snprintf(st->path, sizeof st->path, "%s", [dll UTF8String]);
			snprintf(st->name, sizeof st->name, "%s", [name UTF8String] ?: "?");
			_nstubs++;
			pthread_mutex_unlock(&_lock);
			[self spawnStub:st];
		} else {
			pthread_mutex_unlock(&_lock);
		}
		blog(@"install: ok name=%s sha=%s path=%s", name.UTF8String ?: "?",
		     [sha UTF8String], [dll UTF8String]);
		if (done) done(@"ok");
	});
}

- (void)removeInstalled:(NSString *)name
{
	blog(@"install: remove name=%s", name.UTF8String ?: "?");
	pthread_mutex_lock(&_lock);
	for (int k = 0; k < _nstubs; ++k) {
		if (_stubs[k].alive && !strcmp(_stubs[k].name, [name UTF8String] ?: "")) {
			if (_stubs[k].pid > 0)
				kill(_stubs[k].pid, SIGKILL);
			if (_stubs[k].sock >= 0) {
				shutdown(_stubs[k].sock, SHUT_RDWR);
				close(_stubs[k].sock);
				_stubs[k].sock = -1;
			}
			_stubs[k].alive = 0;
		}
	}
	pthread_mutex_unlock(&_lock);
	NSMutableDictionary *json = [[self readBridgeJson] mutableCopy] ?: [NSMutableDictionary dictionary];
	NSMutableArray *kept = [NSMutableArray array];
	for (NSDictionary *pl in (json[@"plugins"] ?: [NSArray array])) {
		BOOL match = [pl[@"name"] isEqualToString:name];
		blog(@"install: remove filter entry=[%s] name=[%s] match=%d",
		     [pl[@"name"] UTF8String] ?: "?", [name UTF8String] ?: "?", match);
		if (!match)
			[kept addObject:pl];
	}
	json[@"plugins"] = kept;
	// Telemetry to its own file: the shared log's lines have been measured
	// arriving truncated (the cause is still unknown), and a claim may not rest
	// on a transport that cannot be trusted.
	{
		NSString *dbg = [NSString stringWithFormat:
		                 @"remove-debug: name=[%s] entries=%lu kept=%lu installs-before=%lu",
		                 [name UTF8String] ?: "?",
		                 (unsigned long)[(json[@"plugins"] ?: @[]) count],
		                 (unsigned long)[kept count],
		                 (unsigned long)[(json[@"installs"] ?: @{}) count]];
		std::string base(NppParameters::getInstance().getCmdSettingsDir().begin(),
		                 NppParameters::getInstance().getCmdSettingsDir().end());
		[dbg writeToFile:[NSString stringWithUTF8String:(base + "/remove-debug.txt").c_str()]
		       atomically:YES encoding:NSUTF8StringEncoding error:nil];
	}
	NSMutableDictionary *installs = [json[@"installs"] mutableCopy];
	[installs removeObjectForKey:name];
	if (installs.count)
		json[@"installs"] = installs;
	else
		[json removeObjectForKey:@"installs"];
	[self writeBridgeJson:json];
	blog(@"install: remove wrote bridge.json plugins=%lu installs=%lu",
	     (unsigned long)[json[@"plugins"] count],
	     (unsigned long)[(json[@"installs"] ?: @{}) count]);
	std::string base(NppParameters::getInstance().getCmdSettingsDir().begin(),
                 NppParameters::getInstance().getCmdSettingsDir().end());
	NSString *dir = [NSString stringWithFormat:@"%s/bridge-installed/%s",
	                 base.c_str(), name.UTF8String ?: "pkg"];
	[[NSFileManager defaultManager] removeItemAtPath:dir error:nil];
	blog(@"install: removed name=%s", name.UTF8String ?: "?");
}

// ---- phase 113 — dialog islands: the bridge's half --------------------------
// The app's frame in Wine's screen space (top-left origin, y down): the CG
// rect flipped about the screen's height. Sent to every stub on window
// move/resize and on every island report, so a plugin's windows stay inside
// the app's frame instead of floating over the desktop.
- (NSString *)frameWineString
{
	NSWindow *w = [NSApp mainWindow] ?: [NSApp orderedWindows].firstObject;
	if (!w)
		return @"0 0 0 0";
	NSRect r = [w frame];
	CGFloat h = w.screen.frame.size.height ?: NSScreen.mainScreen.frame.size.height;
	return [NSString stringWithFormat:@"%.0f %.0f %.0f %.0f",
	        r.origin.x, h - NSMaxY(r), r.size.width, r.size.height];
}

- (void)sendFrameToAllStubs
{
	NSString *f = [self frameWineString];
	std::string base(NppParameters::getInstance().getCmdSettingsDir().begin(),
	                 NppParameters::getInstance().getCmdSettingsDir().end());
	[f writeToFile:[NSString stringWithUTF8String:(base + "/isl-frame").c_str()]
	       atomically:YES encoding:NSUTF8StringEncoding error:nil];
	pthread_mutex_lock(&_lock);
	for (int k = 0; k < _nstubs; ++k)
		if (_stubs[k].alive && _stubs[k].sock >= 0)
			p110_send(_stubs[k].sock, "FRAME %s\n", [f UTF8String]);
	pthread_mutex_unlock(&_lock);
}

- (void)islFocusChanged:(NSNotification *)note
{
	// A plugin's dialog belongs to the wine process, so when it takes key the
	// app "resigns active" — a false deactivation, measured: the island hid the
	// moment it opened. The discipline hides the islands only when the front
	// application is neither ours nor one of our own stubs.
	if ([note.name isEqualToString:NSApplicationDidResignActiveNotification]) {
		pid_t front = [NSWorkspace.sharedWorkspace frontmostApplication].processIdentifier;
		pthread_mutex_lock(&_lock);
		BOOL own = NO;
		for (int k = 0; k < _nstubs; ++k)
			if (_stubs[k].pid > 0 && _stubs[k].pid == front)
				own = YES;
		pthread_mutex_unlock(&_lock);
		if (own) {
			blog(@"isl focus: resign by our own wine dialog (pid %d) — island stays",
			     (int)front);
			return;
		}
	}
	NSString *cmd = [note.name isEqualToString:NSApplicationDidResignActiveNotification]
	              ? @"ISLCLOSE" : @"ISLSHOW";
	pthread_mutex_lock(&_lock);
	for (int k = 0; k < _nstubs; ++k)
		if (_stubs[k].alive && _stubs[k].sock >= 0)
			p110_send(_stubs[k].sock, "%s\n", [cmd UTF8String]);
	pthread_mutex_unlock(&_lock);
	// The state file the stub's watchdog polls: a plugin's modal dialog owns
	// the stub's main thread, and with it the socket, until it is closed — the
	// file is the channel that cannot be starved. The stub is told the
	// settings dir at spawn, so it knows where to look.
	NSString *state = [note.name isEqualToString:NSApplicationDidResignActiveNotification]
	                ? @"closed" : @"open";
	std::string base(NppParameters::getInstance().getCmdSettingsDir().begin(),
	                 NppParameters::getInstance().getCmdSettingsDir().end());
	[state writeToFile:[NSString stringWithUTF8String:(base + "/isl-focus").c_str()]
	       atomically:YES encoding:NSUTF8StringEncoding error:nil];
	blog(@"isl focus: %s", [cmd UTF8String]);
}

// The poll: notifications only fire on TRANSITIONS, and when a plugin's modal
// dialog opens our app already resigned (the dialog owns the key window), so
// activating a third app produces no new resign — measured: the island stayed
// out while Finder sat in front. A half-second poll of the frontmost
// application closes that hole without depending on which transition fired.
- (void)islPollFocus
{
	pid_t front = [NSWorkspace.sharedWorkspace frontmostApplication].processIdentifier;
	BOOL own = front == getpid();
	pthread_mutex_lock(&_lock);
	for (int k = 0; k < _nstubs && !own; ++k)
		if (_stubs[k].pid > 0 && _stubs[k].pid == front)
			own = YES;
	pthread_mutex_unlock(&_lock);
	NSString *state = own ? @"open" : @"closed";
	if ([state isEqualToString:_islLastState ?: @""])
		return;
	_islLastState = state;
	pthread_mutex_lock(&_lock);
	for (int k = 0; k < _nstubs; ++k)
		if (_stubs[k].alive && _stubs[k].sock >= 0)
			p110_send(_stubs[k].sock, "%s\n",
			          own ? "ISLSHOW" : "ISLCLOSE");
	pthread_mutex_unlock(&_lock);
	std::string base(NppParameters::getInstance().getCmdSettingsDir().begin(),
	                 NppParameters::getInstance().getCmdSettingsDir().end());
	[state writeToFile:[NSString stringWithUTF8String:(base + "/isl-focus").c_str()]
	       atomically:YES encoding:NSUTF8StringEncoding error:nil];
	blog(@"isl poll: front=%d own=%d -> %@", (int)front, own, state);
}

- (void)islRegisterObservers
{
	NSNotificationCenter *c = [NSNotificationCenter defaultCenter];
	[NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *t) {
		[self islPollFocus];
	}];
	[c addObserver:self selector:@selector(sendFrameToAllStubs)
	     name:NSWindowDidMoveNotification object:nil];
	[c addObserver:self selector:@selector(sendFrameToAllStubs)
	     name:NSWindowDidResizeNotification object:nil];
	[c addObserver:self selector:@selector(islFocusChanged:)
	     name:NSApplicationDidResignActiveNotification object:nil];
	[c addObserver:self selector:@selector(islFocusChanged:)
	     name:NSApplicationDidBecomeActiveNotification object:nil];
}

- (NSArray<NSDictionary *> *)installedBridged
{
	NSMutableArray *out = [NSMutableArray array];
	for (NSDictionary *pl in ([self readBridgeJson][@"plugins"] ?: [NSArray array]))
		[out addObject:@{@"name": pl[@"name"] ?: @"?", @"path": pl[@"path"] ?: @"?"}];
	return out;
}

- (BOOL)invokeProvider:(NSInteger)idx command:(int)cmd
{
	pthread_mutex_lock(&_lock);
	BOOL ok = idx >= 0 && idx < _nstubs && _stubs[idx].alive && _stubs[idx].sock >= 0;
	if (ok)
		p110_send(_stubs[idx].sock, "INVOKE %d\n", cmd);
	pthread_mutex_unlock(&_lock);
	return ok;
}

@end