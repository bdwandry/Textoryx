#!/bin/bash
# build_and_screenshot.sh — canonical QA cycle for every phase:
#   regenerate project → build → launch → wait for window → raise → screenshot → capture logs
#
# Usage:
#   tools/build_and_screenshot.sh <phase-dir> [--no-build]
#
#   <phase-dir>  name under qa/ to write evidence into (e.g. "phase5", "phase16-statusbar")
#   --no-build   skip xcodegen+xcodebuild (screenshot the already-built app only)
#
# Outputs (in qa/<phase-dir>/):
#   build.log      xcodebuild output (when building)
#   console.log    app stdout/stderr (self-test lines, phase checks, NSLog)
#   screenshot.png the raised main window
#
# Exit codes: 0 ok · 1 build failed · 2 app produced no window
#
# Notes (hard-won, see docs/PHASE.md Phase 3 entry):
#   - The app binary is launched DIRECTLY; `$!` must be the app's PID (never a
#     wrapper shell), or System Events cannot find its window.
#   - The window must be AXRaised + app fronted before `screencapture -R`,
#     otherwise whatever happens to be on screen lands in the shot.
set -uo pipefail

PHASE="${1:?usage: build_and_screenshot.sh <phase-dir> [--no-build]}"
SKIP_BUILD="${2:-}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/qa/$PHASE"
DERIVED="$ROOT/build/DerivedData"
APP="$DERIVED/Build/Products/Debug/Notepad++.app"
BIN="$APP/Contents/MacOS/Notepad++"

mkdir -p "$OUT"
cd "$ROOT"

if [ "$SKIP_BUILD" != "--no-build" ]; then
	echo "[1/4] xcodegen generate"
	xcodegen generate >/dev/null || { echo "xcodegen FAILED"; exit 1; }

	echo "[2/4] xcodebuild (Debug)"
	if ! xcodebuild -project NotepadPlusPlus.xcodeproj -scheme "Notepad++" \
		-configuration Debug -destination 'platform=macOS' \
		-derivedDataPath "$DERIVED" build > "$OUT/build.log" 2>&1; then
		echo "BUILD FAILED — errors:"
		grep -E "error:" "$OUT/build.log" | sort -u | head -20
		exit 1
	fi
	grep -E "^\*\* BUILD" "$OUT/build.log" | tail -1
else
	echo "[1-2/4] build skipped (--no-build)"
fi

[ -x "$BIN" ] || { echo "app binary not found at $BIN — run without --no-build"; exit 1; }

echo "[3/4] launch + wait for window"
"$BIN" >"$OUT/console.log" 2>&1 &
PID=$!

# Pick the app's LARGEST ON-SCREEN window: self-tests may briefly order front
# small off-screen scratch windows (e.g. the Phase-7 line-number-width test),
# and "window 1" can catch one of those while it is visible. Negative
# positions are off-screen by construction, so they are excluded.
WINDOW_SCRIPT="
tell application \"System Events\" to tell (first process whose unix id is $PID)
	set maxIdx to 0
	set bestArea to 0
	set bestBounds to {0, 0, 0, 0}
	repeat with i from 1 to (count of windows)
		try
			set p to position of window i
			set s to size of window i
			if (item 1 of p) ≥ 0 and (item 2 of p) ≥ 0 then
				set a to (item 1 of s) * (item 2 of s)
				if a > bestArea then
					set bestArea to a
					set maxIdx to i
					set bestBounds to {item 1 of p, item 2 of p, item 1 of s, item 2 of s}
				end if
			end if
		end try
	end repeat
	if maxIdx is 0 then error \"no window\"
	perform action \"AXRaise\" of window maxIdx
	-- Return the bounds captured BEFORE the raise: AXRaise reorders the
	-- front-to-back window list, so window maxIdx may be another window after.
	return bestBounds
end tell"
BOUNDS=""
for _ in $(seq 1 40); do
	BOUNDS=$(osascript -e "$WINDOW_SCRIPT" 2>/dev/null)
	[ -n "$BOUNDS" ] && break
	sleep 0.5
done
if [ -z "$BOUNDS" ]; then
	echo "NO WINDOW after 20s — console.log:"
	cat "$OUT/console.log"
	kill "$PID" 2>/dev/null
	exit 2
fi

echo "[4/4] raise + capture ($BOUNDS) → qa/$PHASE/screenshot.png"
sleep 1
IFS=', ' read -r X Y W H <<< "$BOUNDS"
screencapture -x -o -R"${X},${Y},${W},${H}" "$OUT/screenshot.png"
kill "$PID" 2>/dev/null
wait "$PID" 2>/dev/null   # reap so bash job control doesn't print "Terminated: 15"

echo "--- console.log highlights ---"
grep -E "self-test|check|FAIL|ERROR" "$OUT/console.log" | head -10
echo "DONE: $OUT"
