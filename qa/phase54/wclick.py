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
    # The same CGPoint the click path builds: CGEventCreateMouseEvent takes the
    # point BY VALUE, so a (x, y) tuple is a TypeError, not a conversion. This
    # verb had never been called, which is the only reason it had never said so.
    ev = cg.CGEventCreateMouseEvent(None, kMove, CGPoint(float(x), float(y)), 0)
    cg.CGEventPost(HID, ev)
    cg.CFRelease(ev)


def park(height=None):
    """Warp the pointer to the desktop, below and left of the port's window, and
    say where.

    Gates that move the real pointer leave it somewhere, and the next gate's
    synthetic input is judged against where it happens to be: the Phase 90 step
    that posts a press through the window while the popup's tracking loop polls
    the hardware pointer measures a different app when the pointer is resting on
    the window (measured 2026-12-14 — that step failed with the pointer left on
    the content area by another gate and passed in 7 s with it parked).

    The height is the CGEvent space's own height, which a gate knows from the
    seam's `screen-height=` line. Do not derive it from CGDisplayBounds or
    CGDisplayPixelsHigh: on this Mac those answer 1117 while CGEvent, the window
    server and NSScreen all answer 982, and a warp past the real bottom edge does
    not clamp — the pointer ends up at (0,0), the top-left corner, over the system
    menu bar. With no height, park at a y that exists on every display.
    """
    y = (float(height) - 20.0) if height else 700.0
    move(20.0, y)
    return 20.0, y


if __name__ == "__main__":
    xs = sys.argv[1:]
    if xs[0] == "click":
        click(float(xs[1]), float(xs[2]), double=len(xs) > 3 and xs[3] == "double")
        print(f"clicked {xs[1]},{xs[2]}")
    elif xs[0] == "move":
        move(float(xs[1]), float(xs[2]))
        print(f"moved {xs[1]},{xs[2]}")
    elif xs[0] == "park":
        px, py = park(xs[1] if len(xs) > 1 else None)
        print(f"parked {px:.0f},{py:.0f}")
