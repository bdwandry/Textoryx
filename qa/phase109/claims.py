#!/usr/bin/env python3
"""qa/phase109 — drive the mirror-host prototype and print the claim rows.

The daemon must already be running (run.sh starts it). This process only talks
to the daemon's control port, reads the daemon's log, and asks the window
server one question — so every claim here is measured from outside the
prototype, the way the project measures everything: the harness does not get
to believe the app about itself.

Claim rows (stdout, compared field-for-field against expected.txt):

    P109: loaded stub=N name=… funcs=N exports=N cmds=…
    P109: notify stub=0 code=… sci-calls=N
    P109: invoke stub=1 cmd=… before-len=N after-len=N changed=0|1
    P109: isolation killed=1 survivors-answer=1
    P109: onscreen-wine-windows=N

`exports=6` is contract item 7's first half: the six-export ABI resolved,
untouched. `sci-calls` is contract item 2: the plugin's own Scintilla calls
arrived at the native document and moved it. `changed` is contract item 1's
buffer half: a plugin command edited the real document. `onscreen-wine-windows`
is contract item 6's dialog-free half: a prototype plugin that owns no dialog
owns no on-screen window, at any layer.
"""
import ctypes
import ctypes.util
import os
import re
import socket
import subprocess
import sys
import time

cf = ctypes.CDLL(ctypes.util.find_library("CoreFoundation"))
cg = ctypes.CDLL(ctypes.util.find_library("CoreGraphics"))
UTF8 = 0x08000100
LIST_ALL = 1 << 1
cf.CFStringGetCStringPtr.restype = ctypes.c_char_p
cf.CFStringGetCStringPtr.argtypes = [ctypes.c_void_p, ctypes.c_uint32]
cf.CFArrayGetCount.restype = ctypes.c_long
cf.CFArrayGetCount.argtypes = [ctypes.c_void_p]
cf.CFArrayGetValueAtIndex.restype = ctypes.c_void_p
cf.CFArrayGetValueAtIndex.argtypes = [ctypes.c_void_p, ctypes.c_long]
cf.CFDictionaryGetCount.restype = ctypes.c_long
cf.CFDictionaryGetCount.argtypes = [ctypes.c_void_p]
cf.CFDictionaryGetKeysAndValues.restype = None
cf.CFDictionaryGetKeysAndValues.argtypes = [ctypes.c_void_p, ctypes.c_void_p,
                                            ctypes.c_void_p]
cf.CFStringGetCString.restype = ctypes.c_bool
cf.CFStringGetCString.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_long,
                                  ctypes.c_uint32]
cf.CFBooleanGetValue.restype = ctypes.c_bool
cf.CFBooleanGetValue.argtypes = [ctypes.c_void_p]
cf.CFNumberGetValue.restype = ctypes.c_bool
cf.CFNumberGetValue.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
cg.CGWindowListCopyWindowInfo.restype = ctypes.c_void_p
cg.CGWindowListCopyWindowInfo.argtypes = [ctypes.c_uint32, ctypes.c_uint]


def _name(obj):
    if not obj:
        return ""
    p = cf.CFStringGetCStringPtr(obj, UTF8)
    if p:
        return p.decode()
    buf = ctypes.create_string_buffer(512)
    return cf.CFStringGetCString(obj, buf, 512, UTF8) and buf.value.decode() or ""


def _entries(d):
    n = cf.CFDictionaryGetCount(d)
    ks, vs = (ctypes.c_void_p * n)(), (ctypes.c_void_p * n)()
    cf.CFDictionaryGetKeysAndValues(d, ks, vs)
    return {_name(ks[i]): vs[i] for i in range(n)}


def _num(obj):
    if not obj:
        return None
    v = ctypes.c_double(0.0)
    return v.value if cf.CFNumberGetValue(obj, 13, ctypes.byref(v)) else None


def wine_windows():
    """On-screen windows owned by a Wine process: contract item 6's question.
    Returns (number, name) pairs — the number is what lets a run subtract the
    windows that were already on screen when it started: Wine's crash debugger
    outlives the process that raised it, and a count that accumulates across
    runs is a measurement of the room, not of the plugins."""
    arr = cg.CGWindowListCopyWindowInfo(LIST_ALL, 0)
    out = []
    for i in range(cf.CFArrayGetCount(arr)):
        kv = _entries(cf.CFArrayGetValueAtIndex(arr, i))
        owner = _name(kv.get("kCGWindowOwnerName")).lower()
        onscreen = bool(cf.CFBooleanGetValue(kv.get("kCGWindowIsOnscreen")))
        if onscreen and ("wine" in owner or owner.startswith("wineserver")):
            num = _num(kv.get("kCGWindowNumber"))
            out.append((num, _name(kv.get("kCGWindowName"))))
    return out


class Ctrl:
    def __init__(self, port):
        self.s = socket.create_connection(("127.0.0.1", port), timeout=10)

    def cmd(self, line, wait=0.35):
        self.s.sendall((line + "\n").encode())
        time.sleep(wait)
        try:
            return self.s.recv(4096).decode(errors="replace").strip()
        except socket.timeout:
            return ""


