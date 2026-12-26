#!/bin/zsh
# Phase-95 QA harness — a submenu you can hover is a submenu you can select.
#
# The owner's report of 2026-12-14 10:12, with a screenshot of the Language menu
# open and the "E" submenu beside it:
#
#   "in the Language tab, I will hover over C language, and then select sub-menu
#   language. It will pop-up normally when the mouse is stationary and hovering over
#   the language text. but as soon as I move the mouse to select a sub language (you
#   know the option with C, C#, ... CMAKE, etc). The window keeps disapeering and
#   therefore I cannot select it."
#
# Both halves of that sentence were load-bearing, and the second version of this
# harness is the reason they were read carefully. The first version asked the window
# server "is the submenu's window in the list" and answered yes to every speed of the
# pointer's move — so it reported that the defect did not reproduce. It does. The
# window server keeps an ordered-out window in the list it returns even for
# kCGWindowListOptionOnScreenOnly, and the entry still carries a kCGWindowIsOnscreen
# key whose value is FALSE. Presence is not visibility. Read the boolean, and the
# report is exactly right: at every speed tried — 1 px steps, 4 px, 12 px, a jump
# straight into the submenu — the submenu left the screen on the FIRST step of the
# move, and stayed up as long as the pointer rested on the row without moving.
#
# That is the whole defect, and it is in -[NppMenuPopupController _hoverAt:]:
#
#   Being inside the parent level's WINDOW was treated as "go back one level", so the
#   hover trimmed the child away before it asked which ROW the pointer was on. The row
#   is the only thing Windows asks, and -setHoverInLevel:at: already owns that rule.
#   Worse, because the row had not changed, that method returned early and never
#   re-armed the open — so the submenu could not come back on its own. The pointer had
#   to leave the row and return to it, which is the flicker of "keeps disappearing":
#   open on the hover, gone on the move, open again, gone again.
#
# The fix is one call site and one helper: the hover now trims to the level it is in
# only as far as the CHILD OF THE ROW IT IS ON (-trimToLevel:keepingRowChild:), and
# the press and the Left key keep the plain trim, because those really are Windows'
# "go back" actions.
#
# Why the steps are these two:
#
#   road    the report, walked as it was written — a real click on the menu-bar title,
#           the pointer on the "C" row, the submenu opens, the pointer rests (it is
#           there), the pointer moves right into it (it is STILL there), and a real
#           click on "C". The claim is the model's own: the buffer's language becomes
#           "c". A submenu that merely survives is not what the owner asked for.
#
#   close   the negative half, which the fix could easily have broken. The pointer
#           moves to the row after "C": that row has a submenu too, so the child
#           switches (its window number changes — the pointer moved the SUBMENU, not
#           just the highlight). Then the pointer moves to "KIXtart", a row with no
#           submenu, and the child goes away. A fix that only ever keeps submenus open
#           has not reproduced Windows; it has broken the menu.
#
# Neither step can be done from inside the app. The popup's tracking loop is modal and
# polls the hardware pointer, so a seam cannot also be the pointer, and a seam that
# pretended to be would leave the harness measuring whichever of the two drivers won.
# The pointer events come from outside through the HID tap, which means the shell
# running this harness must be trusted for Accessibility; without that trust the menu
# never opens and the step says so instead of reporting a pass it did not reach.
#
# The row geometry comes from the port (-[NppMenuPopupController _qaDumpLevel:],
# NPP_QA_POPUP_DUMP=1), and the seam's reported frame is checked against the frame the
# window server is drawing (`frame dumped-vs-server=1`). Two processes, one window,
# every run: the coordinate flip between Cocoa's bottom-left and the window server's
# top-left is the kind of thing that silently puts every click on the desktop, and this
# very Mac answered two different heights for it during the work on this phase.
#
# `suite` is the three self-tests with their totals pinned: this phase changes one
# hover rule and adds one dump method, so a total that moved would mean it touched
# something else.
#
# Every launch is a sandbox: its own -settingsDir, its own NPP_QA_INSTANCE_DIR,
# -nosession, NPP_QA_NO_DOCK=1, starting from /private/tmp — the port reads its own
# startup directory while it loads (Parameters.cpp:374-378) and macOS guards that read
# inside Desktop, Documents and Downloads, so a harness launching from this checkout
# asks the owner a question on every run (see LAUNCH_CWD). The user's settings tree,
# session.xml and Dock are witnessed before and after, and a run that moves any of them
# is a failing run even if every row compared. Nothing here reaches the network, and
# nothing here touches the CrossOver reference: the only processes any step kills are
# ones whose executable path is this build tree's own.
#
# And the pointer is parked at the end of every step. It is a shared resource: a gate
# that warps it and walks away leaves the next gate measuring wherever it was left.
# That is how Phase 90's `bands` step failed for a moment during this phase — its
# synthetic press is judged against where the hardware pointer is, and another harness
# had left the pointer on the content area. It passed in 7 s with the pointer parked,
# and it now parks its own.
#
# Usage:  ./run.sh              both roads, then the suites (~4 min)
#         ./run.sh road         only the owner's road (~30 s)
#         ./run.sh --list       the step names
# Env:    KEEP=1   leave /tmp/p95-qa in place (the sandboxes and the logs)

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
OUT="$PORT/qa/phase95"
EXPECTED="$OUT/expected.txt"
WCLICK="$PORT/qa/phase54/wclick.py"

