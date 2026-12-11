#!/bin/zsh
# Phase-56 QA capture: launch the port with NPP_QA_PHASE56=<mode>, wait for the
# p56-qa: log line, screenshot the front window, SIGKILL the instance.
set -u
APP="/Users/bwandrych/Desktop/notepad-plus-plus-macos/build/DerivedData/Build/Products/Debug/Notepad++.app"
BIN="$APP/Contents/MacOS/Notepad++"
OUT="/private/var/folders/65/xyhbx3_n6nd_hs7j3p9nfwv80000gn/T/opencode/p56/qa/phase56"
mkdir -p "$OUT"

idx="$1"; mode="$2"; name="$3"
log="/tmp/p56_${mode}.log"
rm -f "$log"
pkill -9 -f "^[^ ]*/Contents/MacOS/Notepad" 2>/dev/null
sleep 1

NPP_QA_PHASE56="$mode" "$BIN" > "$log" 2>&1 &
pid=$!

# Wait for the QA hook's log line.
for i in {1..40}; do
  grep -q "p56-qa: $mode " "$log" && break
  sleep 0.5
done
sleep 3

# The front window's bounds, as text (AppleScript number -> list coercion bites).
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
echo "mode=$mode bounds=$bounds"
screencapture -x -R"$bounds" "$OUT/${idx}-${name}.png"
echo "p56-qa: $(grep -o 'p56-qa:.*' "$log" | tail -1)"
kill -9 $pid 2>/dev/null
pkill -9 -f "^[^ ]*/Contents/MacOS/Notepad" 2>/dev/null
sleep 1
