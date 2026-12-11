#!/usr/bin/env python3
"""Post a real mouse click at screen coordinates (Quartz CGEvent) — the only
way to reach the CrossOver reference's in-window Win32 menu bar, which exposes
no AX children (Phase 38/39/40 lesson 4)."""
import ctypes, ctypes.util, sys, time

cg = ctypes.CDLL(ctypes.util.find_library("CoreGraphics"))
kMove = 5           # kCGEventMouseMoved
kDown = 1           # kCGEventLeftMouseDown
kUp   = 2           # kCGEventLeftMouseUp
HID = 0             # kCGHIDEventTap

class CGPoint(ctypes.Structure):
    _fields_ = [("x", ctypes.c_double), ("y", ctypes.c_double)]


cg.CGEventCreateMouseEvent.restype = ctypes.c_void_p
cg.CGEventCreateMouseEvent.argtypes = [ctypes.c_void_p, ctypes.c_int,
                                       CGPoint, ctypes.c_int]
cg.CGEventPost.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
cg.CFRelease.argtypes = [ctypes.c_void_p]


def click(x, y, double=False):
    p = CGPoint(float(x), float(y))
    ev = cg.CGEventCreateMouseEvent(None, kMove, p, 0)
    cg.CGEventPost(HID, ev); cg.CFRelease(ev)
    time.sleep(0.06)
    n = 2 if double else 1
    for i in range(n):
        ev = cg.CGEventCreateMouseEvent(None, kDown, p, 0)
        cg.CGEventPost(HID, ev); cg.CFRelease(ev)
        time.sleep(0.07)
        ev = cg.CGEventCreateMouseEvent(None, kUp, p, 0)
        cg.CGEventPost(HID, ev); cg.CFRelease(ev)
        time.sleep(0.12)
    time.sleep(0.2)


def move(x, y):
    ev = cg.CGEventCreateMouseEvent(None, kMove, (float(x), float(y)), 0)
    cg.CGEventPost(HID, ev)
    cg.CFRelease(ev)


if __name__ == "__main__":
    xs = sys.argv[1:]
    if xs[0] == "click":
        click(float(xs[1]), float(xs[2]), double=len(xs) > 3 and xs[3] == "double")
        print(f"clicked {xs[1]},{xs[2]}")
    elif xs[0] == "move":
        move(float(xs[1]), float(xs[2]))
        print(f"moved {xs[1]},{xs[2]}")