WORK=/tmp/p95-qa

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p95-tree-before.txt
TREE_AFTER=/tmp/p95-tree-after.txt
SESSION_BEFORE=/tmp/p95-session-before.md5
SESSION_AFTER=/tmp/p95-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. It cannot reach the CrossOver reference — those processes are
# `winewrapper.exe`, `wineserver` and `Menu Helper`. See AGENTS.md.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

# Where every launch starts from, and why it is not the repository: the port's
# startup-directory read is guarded by macOS inside ~/Desktop, and this checkout lives
# there. See qa/phase92's LAUNCH_CWD for the backtrace.
LAUNCH_CWD=/private/tmp

ALL_STEPS=(road close deact suite)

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

no_instances() {
	local what=$1 n
	n=$(count_instances)
	[[ $n == 0 ]] && return 0
	bad "$what: $n instance(s) of this build tree still running — the step must leave none"
	pkill -9 -f "$PORT_PATTERN" 2>/dev/null
	sleep 1
}

# park_pointer — leave the hardware pointer over the desktop, outside this app's
# window. See the header: it is a shared resource and the next gate reads it.
park_pointer() { python3 "$WCLICK" park 2>/dev/null | sed 's/^/        /' >&2; }

snapshot_real_tree() {
	( cd "$USERDIR_REAL" && { find plugins -type f -print
		ls config.xml session.xml shortcuts.xml contextMenu.xml langs.xml stylers.xml \
		   workspace.xml themes.xml borrowing.xml 2>/dev/null
	} | sort | xargs md5 ) > "$1" 2>/dev/null
}

# launch <name> — one sandboxed instance with both seams on. Sets RUN_LOG and RUN_PID.
# `exec` keeps $! the app's own pid rather than a subshell's.
launch() {
	local name=$1
	RUN_LOG=$WORK/$name.log
	local cfg=$WORK/cfg-$name inst=$WORK/inst-$name
	rm -rf "$cfg" "$inst"; mkdir -p "$cfg" "$inst"
	rm -f "$RUN_LOG"
	( cd "$LAUNCH_CWD" && exec env PWD="$LAUNCH_CWD" NPP_QA_NO_DOCK=1 \
		NPP_QA_SKIP_SELFTEST=1 NPP_QA_INSTANCE_DIR="$inst" \
		NPP_QA_PHASE95=Language NPP_QA_POPUP_DUMP=1 \
		"$BIN" "-settingsDir=$cfg" -nosession ) < /dev/null > "$RUN_LOG" 2>&1 &
	RUN_PID=$!
}

end_instance() {
	local what=$1
	kill -9 "$RUN_PID" 2>/dev/null
	wait "$RUN_PID" 2>/dev/null
	sleep 1
	no_instances "$what"
	park_pointer
}

