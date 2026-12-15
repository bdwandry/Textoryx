#!/bin/zsh
# Phase-90 QA harness — the menu bar draws one highlight box, on the title the
# user is on.
#
# The user's report of 2026-12-13, with a screenshot: "after I click on any of the
# menus, File stays highlighted blue". The pointer was nowhere near File, and the
# box survived the dropdown closing.
#
# The cause was one line of -[NppMenuBarView becomeFirstResponder]. AppKit hands
# first-responder status to whatever view a click lands on, and this bar accepts
# first responder on purpose (Windows' menu bar keeps the keyboard after a click,
# which is what -releaseFocus hands back). The line read that as the keyboard
# asking for the menu bar and defaulted the focus to title 0 — File — while the
# click had already set the ACTIVE title to the title actually pressed. Phase 79
# had made the two states look identical, which is correct against the reference
# (Windows draws its keyboard-active menu-bar item with the same system-highlight
# box) and turned the stale focus into a second blue box, on a menu nobody
# touched, that outlived the dropdown because nothing cleared it. The fix takes
# the default out of -becomeFirstResponder: a click invents no box, and the
# keyboard route, which does say so, is the one that puts the box on File
# (NppMenuBarView.mm, -focusFromKeyboard and -_clampedFocus).
#
# The seam (NPP_QA_PHASE90, AppDelegate._qa90Act) presses the bar through AppKit's
# own window dispatch rather than by calling -mouseDown: directly, because the hit
# test and the first-responder change that cause this defect are AppKit's own and
# a direct call would have skipped both. (An in-process CGEventPost is dropped:
# the app has no Accessibility grant, and a harness that required one would be
# asking the user to grant it.) The press does not return until the dropdown
# closes, so the release and the dismissal are queued from a second thread first,
# the way a real click's are. What the bar looked like is read from the bar's own
# record of what it banded (NppMenuBarView.h), which is the only way to see the
# picture while the tracking loop owns the main thread.
#
# The pre-fix run is in README.md: the same seam reports open-bands-max=2 and
# open-union=0,6 for a click on Search, and after=0 after it closes — two boxes,
# and the stray one left on screen. The checks can fail, which is what makes them
# checks.
#
# The steps:
#
#   bands   the seam above, every row of expected.txt compared: the bar at rest,
#           the keyboard route, and a click on three titles
#
#   suite   the three suites, totals pinned. Phase 90 touches no suite code, so a
#           total that moves would mean the phase changed behaviour the suites
#           measure while it was at it
#
# Every launch is a sandbox: its own -settingsDir, its own NPP_QA_INSTANCE_DIR,
# NPP_QA_NO_DOCK=1 and NPP_QA_SKIP_SELFTEST=1. The popup loop dismisses a menu
# while the app is not active, so the seam activates the app itself — measured
# possible even under the accessory policy, so no Dock tile is involved. The
# user's settings tree, session.xml and Dock are witnessed before and after, and a
# run that moves any of them is a failing run even if every row compared. Nothing
# here sends anything to the network, and nothing here touches the CrossOver
# reference: the only processes any step kills are ones whose executable path is
# this build tree's own.
#
# Usage:  ./run.sh              both steps, in the order above (~2 min)
#         ./run.sh bands        only the seam
#         ./run.sh --list       the step names
#
# Env:    KEEP=1   leave /tmp/p90-qa in place (the sandbox and the logs)

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
OUT="$PORT/qa/phase90"
EXPECTED="$OUT/expected.txt"

WORK=/tmp/p90-qa

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p90-tree-before.txt
TREE_AFTER=/tmp/p90-tree-after.txt
SESSION_BEFORE=/tmp/p90-session-before.md5
SESSION_AFTER=/tmp/p90-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. It cannot reach the CrossOver reference — those processes
# are `winewrapper.exe`, `wineserver` and `Menu Helper`. See AGENTS.md.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

ALL_STEPS=(bands suite)

fail=0
say() { print -u2 -- "$@"; }
bad() { fail=$((fail + 1)); print -u2 -- "FAIL: $*"; }

# dock_names — one Dock element per line, blank ("missing value") tiles included.
dock_names() {
	osascript -e 'tell application "System Events" to tell process "Dock" to get name of every UI element of list 1' 2>/dev/null \
		| tr ',' '\n' | sed 's/^ //; s/ $//'
}

# product_tile — the name a running instance of THIS build is listed under, read
# out of the bundle rather than hardcoded: the name is the product's, and Phase 97
# is the proof that a harness which hardcodes it breaks the day it changes.
product_tile() {
	local plist=${APP:+$APP/Contents/Info.plist}
	if [[ -n $plist && -r $plist ]]; then
		/usr/libexec/PlistBuddy -c "Print :CFBundleName" "$plist" 2>/dev/null && return 0
	fi
	print -r -- Textoryx
}

