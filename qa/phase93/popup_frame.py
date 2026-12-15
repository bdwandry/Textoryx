#!/usr/bin/env python3
"""qa/phase93 — the owner-drawn popup's on-screen frame, from the window server.

Prints "x y w h" for the running instance's layer-101 window, or nothing when no
popup is up. Layer 101 is the port's own popup level: the main frame is layer 0
and the Open panel is layer 8, and the level windows -[NppMenuPopupController
_buildLevel:] creates are the only windows this app draws at 101.

Two things this file got wrong before it got right, both recorded because they are
how a helper silently returns nothing:

  * kCGWindowBounds is a CFDictionary of CFNumbers (X/Y/Width/Height), not a
    CGRect. Reading the value's bytes as a struct yields pointer bits that look
    like denormalised floats — 7.29e-304 and friends — which is what the first
    version of this file printed for a popup that was plainly on screen.
  * the window server lists windows of processes that have already exited, so
    "the layer-101 window" is not necessarily this run's. The pid filter is the
    running instance's own, taken from pgrep with the same anchored pattern every
    harness here kills by, so a stale window from somebody else's session can
    never be clicked.

Why the window server at all, rather than the app: the click this harness posts is
a real pointer event, so it has to land where the window server says the popup is,
and the instance cannot be asked — its main thread is inside the popup's tracking
loop and will not answer, and after the click it is inside the Open panel's modal
loop and never comes back. CoreGraphics from this process asks neither AppKit nor
the app for anything. The seam's own observer thread reads the window server for
the same reason (AppDelegate.mm, _qa93OnScreenWindowsForPid).
"""
import ctypes
import ctypes.util
import subprocess

objc = ctypes.CDLL(ctypes.util.find_library("objc"))
cf = ctypes.CDLL(ctypes.util.find_library("CoreFoundation"))
cg = ctypes.CDLL(ctypes.util.find_library("CoreGraphics"))

objc.sel_registerName.restype = ctypes.c_void_p
objc.sel_registerName.argtypes = [ctypes.c_char_p]
cf.CFStringGetCStringPtr.restype = ctypes.c_char_p
cf.CFStringGetCStringPtr.argtypes = [ctypes.c_void_p, ctypes.c_uint32]
cf.CFStringGetCString.restype = ctypes.c_bool
cf.CFStringGetCString.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_long,
                                  ctypes.c_uint32]
cf.CFArrayGetCount.restype = ctypes.c_long
cf.CFArrayGetCount.argtypes = [ctypes.c_void_p]
cf.CFArrayGetValueAtIndex.restype = ctypes.c_void_p
cf.CFArrayGetValueAtIndex.argtypes = [ctypes.c_void_p, ctypes.c_long]
cf.CFDictionaryGetCount.restype = ctypes.c_long
cf.CFDictionaryGetCount.argtypes = [ctypes.c_void_p]
cf.CFDictionaryGetKeysAndValues.argtypes = [ctypes.c_void_p, ctypes.c_void_p,
                                            ctypes.c_void_p]
cf.CFDictionaryGetValue.restype = ctypes.c_void_p
cf.CFDictionaryGetValue.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
cf.CFNumberGetValue.restype = ctypes.c_bool
cf.CFNumberGetValue.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
cf.CFBooleanGetValue.restype = ctypes.c_bool
cf.CFBooleanGetValue.argtypes = [ctypes.c_void_p]
cg.CGWindowListCopyWindowInfo.restype = ctypes.c_void_p
cg.CGWindowListCopyWindowInfo.argtypes = [ctypes.c_uint32, ctypes.c_uint]

UTF8 = 0x08000100
POPUP_LAYER = 101
PORT_PATTERN = "^[^ ]*/Contents/MacOS/Textoryx"


def name(obj):
    if not obj:
        return ""
    p = cf.CFStringGetCStringPtr(obj, UTF8)
    if p:
        return p.decode()
    buf = ctypes.create_string_buffer(8192)
    return cf.CFStringGetCString(obj, buf, 8192, UTF8) and buf.value.decode() or ""


def entries(d):
    n = cf.CFDictionaryGetCount(d)
    ks, vs = (ctypes.c_void_p * n)(), (ctypes.c_void_p * n)()
    cf.CFDictionaryGetKeysAndValues(d, ks, vs)
    return {name(ks[i]): vs[i] for i in range(n)}


def number(obj):
    """A CFNumber as a float. Layer 0 and alpha 0.0 are real values, so the answer
    is tested for None rather than for truthiness."""
    if not obj:
        return None
    v = ctypes.c_double(0.0)
    if not cf.CFNumberGetValue(obj, 13, ctypes.byref(v)):
        return None
    return v.value


def running_pids():
    """The instances of THIS build tree, by their own executable path."""
    out = subprocess.run(["pgrep", "-f", PORT_PATTERN], capture_output=True,
                         text=True).stdout.split()
    return {int(x) for x in out if x.isdigit()}


def rect_of(bounds_dict):
    """kCGWindowBounds, as the dictionary of CFNumbers it is. Its own keys are the
    plain strings "X", "Y", "Width", "Height" — not the kCGWindow* constants —
    so they are looked up by name."""
    got = entries(bounds_dict)
    out = [number(got.get(key)) for key in ("X", "Y", "Width", "Height")]
    return None if any(v is None for v in out) else out


# kCGWindowListOptionAll, and the on-screen test is done here on the boolean.
#
# The name of kCGWindowListOptionOnScreenOnly is not what it returns: ordered-out
# windows come back in it too, and their entries still carry a kCGWindowIsOnscreen key
# whose value is FALSE. Testing that key for presence therefore reports a popup that
# nobody can see — which is the mistake that made qa/phase95's first harness tell its
# owner a submenu was still up when it had been closed (qa/phase95/README.md, lesson 1:
# read the value, never "not None"). Here the same mistake would mean clicking a
# popup that is not on screen: the step would then fail for the wrong reason.
WINDOWS = cg.CGWindowListCopyWindowInfo(1 << 1, 0)
LIVE = running_pids()
for i in range(cf.CFArrayGetCount(WINDOWS)):
    d = cf.CFArrayGetValueAtIndex(WINDOWS, i)
    kv = entries(d)
    pid = number(kv.get("kCGWindowOwnerPID"))
    if pid is None or int(pid) not in LIVE:
        continue
    if number(kv.get("kCGWindowLayer")) != POPUP_LAYER:
        continue
    if not cf.CFBooleanGetValue(kv.get("kCGWindowIsOnscreen")):
        continue
    b = kv.get("kCGWindowBounds")
    if not b:
        continue
    r = rect_of(b)
    if r is None or r[2] <= 0 or r[3] <= 0:
        continue
    print("%.1f %.1f %.1f %.1f" % (r[0], r[1], r[2], r[3]))
    break
