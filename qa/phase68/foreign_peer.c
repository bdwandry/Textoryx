/*
 * qa/phase68/foreign_peer.c — a peer that is NOT another copy of Notepad++.
 *
 * The reference's isSenderTrusted (NppBigSwitch.cpp:167-215) rejects a WM_COPYDATA
 * sender whose process image is not the same notepad++.exe; the port's twin
 * (nppPeerIsSameBinary, NppInstanceHandoff.cpp) compares the peer's executable path
 * and real uid against its own. This program is the negative case: a different
 * binary, run by the same user, writing a well-formed frame to the real socket.
 *
 * The frame is deliberately a valid one — the same tag, the same framing, a real
 * wchar_t payload — so the only thing wrong with it is WHO sent it. A sender that
 * were also malformed would prove nothing about the identity check.
 *
 * Build:  cc -o /tmp/p68-foreign foreign_peer.c
 * Usage:  /tmp/p68-foreign <path to nppInstance.sock>
 *
 * Exits 0 when the receiver answered with a digest (i.e. it trusted us — the harness
 * treats that as a failure), 1 when it closed the connection without a challenge.
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <wchar.h>
#include <sys/socket.h>
#include <sys/un.h>

#define COPYDATA_FILENAMESW 2ULL

static void put_u64(uint8_t *p, uint64_t v)
{
	for (int i = 0; i < 8; ++i)
		p[i] = (uint8_t)((v >> (8 * i)) & 0xFF);
}

static void put_u32(uint8_t *p, uint32_t v)
{
	for (int i = 0; i < 4; ++i)
		p[i] = (uint8_t)((v >> (8 * i)) & 0xFF);
}

static uint64_t get_u64(const uint8_t *p)
{
	uint64_t v = 0;
	for (int i = 0; i < 8; ++i)
		v |= (uint64_t)p[i] << (8 * i);
	return v;
}

static uint32_t get_u32(const uint8_t *p)
{
	uint32_t v = 0;
	for (int i = 0; i < 4; ++i)
		v |= (uint32_t)p[i] << (8 * i);
	return v;
}

int main(int argc, char **argv)
{
	if (argc != 2) {
		fprintf(stderr, "usage: %s <path to nppInstance.sock>\n", argv[0]);
		return 2;
	}

	/* "the file a foreigner wants in" — as a wchar_t[] with its terminating NUL,
	 * which is exactly the shape winmain.cpp:944-952 puts on the wire. */
	const wchar_t *wanted = L"/tmp/p68-foreign-requested.txt";
	const size_t chars = wcslen(wanted) + 1;
	const uint32_t cb = (uint32_t)(chars * sizeof(wchar_t));

	uint8_t head[16];
	memcpy(head, "NPPC", 4);
	put_u64(head + 4, COPYDATA_FILENAMESW);
	put_u32(head + 12, cb);

	const int fd = socket(AF_UNIX, SOCK_STREAM, 0);
	if (fd < 0) { perror("socket"); return 2; }

	struct sockaddr_un a;
	memset(&a, 0, sizeof(a));
	a.sun_family = AF_UNIX;
	strncpy(a.sun_path, argv[1], sizeof(a.sun_path) - 1);
	if (connect(fd, (struct sockaddr *)&a, sizeof(a)) != 0) {
		perror("connect");
		close(fd);
		return 2;
	}

	/* A 2 s read timeout: the receiver is expected to close without answering, and
	 * "silent for a long time" must not turn into "the harness hangs". */
	struct timeval tv;
	tv.tv_sec = 2;
	tv.tv_usec = 0;
	setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));

	if (write(fd, head, sizeof(head)) != (ssize_t)sizeof(head)) {
		perror("write header");
		close(fd);
		return 2;
	}
	if (write(fd, wanted, cb) != (ssize_t)cb) {
		perror("write payload");
		close(fd);
		return 2;
	}

	/* The reply, if the receiver trusted us, is a 16-byte header + a 32-byte digest
	 * (NPP_COPYDATA_CONFIRM). Anything else — including EOF — is the rejection. */
	uint8_t reply[16];
	ssize_t n = read(fd, reply, sizeof(reply));
	if (n == (ssize_t)sizeof(reply) && memcmp(reply, "NPPC", 4) == 0
	    && get_u64(reply + 4) == 0x4E50C0DEULL && get_u32(reply + 12) == 32) {
		uint8_t dg[32];
		n = read(fd, dg, sizeof(dg));
		printf("TRUSTED: the receiver challenged us with a %zd-byte digest\n", n);
		close(fd);
		return 0;
	}

	printf("rejected: the receiver answered with %zd byte(s) instead of a digest challenge\n", n);
	close(fd);
	return 1;
}
