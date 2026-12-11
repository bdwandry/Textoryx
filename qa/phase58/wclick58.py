#!/usr/bin/env python3
"""Real mouse clicks + key taps at screen coordinates (Quartz CGEvent) for the
CrossOver reference: its Win32 menu bar and its Preferences category listbox
expose no AX children, so events are the only door (Phase 38/39/40 lesson 4).
Also prints the reference's window list, which is the numeric proof that a
click landed where it was meant to."""
import ctypes, ctypes.util, subprocess, sys, time

cg = ctypes.CDLL(ctypes.util.find_library("CoreGraphics"))


class CGPoint(ctypes.Structure):
    _fields_ = [("x", ctypes.c_double), ("y", ctypes.c_double)]


cg.CGEventCreateMouseEvent.restype = ctypes.c_void_p
cg.CGEventCreateMouseEvent.argtypes = [ctypes.c_void_p, ctypes.c_int,
                                       CGPoint, ctypes.c_int]
cg.CGEventCreateKeyboardEvent.restype = ctypes.c_void_p
cg.CGEventCreateKeyboardEvent.argtypes = [ctypes.c_void_p, ctypes.c_ushort,
                                          ctypes.c_bool]
cg.CGEventPost.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
cg.CFRelease.argtypes = [ctypes.c_void_p]

MOVE, DOWN, UP = 5, 1, 2
KC = {"return": 36, "esc": 53, "down": 125, "up": 126, "left": 123,
      "right": 124, "tab": 48, "space": 49, "ctrl": 59, "z": 6, "a": 0}


def click(x, y, double=False):
    p = CGPoint(float(x), float(y))
    for kind, count in ((MOVE, 1), (DOWN, 2 if double else 1), (UP, 2 if double else 1)):
        for _ in range(count):
            ev = cg.CGEventCreateMouseEvent(None, kind, p, 0)
            cg.CGEventPost(0, ev)
            cg.CFRelease(ev)
            time.sleep(0.09)
    time.sleep(0.2)


def key(name, down=True):
    ev = cg.CGEventCreateKeyboardEvent(None, KC[name], down)
    cg.CGEventPost(0, ev)
    cg.CFRelease(ev)
    time.sleep(0.12)


def tap(name):
    key(name, True)
    key(name, False)


def activate():
    subprocess.run(["osascript", "-e",
                    'tell application "System Events" to set frontmost of '
                    '(first process whose name is "notepad++.exe") to true'],
                   capture_output=True)
    time.sleep(0.8)


def window(name=None):
    """The reference's windows as "title @ x,y wxh"; with a name, just that
    window's "x,y,w,h" (empty when it is not there)."""
    script = '''
tell application "System Events"
  set p to (first process whose name is "notepad++.exe")
  set acc to ""
  repeat with w in windows of p
    set {x, y} to position of w
    set {a, b} to size of w
    set acc to acc & (title of w) & " @ " & (x as text) & "," & (y as text) & " " & (a as text) & "x" & (b as text) & " || "
  end repeat
  return acc
end tell'''
    out = subprocess.run(["osascript", "-e", script],
                         capture_output=True, text=True).stdout
    wins = [w.strip() for w in out.split("||") if w.strip()]
    if name is None:
        return wins
    for w in wins:
        if w.startswith(name + " @"):
            return w.split("@")[1].strip().replace("x", ",").replace(",", ",")
    return ""


if __name__ == "__main__":
    a = sys.argv[1:]
    if not a:
        print("\n".join(window()))
    elif a[0] == "click":
        click(a[1], a[2], double=len(a) > 3 and a[3] == "double")
        print("clicked %s,%s" % (a[1], a[2]))
    elif a[0] == "activate":
        activate()
        print(" ".join(window()))
    elif a[0] == "key":
        tap(a[1])
        print("tapped " + a[1])
    elif a[0] == "undo":
        activate()
        for _ in range(10):
            key("ctrl", True); key("z", True); key("z", False); key("ctrl", False)
        print(" ".join(window()))
    else:
        print(" ".join(window()))