# dock_total — the whole Dock, for the lines that report rather than judge.
dock_total() {
	dock_names | grep -c . || true
}

# dock_count() — the tiles THIS run can be blamed for, not the Dock's size.
#
# The first version counted every element of list 1, which made the witness a
# measurement of what the user was doing: their CrossOver Notepad++ starting
# mid-sweep moved the Dock from 23 to 24, six harnesses then reported a tile they
# had not added ("the user's Dock reached 25 for a baseline of 23"), and a real
# leftover of ours could just as well have hidden inside a total that moved for
# someone else's reason.
#
# Counting only the tiles *named* Textoryx goes wrong the other way, and worse: an
# instance killed while its window is visible leaves a blank tile that names
# nothing, and this file's own comment used to record a review that ended with 17
# of them precisely because a grep for the application's name could not see them.
# So the number is the union of the two things a run here causes — our own tiles,
# and blank tiles. A blank one needs `killall Dock` whoever made it, which is why
# it is counted and named in the same breath rather than explained away.
dock_count() {
	local names ours blanks
	names=$(dock_names)
	ours=$(print -r -- "$names" | grep -c -x "$(product_tile)" || true)
	blanks=$(print -r -- "$names" | grep -c -x "missing value" || true)
	print -r -- $(( ${ours:-0} + ${blanks:-0} ))
}

count_instances() { pgrep -f "$PORT_PATTERN" | wc -l | tr -d ' '; }

# park_pointer — warp the hardware pointer to the desktop, outside this app's window.
# The pointer is a shared resource and this phase reads it: `bands` posts a press
# through the window while the popup's tracking loop polls [NSEvent mouseLocation], so
# where the pointer is resting decides what is being measured. Measured 2026-12-14:
# the step failed with the pointer left on the content area by another gate's harness
# and passed in 7 s with it parked. Every launch parks, and every step parks on the
# way out, so no run inherits somebody else's pointer. (qa/phase95's README keeps the
# story; wclick's `park` says where it put it.)
park_pointer() { python3 "$PORT/qa/phase54/wclick.py" park > /dev/null 2>&1; }

# no_instances <what> — hard constraint: leave no instance of this build tree.
no_instances() {
	local what=$1 n
	n=$(count_instances)
	[[ $n == 0 ]] && return 0
	bad "$what: $n instance(s) of this build tree still running — the step must leave none"
	pkill -9 -f "$PORT_PATTERN" 2>/dev/null
	sleep 1
}

snapshot_real_tree() {
	( cd "$USERDIR_REAL" && { find plugins -type f -print
		ls config.xml session.xml shortcuts.xml contextMenu.xml langs.xml stylers.xml \
		   workspace.xml themes.xml borrowing.xml 2>/dev/null
	} | sort | xargs md5 ) > "$1" 2>/dev/null
}

# launch <name> <extra env assignments...> — one sandboxed instance, its log at
# $WORK/<name>.log, ended with SIGTERM once its seam reports. Sets RUN_LOG.
launch() {
	local name=$1; shift
	# Park on the way in, for the reason at park_pointer, and on the way out
	# (end_instance), so no run inherits somebody else's pointer.
	park_pointer
	RUN_LOG=$WORK/$name.log
	local cfg=$WORK/cfg-$name inst=$WORK/inst-$name
	mkdir -p "$cfg" "$inst"
	rm -f "$RUN_LOG"
	env "$@" NPP_QA_NO_DOCK=1 NPP_QA_SKIP_SELFTEST=1 NPP_QA_INSTANCE_DIR="$inst" \
		"$BIN" "-settingsDir=$cfg" -nosession < /dev/null > "$RUN_LOG" 2>&1 &
	RUN_PID=$!
}

# wait_for <pattern> <secs> <what> — poll the running instance's log.
wait_for() {
	local pat=$1 secs=$2 what=$3 i
	for i in $(seq 1 "$secs"); do
		kill -0 "$RUN_PID" 2>/dev/null || return 1
		grep -q "$pat" "$RUN_LOG" 2>/dev/null && return 0
		sleep 1
	done
	return 1
}

end_instance() {
	local what=$1 i
	kill -TERM "$RUN_PID" 2>/dev/null
	for i in $(seq 1 15); do
		kill -0 "$RUN_PID" 2>/dev/null || break
		sleep 1
	done
	kill -9 "$RUN_PID" 2>/dev/null
	wait "$RUN_PID" 2>/dev/null
	no_instances "$what"
	park_pointer
}

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

