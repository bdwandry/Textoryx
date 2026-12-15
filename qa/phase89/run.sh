#!/bin/zsh
# Phase-89 QA harness — a dialog a menu-bar click opens appears in front of the
# frame and stays there.
#
# The user's report of 2026-12-12: "when I launch the app, press anything on the
# top bar — all of the windows spawn behind the main application window". The
# screenshots showed the About panel behind the frame, and the report said what
# the fix must achieve: in front of the application, and locked in front of it.
#
# The cause was the popup controller's teardown. The chosen row's command ran
# inside the tracking loop, and the teardown that hands key status back to the
# main window — -[NSWindow makeKeyAndOrderFront:], which RAISES it — then ran
# after the command had already spawned the dialog. Every dialog opened from
# the bar was therefore ordered, and immediately buried, in the same call
# sequence. The toolbar and the key equivalents never passed through that
# teardown, which is why only the menu bar showed the bug. The fix runs the
# chosen command after the restore (NppMenuPopupController.mm), and the owned
# rule the reference gets from CreateDialogParam's parent (StaticDialog.cpp:500)
# arrives as the child-window attachment (NppOwnedDialog.mm).
#
# What this harness refuses to accept is anything weaker than the user's own
# flow. The seam (NPP_QA_PHASE89, AppDelegate._qa89Act) drives the real chain:
# -[NppMenuBarView openMenuAtIndex:] opens the real owner-drawn popup, the
# chosen row executes through the loop's own keyboard model (a type-ahead
# character computed from the live menu exactly as -_keyDown: matches, posted
# from a background thread into the queue the loop drains), the real command
# runs, and the dialog's real order-front lands. Then the z-order is measured
# from CGWindowListCopyWindowInfo — the WindowServer's own front-to-back list,
# so the harness reads what the screen shows, not what the app believes — and
# "locked" is tested by raising the frame under the open dialog, which is the
# ordering a click on the frame performs.
#
# The pre-fix run is in README.md: with both fixes disabled the same seam
# reports about-in-front=0, pref-in-front=0 and pref-still-in-front=0. The
# checks can fail, which is what makes them checks.
#
# The steps:
#
#   zorder  the seam above, every row of expected.txt compared
#
#   suite   the three suites, totals pinned. Phase 89 touches no suite code,
#           so a total that moves would mean the phase changed behaviour the
#           suites measure while it was at it
#
# Every launch is a sandbox: its own -settingsDir, its own NPP_QA_INSTANCE_DIR,
# NPP_QA_NO_DOCK=1 and NPP_QA_SKIP_SELFTEST=1. The popup loop dismisses a menu
# while the app is not active, so the seam activates the app itself — measured
# possible even under the accessory policy, so no Dock tile is involved. The
# user's settings tree, session.xml and Dock are witnessed before and after, and
# a run that moves any of them is a failing run even if every row compared.
# Nothing here sends anything to the network, and nothing here touches the
# CrossOver reference: the only processes any step kills are ones whose
# executable path is this build tree's own.
#
# Usage:  ./run.sh              both steps, in the order above (~2 min)
#         ./run.sh zorder       only the seam
#         ./run.sh --list       the step names
#
# Env:    KEEP=1   leave /tmp/p89-qa in place (the sandbox and the logs)

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
OUT="$PORT/qa/phase89"
EXPECTED="$OUT/expected.txt"

WORK=/tmp/p89-qa

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p89-tree-before.txt
TREE_AFTER=/tmp/p89-tree-after.txt
SESSION_BEFORE=/tmp/p89-session-before.md5
SESSION_AFTER=/tmp/p89-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. It cannot reach the CrossOver reference — those processes
# are `winewrapper.exe`, `wineserver` and `Menu Helper`. See AGENTS.md.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

ALL_STEPS=(zorder suite)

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
}

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

step_zorder() {
	say "--- zorder: a dialog opened from the bar is in front, and stays"
	launch zorder NPP_QA_PHASE89=1
	if ! wait_for "p89: reported" 60 "the seam report"; then
		bad "zorder: the seam never reported — the launch died before it, or the popup chain wedged"
		tail -8 "$RUN_LOG" 2>/dev/null | sed 's/^/        /' >&2
		end_instance "zorder"
		return
	fi
	end_instance "zorder"

	# The rows, extracted once so the comparison reads the same table the log
	# holds. `wait=` is dropped: seconds spent becoming active are a timing.
	grep -o "p89: [a-z].*" "$RUN_LOG" | sed 's/^p89: //' | grep -v "reported" \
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
    print("all %d rows say the dialog is where the user expects it" % len(want))
sys.exit(bad)
PY
	[[ $? == 0 ]] || { bad "zorder: the report does not match expected.txt (see above)"; }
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

	# Pinned. Phase 89 defers one dispatch and attaches child windows; neither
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
			|| bad "suite: suite $i reported '$got_n', expected ${want[$i]} — Phase 89 must not move the totals"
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
		zorder)   step_zorder ;;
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
	say "Phase 89 QA: all ${#STEPS[@]} step(s) passed, the user's tree, session and Dock are untouched"
else
	say "Phase 89 QA: $fail problem(s) — see above"
fi
exit $fail
