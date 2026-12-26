#!/usr/bin/env python3
"""qa/phase110/dialog_monitor.py — Wine's error dialogs, seen from outside.

The owner's report of 2026-12-26: Wine's "Program Error" dialog on the macOS
desktop. A dialog's only road in is a window owned by a Wine process, so this
module reads the window server directly and lists the on-screen window numbers
of any wine-owned window. Two drivers import it: the first launch's and the
relaunch's, each against its own baseline, because a dialog outlives the
process that raised it (measured: four winedbg windows sat on the desktop
through later runs) and a count without a baseline measures the room, not the
run.

CoreGraphics only, on purpose: a second process reading the window server
should not have to ask AppKit for anything.
"""
import ctypes
import ctypes.util

_cf = ctypes.CDLL(ctypes.util.find_library("CoreFoundation"))
_cg = ctypes.CDLL(ctypes.util.find_library("CoreGraphics"))
_UTF8 = 0x08000100
for _f, _a, _r in (("CFStringGetCStringPtr", [ctypes.c_void_p, ctypes.c_uint32], ctypes.c_char_p),
                   ("CFArrayGetCount", [ctypes.c_void_p], ctypes.c_long),
                   ("CFArrayGetValueAtIndex", [ctypes.c_void_p, ctypes.c_long], ctypes.c_void_p),
                   ("CFDictionaryGetCount", [ctypes.c_void_p], ctypes.c_long),
                   ("CFDictionaryGetKeysAndValues", [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p], None),
                   ("CFStringGetCString", [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_long, ctypes.c_uint32], ctypes.c_bool),
                   ("CFBooleanGetValue", [ctypes.c_void_p], ctypes.c_bool),
                   ("CFNumberGetValue", [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p], ctypes.c_bool)):
    getattr(_cf, _f).restype = _r
    getattr(_cf, _f).argtypes = _a
_cg.CGWindowListCopyWindowInfo.restype = ctypes.c_void_p
_cg.CGWindowListCopyWindowInfo.argtypes = [ctypes.c_uint32, ctypes.c_uint]


def _wname(obj):
    if not obj:
        return ""
    p = _cf.CFStringGetCStringPtr(obj, _UTF8)
    if p:
        return p.decode()
    buf = ctypes.create_string_buffer(512)
    return _cf.CFStringGetCString(obj, buf, 512, _UTF8) and buf.value.decode() or ""


def _wentries(d):
    n = _cf.CFDictionaryGetCount(d)
    ks, vs = (ctypes.c_void_p * n)(), (ctypes.c_void_p * n)()
    _cf.CFDictionaryGetKeysAndValues(d, ks, vs)
    return {_wname(ks[i]): vs[i] for i in range(n)}


def wine_dialog_windows():
    """Window numbers of every on-screen wine-owned window."""
    arr = _cg.CGWindowListCopyWindowInfo(1 << 1, 0)
    hits = []
    for i in range(_cf.CFArrayGetCount(arr)):
        kv = _wentries(_cf.CFArrayGetValueAtIndex(arr, i))
        owner = _wname(kv.get("kCGWindowOwnerName")).lower()
        on = bool(_cf.CFBooleanGetValue(kv.get("kCGWindowIsOnscreen")))
        if on and "wine" in owner:
            obj = kv.get("kCGWindowNumber")
            v = ctypes.c_double(0.0)
            num = int(v.value) if obj and _cf.CFNumberGetValue(obj, 13,
                        ctypes.byref(v)) else -1
            hits.append(num)
    return hits


def baseline():
    """The wine windows on screen before a run — a dialog from an earlier run
    is never this run's claim."""
    return set(wine_dialog_windows())

def all_windows():
    """Every on-screen window with its owner, title and CG bounds — the phase
    113 harness measures island geometry against the app's own frame with it."""
    arr = _cg.CGWindowListCopyWindowInfo(1 << 1, 0)
    out = []
    for i in range(_cf.CFArrayGetCount(arr)):
        kv = _wentries(_cf.CFArrayGetValueAtIndex(arr, i))
        on = bool(_cf.CFBooleanGetValue(kv.get("kCGWindowIsOnscreen")))
        if not on:
            continue
        b = kv.get("kCGWindowBounds")
        if not b:
            continue
        g = _wentries(b)
        num = _cf.CFNumberGetValue
        import ctypes as _ct
        vals = []
        for k in ("X", "Y", "Width", "Height"):
            v = _ct.c_double(0.0)
            vals.append(int(v.value) if num(g.get(k), 13, _ct.byref(v)) else 0)
        out.append({"owner": _wname(kv.get("kCGWindowOwnerName")),
                    "title": _wname(kv.get("kCGWindowName")),
                    "bounds": vals})
    return out