step_bands() {
	say "--- bands: the bar bands one title, the one the user is on"
	launch bands NPP_QA_PHASE90=1
	if ! wait_for "p90: reported" 60 "the seam report"; then
		bad "bands: the seam never reported — the launch died before it, or the bar's tracking loop wedged"
		tail -8 "$RUN_LOG" 2>/dev/null | sed 's/^/        /' >&2
		end_instance "bands"
		return
	fi
	end_instance "bands"

	# The rows, extracted once so the comparison reads the same table the log
	# holds. Every field the seam writes is a claim; it writes no timings.
	grep -o "p90: [a-z].*" "$RUN_LOG" | sed 's/^p90: //' | grep -v "reported" \
		> "$WORK/rows.txt"

	local got_n=$(grep -c "" "$WORK/rows.txt" 2>/dev/null)
	# Two -e patterns, not '\|': BSD grep reads the '^' after the alternation as
	# a literal, so a single BRE here counts the blank separator line as a row.
	local want_n=$(grep -vc -e '^$' -e '^#' "$EXPECTED")
	say "    $got_n row(s) reported against $want_n expected"

	python3 - "$EXPECTED" "$WORK/rows.txt" <<'PY'
import io, sys

def pairs(line):
    out = []
    for tok in line.split():
        k, sep, v = tok.partition("=")
        if sep:
            out.append((k, v))
    return [(k, v) for k, v in out if k != "wait"]   # timing, not a claim

want = [pairs(l) for l in io.open(sys.argv[1], encoding="utf-8")
        if l.strip() and not l.startswith("#")]
got = [pairs(l) for l in io.open(sys.argv[2], encoding="utf-8") if l.strip()]

bad = 0
if len(want) != len(got):
    print("FAIL: the seam wrote %d rows, the expected table has %d" % (len(got), len(want)))
    bad += 1

for i in range(max(len(want), len(got))):
    w = want[i] if i < len(want) else None
    g = got[i] if i < len(got) else None
    if w is None or g is None:
        print("FAIL: row %d: %s vs %s" % (i + 1, w, g))
        bad += 1
        continue
    if [k for k, _ in w] != [k for k, _ in g]:
        print("FAIL: row %d: expected the keys %s, the seam wrote %s"
              % (i + 1, [k for k, _ in w], [k for k, _ in g]))
        bad += 1
        continue
    for (kw, vw), (kg, vg) in zip(w, g):
        if vw != vg:
            print("FAIL: %s: expected %s, got %s" % (kw, vw, vg))
            bad += 1

if bad == 0:
    print("all %d rows say the bar bands one title, the one the user is on" % len(want))
sys.exit(bad)
PY
	[[ $? == 0 ]] || { bad "bands: the report does not match expected.txt (see above)"; }
}

step_suite() {
	say "--- suite: the three suites, unchanged totals"
	local log=$WORK/suite.log cfg=$WORK/cfg-suite inst=$WORK/inst-suite
	rm -rf "$cfg" "$inst"; mkdir -p "$cfg" "$inst"
	rm -f "$log"
	NPP_QA_SELFTEST=1 NPP_QA_NO_DOCK=1 NPP_QA_INSTANCE_DIR="$inst" \
		"$BIN" "-settingsDir=$cfg" -nosession < /dev/null > "$log" 2>&1 &
	local pid=$! i ok=0
	for i in $(seq 1 400); do
		kill -0 "$pid" 2>/dev/null || break
		grep -q "NppEditorView self-test:" "$log" 2>/dev/null && { ok=1; break; }
		sleep 1
	done
	kill -TERM "$pid" 2>/dev/null
	sleep 2
	kill -9 "$pid" 2>/dev/null
	wait "$pid" 2>/dev/null
	if [[ $ok != 1 ]]; then
		bad "suite: the suite never finished — the process was gone before the third summary"
		cp "$log" "$OUT/suite-died.log" 2>/dev/null
		say "    kept suite-died.log; its last lines:"
		tail -6 "$log" 2>/dev/null | sed 's/^/        /' >&2
	fi

	local line got
	for line in "NppCore self-test" "NppBuffer self-test" "NppEditorView self-test"; do
		got=$(grep "$line:" "$log" | tail -1 | sed 's/^.*Textoryx\[[0-9]*:[0-9]*\] //')
		[[ -n $got ]] || { bad "suite: no '$line:' line in $log"; continue; }
		[[ $got == *"ALL"* ]] || bad "suite: $got"
		say "    $got"
	done
	local n=$(grep -c "FAIL:" "$log")
	[[ ${n:-0} == 0 ]] || { bad "suite: $n FAIL line(s)"; grep "FAIL:" "$log" | head -4 | sed 's/^/        /' >&2; }

	# Pinned. Phase 90 defers one dispatch and attaches child windows; neither
	# adds or removes a check, so a total that moved would mean behaviour the
	# suites measure changed under the phase.
	local got_n
	# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
	# they belong to the baseline rather than to a corpus, and every harness here took
	# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
	local -a want=(199 159 3460)
	for i in 1 2 3; do
		got_n=$(grep "self-test:" "$log" | sed -n "${i}p" | sed -nE 's/.*ALL ([0-9]+) checks.*/\1/p')
		[[ $got_n == ${want[$i]} ]] \
			|| bad "suite: suite $i reported '$got_n', expected ${want[$i]} — Phase 90 must not move the totals"
	done
	say "    totals pinned: 199 / 159 / 3460"
	no_instances "suite"
}