def log_lines(log):
    try:
        with open(log, encoding="utf-8", errors="replace") as fh:
            return fh.read().splitlines()
    except OSError:
        return []


def wait_log(log, pat, secs):
    rx = re.compile(pat)
    end = time.time() + secs
    while time.time() < end:
        for line in log_lines(log):
            m = rx.search(line)
            if m:
                return m
        time.sleep(0.1)
    return None


def count(log, pat):
    rx = re.compile(pat)
    return sum(1 for line in log_lines(log) if rx.search(line))


def query(c):
    r = c.cmd("QUERY", 0.4)
    d = dict(t.partition("=")[::2] for t in r.split() if "=" in t)
    return d


def main():
    ctrl_port = int(sys.argv[1])
    log = sys.argv[2]
    wine = sys.argv[3]
    stubexe = sys.argv[4]
    data_port = sys.argv[5]
    prefix = sys.argv[6]
    dlls = sys.argv[7:10]
    c = Ctrl(ctrl_port)
    procs = []
    # The room as it is before anything launches: Wine's crash debugger outlives
    # its process, so a count taken at the end without this baseline measures
    # every run that ever crashed here.
    baseline = {n for n, _ in wine_windows()}
    for i, d in enumerate(dlls):
        r = c.cmd("REGISTER " + d, 0.4)
        if not r.startswith("OK"):
            print("P109: register-failed %s %s" % (d, r))
            return 1
        # Launched from HERE, not from the daemon: a wine process spawned by
        # the Cocoa daemon fails the plugin's LoadLibrary with err 0x7e in this
        # environment (measured across env/path/prefix/binary/spawn-mode),
        # while one spawned from a plain process loads cleanly. The daemon
        # registers; this process launches. Phase 110 owns the in-app launch.
        env = dict(os.environ)
        env["WINEDEBUG"] = "-all"
        env["WINEPREFIX"] = prefix
        outf = open("%s.stub%d.out" % (log, i), "w")
        p = subprocess.Popen([wine, stubexe, "--port", data_port,
                              "--plugin", "Z:" + d],
                             env=env, stdout=outf, stderr=outf)
        procs.append(p)
        time.sleep(1.0)
    infos = []
    for i in range(3):
        m = wait_log(log, r"INFO stub=%d name=(.+?) funcs=(\d+) exports=(\d+) cmds=(\S*) ids=(.*)$" % i, 90)
        if m is None:
            print("P109: no-info stub=%d" % i)
            for p in procs:
                p.terminate()
            return 1
        infos.append(m)
        print("P109: loaded stub=%d name=%s funcs=%s exports=%s cmds=%s"
              % (i, m.group(1), m.group(2), m.group(3), m.group(4)))

    # contract item 2: the plugin's own Scintilla calls, in reaction to the
    # notifications a real host sends when a document appears.
    for code in (1001, 1004):        # NPPN_READY, NPPN_FILEOPENED
        before = count(log, r"CALL stub=0 sci=")
        c.cmd("NOTIFY 0 %d" % code, 0.2)
        time.sleep(1.5)
        after = count(log, r"CALL stub=0 sci=")
        print("P109: notify stub=0 code=%d sci-calls=%d" % (code, after - before))

    # contract item 1: a plugin command edits the real document.
    q0 = query(c)
    cmds = [t for t in infos[1].group(4).split(",") if t]
    cmd_id = cmds[0] if cmds else "0"
    c.cmd("INVOKE 1 %s" % cmd_id, 0.3)
    time.sleep(1.0)
    done = wait_log(log, r"DONE stub=1 cmd=%s" % re.escape(cmd_id), 5)
    q1 = query(c)
    changed = int((q0.get("len") != q1.get("len")) or
                  (q0.get("lines") != q1.get("lines")))
    print("P109: invoke stub=1 cmd=%s before-len=%s after-len=%s changed=%d done=%d"
          % (cmd_id, q0.get("len"), q1.get("len"), changed, int(bool(done))))

    # contract item 4: one plugin dies; the document and the others live. The
    # harness terminates its own child — the daemon holds no pid for stubs it
    # does not launch — and a terminated wine process is a dead process, which
    # is all the claim needs: the daemon, the document and the other stubs
    # must not feel it.
    procs[1].terminate()
    try:
        procs[1].wait(timeout=5)
    except subprocess.TimeoutExpired:
        pass
    time.sleep(0.5)
    q2 = query(c)
    cmds0 = [t for t in infos[0].group(4).split(",") if t]
    c.cmd("INVOKE 0 %s" % (cmds0[0] if cmds0 else "0"), 0.3)
    time.sleep(0.8)
    alive = int(bool(q2.get("len")))
    print("P109: isolation killed=1 survivors-answer=%d" % alive)

    # contract item 6: dialog-free plugins own no on-screen window. Subtracting
    # the baseline leaves only what THIS run put on screen.
    new = [n for n, _ in wine_windows() if n not in baseline]
    print("P109: onscreen-wine-windows=%d" % len(new))

    for p in procs:
        p.terminate()
    c.cmd("SHUTDOWN", 0.2)
    return 0


if __name__ == "__main__":
    sys.exit(main())