# walk <step> <mode> — drive one road and keep its claim rows. The driver's own
# stderr (the deltas, the step counts, where the submenu was lost) goes to the notes
# file and to the console: it is a diagnosis, not a claim, and pinning pixels would
# make this gate red over a font change.
walk() {
	local step=$1 mode=$2 rc
	python3 "$OUT/road.py" "$mode" "$RUN_LOG" > "$WORK/$step.rows" 2> "$WORK/$step.notes"
	rc=$?
	[[ -s $WORK/$step.notes ]] && sed 's/^/        /' "$WORK/$step.notes" >&2
	return $rc
}

# compare <section> <rows-file> <sentence> — the expected table's section against the
# rows the run wrote, field by field, in order.
compare() {
	local section=$1 rows=$2 sentence=$3
	python3 - "$EXPECTED" "$rows" "$section" "$sentence" <<'PY'
import io, sys

def pairs(line):
    out = []
    for tok in line.split():
        k, sep, v = tok.partition("=")
        if sep:
            out.append((k, v))
    return out

want, in_want = [], False
for l in io.open(sys.argv[1], encoding="utf-8"):
    t = l.strip()
    if t.startswith("#section"):
        in_want = t.split(None, 1)[1].strip() == sys.argv[3]
        continue
    if in_want and t and not t.startswith("#"):
        want.append(pairs(t))

got = [pairs(l) for l in io.open(sys.argv[2], encoding="utf-8") if l.strip()]

bad = 0
if len(want) != len(got):
    print("FAIL: the %s run wrote %d row(s), the expected table has %d"
          % (sys.argv[3], len(got), len(want)))
    for i, g in enumerate(got):
        print("      got  %d: %s" % (i + 1, " ".join("%s=%s" % kv for kv in g)))
    bad += 1

for i in range(min(len(want), len(got))):
    w, g = want[i], got[i]
    if [k for k, _ in w] != [k for k, _ in g]:
        print("FAIL: row %d: expected the keys %s, the run wrote %s"
              % (i + 1, [k for k, _ in w], [k for k, _ in g]))
        bad += 1
        continue
    for (kw, vw), (kg, vg) in zip(w, g):
        if vw != vg:
            print("FAIL: row %d: %s: expected %s, got %s" % (i + 1, kw, vw, vg))
            bad += 1

if bad == 0:
    print("all %d rows: %s" % (len(want), sys.argv[4]))
sys.exit(bad)
PY
	[[ $? == 0 ]] || bad "$3: the report does not match expected.txt (see above)"
}

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

step_road() {
	say "--- road: Language ▸ C ▸ C, with a real pointer"
	launch road
	walk road road
	local rc=$?
	end_instance "road"

	if [[ $rc != 0 ]]; then
		say "    the rows it got to:"
		sed 's/^/        /' "$WORK/road.rows" >&2
		if grep -q "begin ready=0" "$WORK/road.rows" 2>/dev/null; then
			bad "road: the road never started — the app did not become active, or the"
			bad "road:   shell running this harness is not trusted for Accessibility,"
			bad "road:   which posting a real pointer event needs"
		else
			bad "road: the owner's road did not finish — the submenu or the selection"
			bad "road:   was lost on the way, which is the defect this phase fixes"
		fi
	fi
	compare road "$WORK/road.rows" \
		"the submenu survives the move into it, and the language is selected"
}

step_close() {
	say "--- close: the moves that must still close it"
	launch close
	walk close close
	local rc=$?
	end_instance "close"
	[[ $rc != 0 ]] && { say "    the rows it got to:"
		sed 's/^/        /' "$WORK/close.rows" >&2
		bad "close: the road did not finish, so the negative half was not measured" }
	compare close "$WORK/close.rows" \
		"another submenu row switches the child and a plain row closes it"
}

step_deact() {
	say "--- deact: the popup leaves with the application (owner report 2026-12-25)"
	launch deact
	walk deact deact
	local rc=$?
	end_instance "deact"
	[[ $rc != 0 ]] && { say "    the rows it got to:"
		sed 's/^/        /' "$WORK/deact.rows" >&2
		bad "deact: the road did not finish, so the deactivation claim was not measured" }
	compare deact "$WORK/deact.rows" \
		"another application in front takes the popup with it, and the menu still opens"
}