# ---------------------------------------------------------------------------
# preflight
# ---------------------------------------------------------------------------

[[ -x "$BIN" ]] || { say "no built app at $BIN"; exit 2; }
[[ -f "$EXPECTED" ]] || { say "no expected table at $EXPECTED"; exit 2; }
# The suite's cwd is part of its contract (NppSelfTest.cpp opens
# Resources/localization/english.xml through a path relative to the cwd and skips
# its four english.xml checks when that open fails, so a suite run from anywhere
# else reports 195, not 199 — which is a wrong harness, not a smaller suite).
cd "$PORT" || { say "cannot cd to $PORT"; exit 2; }

STEPS=("$@")
if [[ ${STEPS[1]} == --list ]]; then
	print ${ALL_STEPS[*]}
	exit 0
fi
[[ ${#STEPS[@]} == 0 ]] && STEPS=($ALL_STEPS)
for s in $STEPS; do
	[[ ${ALL_STEPS[(r)$s]} == $s ]] || { say "unknown step '$s' — known: ${ALL_STEPS[*]}"; exit 2; }
done

if [[ -n $(pgrep -f "$PORT_PATTERN") ]]; then
	say "a Textoryx instance from this build tree is already running — quit it first,"
	say "or this harness would kill your session when it cleans up after a step."
	exit 2
fi

DOCK_BEFORE=$(dock_count)
say "Dock before: $DOCK_BEFORE of our tiles"

mkdir -p "$OUT"
snapshot_real_tree "$TREE_BEFORE"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"
say "user's config.xml: $(md5 -q "$USERDIR_REAL/config.xml" 2>/dev/null)"
say "user's session.xml: $(cat "$SESSION_BEFORE")"

for s in $STEPS; do
	case $s in
		bands)   step_bands ;;
		suite)    step_suite ;;
	esac
	say "    (Dock ours after $s: $(dock_count), started at $DOCK_BEFORE · user's config.xml $(md5 -q "$USERDIR_REAL/config.xml" 2>/dev/null))"
done

# ---------------------------------------------------------------------------
# the invariants
# ---------------------------------------------------------------------------
say ""
snapshot_real_tree "$TREE_AFTER"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_AFTER" 2>/dev/null || echo none > "$SESSION_AFTER"

if diff -u "$TREE_BEFORE" "$TREE_AFTER" > /dev/null; then
	say "user's settings tree: identical to before"
else
	bad "the USER's settings tree changed:"
	diff -u "$TREE_BEFORE" "$TREE_AFTER" | sed 's/^/    /' >&2
fi
if [[ $(cat "$SESSION_BEFORE") == $(cat "$SESSION_AFTER") ]]; then
	say "user's session.xml: unchanged ($(cat "$SESSION_AFTER"))"
else
	bad "the user's session.xml changed ($(cat "$SESSION_BEFORE") -> $(cat "$SESSION_AFTER")) — something escaped its sandbox"
fi

for i in $(seq 1 90); do
	[[ $(dock_count) == $DOCK_BEFORE ]] && break
	sleep 1
done
if [[ $(dock_count) == $DOCK_BEFORE ]]; then
	say "Dock: $(dock_count) of our tiles, exactly the $DOCK_BEFORE it started with ($(dock_total) in the Dock)"
else
	bad "the Dock holds $(dock_count) of our tiles where it started with $DOCK_BEFORE, and did not settle in 90 s — a run left a tile behind (a tile named $(product_tile), or a blank one a killed instance left)."
	say "    A tile is never taken back by killing the app that made it; the repair is"
	say "    'killall Dock'. See AGENTS.md hard constraint 8."
fi
no_instances "the sweep"

if [[ ${KEEP:-0} == 1 ]]; then
	say "KEEP=1 — leaving $WORK in place"
else
	rm -rf "$WORK"
fi

say ""
if [[ $fail -eq 0 ]]; then
	say "Phase 90 QA: all ${#STEPS[@]} step(s) passed, the user's tree, session and Dock are untouched"
else
	say "Phase 90 QA: $fail problem(s) — see above"
fi
exit $fail
