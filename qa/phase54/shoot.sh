#!/bin/zsh
# Phase-54 QA capture: launch the port with NPP_QA_PHASE54=<mode>, wait for the
# p54-qa: log line, screenshot the front window, SIGKILL the instance.
set -u
APP="/Users/bwandrych/Desktop/notepad-plus-plus-macos/build/DerivedData/Build/Products/Debug/Notepad++.app"
BIN="$APP/Contents/MacOS/Notepad++"
OUT="/private/var/folders/65/xyhbx3_n6nd_hs7j3p9nfwv80000gn/T/opencode/p54/qa/phase54"
mkdir -p "$OUT"

idx="$1"; mode="$2"; name="$3"
log="/tmp/p54_${mode}.log"
rm -f "$log"
pkill -9 -f "^[^ ]*/Contents/MacOS/Notepad" 2>/dev/null
sleep 1

NPP_QA_PHASE54="$mode" "$BIN" > "$log" 2>&1 &
pid=$!

# Wait for the QA hook's log line.
for i in {1..40}; do
  grep -q "p54-qa: $mode " "$log" && break
  sleep 0.5
done
sleep 2.5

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
echo "p54-qa: $(grep -o 'p54-qa:.*' "$log" | tail -1)"
kill -9 $pid 2>/dev/null
pkill -9 -f "^[^ ]*/Contents/MacOS/Notepad" 2>/dev/null
sleep 1
