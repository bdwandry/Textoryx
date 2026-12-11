#!/bin/zsh
# Phase-60 QA capture: the Run dialog (RunDlg.cpp). Launches the port with
# NPP_QA_PHASE60=<mode>, waits for the p60-qa: log line, screenshots the window
# the hook put on screen, SIGKILLs the instance (the `var`, `menu` and `err`
# modes block in a menu-tracking loop or a modal box, so there is no other way
# out and nothing else is ever touched).
#
# Usage: shoot.sh <idx> <mode> <name> [padRight] [padDown]
#   mode = dlg | typed | var | menu | err
#   padRight/padDown widen the captured region so a popup that leaves the
#   window's frame is still inside the shot (the Variables popup does).
set -u
APP="/Users/bwandrych/Desktop/notepad-plus-plus-macos/build/DerivedData/Build/Products/Debug/Notepad++.app"
BIN="$APP/Contents/MacOS/Notepad++"
OUT="${NPP_QA_PHASE60_OUT:-/tmp/p60-qa}"
mkdir -p "$OUT"

idx="$1"; mode="$2"; name="$3"
padR="${4:-0}"; padD="${5:-0}"
log="/tmp/p60_${mode}.log"
rm -f "$log"
pkill -9 -f "^[^ ]*/Contents/MacOS/Notepad" 2>/dev/null
sleep 1

NPP_QA_PHASE60="$mode" "$BIN" > "$log" 2>&1 &
pid=$!

# Wait for the QA hook's log line.
for i in {1..40}; do
  grep -q "p60-qa:.*mode=$mode" "$log" && break
  sleep 0.5
done
sleep 2

# The front window's bounds as "x,y,w,h" (AppleScript number -> list coercion
# bites, so the pieces are joined as text).
bounds=$(osascript <<'OSA'
tell application "System Events"
	tell (first process whose frontmost is true)
		set w to front window
		set {x, y} to position of w
		set {aw, ah} to size of w
		return (x as text) & "," & (y as text) & "," & (aw as text) & "," & (ah as text)
	end tell
end tell
OSA
)

# Padded region (never negative, never past the screen's right/bottom edge).
region=$(python3 - "$bounds" "$padR" "$padD" <<'PY'
import sys
x, y, w, h = (int(float(v)) for v in sys.argv[1].split(","))
padR, padD = int(sys.argv[2]), int(sys.argv[3])
from subprocess import run, PIPE
screen = run(["sysctl", "-n", "hw.machine"], capture_output=True, text=True)
maxX, maxY = 4096, 4096          # only ever a clamp: the shots are window-sized
w = min(w + padR, maxX - x)
h = min(h + padD, maxY - y)
print(f"{max(x,0)},{max(y,0)},{w},{h}")
PY
)
echo "mode=$mode bounds=$bounds region=$region"
screencapture -x -R"$region" "$OUT/${idx}-${name}.png"
grep -o 'p60-qa:.*' "$log" | tail -2
kill -9 $pid 2>/dev/null
pkill -9 -f "^[^ ]*/Contents/MacOS/Notepad" 2>/dev/null
sleep 1
