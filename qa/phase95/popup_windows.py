#!/usr/bin/env python3
"""qa/phase95 — the port's owner-drawn popups, as the window server sees them.

Prints one line per layer-101 window of the running instances, topmost first:

    x=<x> y=<y> w=<w> h=<h> onscreen=<0|1> number=<id>

Layer 101 is the port's own popup level: the main frame is layer 0 and the Open
panel is layer 8, and -[NppMenuPopupController _buildLevel:] creates the only
windows this app draws at 101. `--shown` prints only the ones on screen.

Why the `onscreen` flag is a VALUE here and not merely a key that is present —
the measurement that this whole harness nearly got wrong:

  The window server keeps an ordered-out window in the list it hands back even
  when asked for on-screen windows only (kCGWindowListOptionOnScreenOnly, which
  is what qa/phase93/popup_frame.py asks for). The entry still carries a
  kCGWindowIsOnscreen key — its value is the boolean FALSE. Testing the key for
  presence therefore reports "the submenu is up" for a submenu that has been
  closed and is not on screen, and every speed of the pointer's move looked fine
  through such a filter. This file's first version did exactly that, and its
  first run told the owner the defect was not reproducible. It is reproducible:
  with the value read properly, a 1 px move inside the parent popup took the
  submenu off the screen on the first step, at every speed tried.

  So: CFBooleanGetValue, never "is it not None".

The pid filter is the running instances' own, taken from pgrep with the same
anchored pattern every harness here kills by, so a window left behind by a run
that already exited can never be clicked. Bounds are read as the dictionary of
CFNumbers they are (see qa/phase93/popup_frame.py for the struct-shaped wrong
answer). CoreGraphics only: a second process reading the window server should not
have to ask AppKit for anything.
"""
import ctypes
import ctypes.util
import subprocess
import sys

cf = ctypes.CDLL(ctypes.util.find_library("CoreFoundation"))
cg = ctypes.CDLL(ctypes.util.find_library("CoreGraphics"))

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
# kCGWindowListOptionAll: the on-screen-only option is not the filter its name
# suggests (see the module docstring), so the list is taken whole and filtered
# here on the boolean.
LIST_ALL = 1 << 1


def _name(obj):
    if not obj:
        return ""
    p = cf.CFStringGetCStringPtr(obj, UTF8)
    if p:
        return p.decode()
    buf = ctypes.create_string_buffer(8192)
    return cf.CFStringGetCString(obj, buf, 8192, UTF8) and buf.value.decode() or ""


def _entries(d):
    n = cf.CFDictionaryGetCount(d)
    ks, vs = (ctypes.c_void_p * n)(), (ctypes.c_void_p * n)()
    cf.CFDictionaryGetKeysAndValues(d, ks, vs)
    return {_name(ks[i]): vs[i] for i in range(n)}


def _number(obj):
    """A CFNumber as a float, or None. Layer 0 and width 0 are values, so callers
    test for None rather than for truthiness."""
    if not obj:
        return None
    v = ctypes.c_double(0.0)
    return v.value if cf.CFNumberGetValue(obj, 13, ctypes.byref(v)) else None


def running_pids():
    out = subprocess.run(["pgrep", "-f", PORT_PATTERN], capture_output=True,
                         text=True).stdout.split()
    return {int(x) for x in out if x.isdigit()}


def popup_windows():
    """Every layer-101 window of the running instances, topmost first."""
    arr = cg.CGWindowListCopyWindowInfo(LIST_ALL, 0)
    live = running_pids()
    out = []
    for i in range(cf.CFArrayGetCount(arr)):
        kv = _entries(cf.CFArrayGetValueAtIndex(arr, i))
        pid = _number(kv.get("kCGWindowOwnerPID"))
        if pid is None or int(pid) not in live:
            continue
        if _number(kv.get("kCGWindowLayer")) != POPUP_LAYER:
            continue
        b = kv.get("kCGWindowBounds")
        if not b:
            continue
        g = _entries(b)
        r = [_number(g.get(k)) for k in ("X", "Y", "Width", "Height")]
        if any(v is None for v in r):
            continue
        out.append({
            "x": r[0], "y": r[1], "w": r[2], "h": r[3],
            # THE line of this file: the boolean's value, not the key's presence.
            "onscreen": bool(cf.CFBooleanGetValue(kv.get("kCGWindowIsOnscreen"))),
            "number": _number(kv.get("kCGWindowNumber")),
        })
    return out


def shown():
    """The popups a person can see, topmost first. This is the signal every
    qa/phase95 claim is made from."""
    return [p for p in popup_windows() if p["onscreen"]]


if __name__ == "__main__":
    only_shown = "--shown" in sys.argv
    for p in popup_windows():
        if only_shown and not p["onscreen"]:
            continue
        print("x=%.1f y=%.1f w=%.1f h=%.1f onscreen=%d number=%s"
              % (p["x"], p["y"], p["w"], p["h"], int(p["onscreen"]),
                 "%d" % p["number"] if p["number"] is not None else "?"))