step_suite() {
	say "--- suite: the three suites, unchanged totals"
	local log=$WORK/suite.log cfg=$WORK/cfg-suite inst=$WORK/inst-suite
	rm -rf "$cfg" "$inst"; mkdir -p "$cfg" "$inst"
	rm -f "$log"
	# The cwd is part of the suite's contract: NppSelfTest.cpp opens
	# Resources/localization/english.xml through a path relative to the cwd and SKIPS
	# its four english.xml checks when that open fails, so the same suite answers 195
	# from any other directory and still prints "ALL checks passed". PWD matches, so
	# the port's startup-directory read answers from it rather than opening the
	# directory (qa/phase92).
	( cd "$PORT" && exec env PWD="$PORT" NPP_QA_SELFTEST=1 NPP_QA_NO_DOCK=1 \
		NPP_QA_INSTANCE_DIR="$inst" "$BIN" "-settingsDir=$cfg" -nosession ) \
		< /dev/null > "$log" 2>&1 &
	local pid=$! i ok=0
	for i in $(seq 1 400); do
		grep -q "NppEditorView self-test:" "$log" 2>/dev/null && { ok=1; break; }
		kill -0 "$pid" 2>/dev/null || break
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

	# Pinned. Phase 95 changes one hover rule and adds one dump method; it adds no
	# check and removes none, so a total that moved would mean it changed behaviour
	# the suites measure while it was at it.
	local got_n
	# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
	# they belong to the baseline rather than to a corpus, and every harness here took
	# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
	local -a want=(199 159 3460)
	for i in 1 2 3; do
		got_n=$(grep "self-test:" "$log" | sed -n "${i}p" | sed -nE 's/.*ALL ([0-9]+) checks.*/\1/p')
		[[ $got_n == ${want[$i]} ]] \
			|| bad "suite: suite $i reported '$got_n', expected ${want[$i]} — Phase 95 must not move the totals"
	done
	say "    totals pinned: 199 / 159 / 3460"
	no_instances "suite"
	park_pointer
}

# ---------------------------------------------------------------------------
# preflight
# ---------------------------------------------------------------------------

[[ -x "$BIN" ]] || { say "no built app at $BIN — build Debug first (docs/BUILD.md)"; exit 2; }
[[ -f "$EXPECTED" ]] || { say "no expected table at $EXPECTED"; exit 2; }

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

park_pointer

for s in $STEPS; do
	case $s in
		road)  step_road ;;
		close) step_close ;;
		deact) step_deact ;;
		suite) step_suite ;;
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
	bad "the user's settings tree changed — this harness only ever launches with its own"
	say "    -settingsDir, so nothing here should be able to write to it:"
	diff -u "$TREE_BEFORE" "$TREE_AFTER" | head -20 | sed 's/^/        /' >&2
fi

if [[ $(cat "$SESSION_BEFORE") == $(cat "$SESSION_AFTER") ]]; then
	say "user's session.xml: unchanged ($(cat "$SESSION_AFTER"))"
else
	bad "the user's session.xml changed ($SESSION_BEFORE -> $SESSION_AFTER)"
fi

DOCK_AFTER=$(dock_count)
if [[ $DOCK_AFTER == $DOCK_BEFORE ]]; then
	say "Dock: $DOCK_AFTER of our tiles, exactly the $DOCK_BEFORE it started with"
else
	bad "the user's Dock changed ($DOCK_BEFORE -> $DOCK_AFTER)"
fi

no_instances "the run"
park_pointer

say ""
if [[ $fail == 0 ]]; then
	say "Phase 95 QA: all ${#STEPS[@]} step(s) green — the submenu is still there when"
	say "the pointer arrives in it, and the language you aimed at is the one you get."
	exit 0
fi
say "Phase 95 QA: $fail failure(s) across ${#STEPS[@]} step(s)."
exit 1
