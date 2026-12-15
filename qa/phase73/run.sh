#!/bin/zsh
# Phase-73 QA harness — the Segment I sweep, in one command.
#
# Phase 73 ports nothing. It re-proves Phases 62-72 as a whole and fixes what the
# sweep found, and this script is the part that stays useful afterwards: the segment
# is the plugin system (62-67), the command line and the single instance (68-69), the
# menu-bar icon and the Services verb (70), the updater and the crash-safe tail (71)
# and the context-menu XML (72), and a change anywhere in that block can pass one
# phase's harness while breaking a neighbour's — the plugin loader and the tray both
# run on the boot road, the updater runs on the exit road the handoff also uses, and
# the context menu is built from the same menu tree the Plugins rows are added to.
#
# What it does:
#
#   1. witness the user's own tree (plugin files + session.xml) and the user's Dock,
#      and take the instance count — three things a run of this segment must not move
#   2. run the startup suite twice: against a PRISTINE settings dir and against a
#      copy of the user's own config.xml/shortcuts.xml/plugins. Both have to answer
#      199 / 159 / 3407. A first-run tree is not a cosmetic case: it is the only tree
#      that carries the reference's shipped shortcuts.xml, and that file ships one
#      live example macro, which is what the Phase-73 sweep used to find six checks
#      that had quietly hard-coded "this machine's tree" (see docs/PHASE_LOG.md)
#   3. run every Segment I harness in turn — 66, 67, 68, 70, 71, 72 — the six that
#      exist, in dependency order (a plugin has to load before its menu, a menu before
#      its context menu). Each one is run as its own script, not reimplemented here:
#      this sweep's job is the whole segment at once, and each harness keeps being the
#      authority for its own phase
#   4. after every step, insist that no instance of this build tree is left running
#      (AGENTS.md hard constraint 6), and at the end that the user's Dock holds
#      exactly the items it did before, the user's plugin tree is bit-identical and
#      the user's session.xml has the md5 it started with (hard constraint 8)
#
# Nothing here prints. The only print-shaped thing in the segment is `-quickPrint`,
# which qa/phase68 runs through the CGPDFContext seam into a PDF.
#
# Usage:  ./run.sh              the whole sweep (~25 min: the suite twice, then six harnesses)
#         ./run.sh suite p72    only these steps
#         ./run.sh --list       the step names
#
# Env:    KEEP=1   leave /tmp/p73-qa (the two suite sandboxes and their logs) in place
#         SEED=0   skip the seeded suite run (the pristine one then runs alone)

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"

OUT="$PORT/qa/phase73"
WORK=/tmp/p73-qa
PRISTINE=$WORK/pristine
SEEDED=$WORK/seeded
INSTDIR=$WORK/instance

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_REAL_BEFORE=/tmp/p73-tree-real-before.txt
TREE_REAL_AFTER=/tmp/p73-tree-real-after.txt
SESSION_BEFORE=/tmp/p73-session-before.md5
SESSION_AFTER=/tmp/p73-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. Two hazards, both measured on 2026-12-10:
#
#   * unanchored, the pattern matches any process that merely *mentions* the bundle in
#     its arguments. `pgrep -f "Contents/MacOS/Textoryx"` answered a
#     `python3 -c '...' --watch /Users/x/Textoryx.app/Contents/MacOS/Textoryx` beside
#     the real instance, so an unanchored `pkill -9` kills the user's editor, a
#     `tail -f`, or a build script that names the bundle.
#   * narrowed to the build tree, it misses a copy of this build that lives somewhere
#     else — a harness sandbox, or wherever Launch Services decides to start the
#     registered bundle. That is the one instance that must never survive: it carries no
#     `-settingsDir`, so it runs in the user's own settings tree.
#
# It still cannot reach the user's CrossOver reference: that container's processes are
# `winewrapper.exe`, `wineserver` and `Contents/MacOS/Menu Helper`, and none of their
# command lines begins with a path ending in `Contents/MacOS/Textoryx`.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

# The segment's harnesses, in the order their features come alive.
HARNESS_STEPS=(p66 p67 p68 p70 p71 p72)
ALL_STEPS=(launch suite p66 p67 p68 p70 p71 p72)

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

# no_instances <what> — hard constraint 6, checked after every step rather than only
# at the end: a harness that leaves its instance alive is a bug in THAT harness, and
# the next step's "one instance at a time" guard would otherwise just hide it.
no_instances() {
	local what=$1 n
	n=$(count_instances)
	[[ $n == 0 ]] && return 0
	bad "$what: $n instance(s) of this build tree still running — the step must leave none"
	pkill -9 -f "$PORT_PATTERN" 2>/dev/null
	sleep 1
}

# The user's own settings, as a witness. Not just the plugin tree: the suite's Phase-21
# `<History>` tests leave the in-memory user document with a rebuilt, empty `<History>`
# node, and whatever config dir the exit save reaches gets `<History />` written into it
# (Phase 72's entry calls this out, and Phase 73 found the user's own `config.xml` carrying
# exactly that from a run that predated the sandboxing). So every XML the port writes is
# witnessed, plus the plugin tree — and `WinePrefix`/`WinePluginFixtures` are the user's
# CrossOver fixtures, not ours, so they stay out of the walk.
snapshot_real_tree() {
	# The whole pipeline runs INSIDE the subshell: `xargs' in the outer shell would
	# resolve the relative names against the harness's own cwd and answer "No such file
	# or directory" for every one of them — which, printed as "0 file(s)" and then
	# "identical to before", is the most dangerous kind of broken check.
	( cd "$USERDIR_REAL" && { find plugins -type f -print
		ls config.xml session.xml shortcuts.xml contextMenu.xml langs.xml stylers.xml \
		   workspace.xml themes.xml borrowing.xml 2>/dev/null
	} | sort | xargs md5 ) > "$1" 2>/dev/null
}

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

# run_suite <name> <cfgdir> — one suite launch, sandboxed, and its three summaries.
# The suite neutralizes the command-line settings dir for its own duration (Phase 73,
# see -[AppDelegate _runEditorSelfTests]), which is what makes this possible at all:
# before that, load() re-applied the dir over every block's own temp tree, a p25 block
# read back a file it had not written, and its substr(npos) threw — the Phase-71
# exception road then turned the throw into a modal box that stopped the launch. That
# is why every harness in this family used to run the suite bare, i.e. on the user's
# own config dir.
run_suite() {
	local name=$1 cfg=$2
	# Two `local' lines on purpose: zsh does not let the right-hand side of one
	# assignment in a list see a name assigned earlier in the same list.
	local log=$WORK/$name.log
	rm -rf "$cfg"; mkdir -p "$cfg" "$INSTDIR"
	if [[ $name == seeded ]]; then
		# The user's own settings, copied. Read-only: the copy is what the launch
		# gets, their tree is never opened for writing by anyone here.
		cp "$USERDIR_REAL/config.xml" "$USERDIR_REAL/shortcuts.xml" "$cfg/" 2>/dev/null
		cp "$USERDIR_REAL/stylers.xml" "$USERDIR_REAL/langs.xml" "$cfg/" 2>/dev/null
		[[ -d $USERDIR_REAL/plugins ]] && cp -R "$USERDIR_REAL/plugins" "$cfg/" 2>/dev/null
	fi

	NPP_QA_SELFTEST=1 NPP_QA_NO_DOCK=1 NPP_QA_INSTANCE_DIR="$INSTDIR" \
		"$BIN" -settingsDir="$cfg" -nosession < /dev/null > "$log" 2>&1 &
	local pid=$! i ok=0
	for i in $(seq 1 400); do
		kill -0 "$pid" 2>/dev/null || break
		grep -q "NppEditorView self-test:" "$log" 2>/dev/null && { ok=1; break; }
		sleep 1
	done
	[[ $ok == 1 ]] || bad "suite/$name: the suite never finished"

	# The sandbox is the whole point of the launch, so it goes SIGTERM: a clean exit
	# writes the sandbox and tells the Dock it is done. SIGKILL only what ignores it.
	kill -TERM "$pid" 2>/dev/null
	for i in $(seq 1 20); do
		kill -0 "$pid" 2>/dev/null || break
		# An exited child of this shell is a zombie until the shell reaps it, and a
		# zombie is gone as far as the Dock and the one-instance rule are concerned.
		[[ $(ps -o state= -p "$pid" 2>/dev/null | tr -d ' ') == Z* ]] && break
		sleep 0.5
	done
	kill -9 "$pid" 2>/dev/null
	wait "$pid" 2>/dev/null
	sleep 1

	local line n got
	for line in "NppCore self-test" "NppBuffer self-test" "NppEditorView self-test"; do
		# `local got' would belong to the loop body, but zsh prints a bare `local x'
		# that is re-declared while x already holds a value — so it is declared once,
		# above, and assigned here.
		got=$(grep "$line:" "$log" | tail -1 | sed 's/^.*Textoryx\[[0-9]*:[0-9]*\] //')
		[[ -n $got ]] || { bad "suite/$name: no '$line:' line in $log"; continue; }
		[[ $got == *"ALL"* ]] || bad "suite/$name: $got"
		say "    $got"
	done
	n=$(grep -c "FAIL:" "$log")
	[[ ${n:-0} == 0 ]] || { bad "suite/$name: $n FAIL line(s)"; grep "FAIL:" "$log" | head -4 | sed 's/^/        /' >&2; }
}

step_suite() {
	say "--- suite, pristine settings dir"
	run_suite pristine "$PRISTINE"
	no_instances "suite/pristine"
	if [[ ${SEED:-1} == 1 ]]; then
		say "--- suite, the user's settings copied into a sandbox"
		run_suite seeded "$SEEDED"
		no_instances "suite/seeded"
	fi
}

# step_launch — the invariant every other check here assumes: ONE launch owns exactly ONE
# Dock spot. It is a step rather than a comment because the road that broke it was
# invisible from inside the app: the self-test suite activates the application ~30 times,
# every activation is a front-application change, and the Dock answers EACH ONE WITH A NEW
# TILE. Measured 2026-12-09 with the system log: one process, one LaunchServices
# check-in, 25 SETFRONT in 450 ms, 20 "Inserting tile … _handleLaunchNotification:" at
# Dock indexes 19…38, one coalescing pass — 18 blank tiles left in the user's Dock, which
# no quit removed and only a Dock restart did. Two launches are measured, because the fix
# has two halves and each half needs its own witness:
#
#   A. the launch a USER makes — LaunchServices, no QA environment at all. It must run no
#      suite (the suite is opt-in, NPP_QA_SELFTEST=1, and compiled out of every
#      configuration but Debug) and it must hold exactly base+1 items while alive and
#      base again once it is gone;
#   B. the launch a DEVELOPER asks for — NPP_QA_SELFTEST=1 without the seam. It runs the
#      suite and stays out of the Dock entirely: base at every reading, before, during and
#      after. It must never become Regular, because becoming Regular materializes every
#      activation the suite made at once (measured: 23 -> 41 in a single step).
step_launch() {
	local base=$(dock_count) o=$WORK/launch-user.log
	local cfg=$WORK/cfg-launch inst=$WORK/inst-launch
	rm -rf "$cfg" "$inst" "$WORK/cfg-suite" "$WORK/inst-suite"
	mkdir -p "$cfg" "$inst"
	rm -f "$o"

	say "--- A. the launch a user makes (LaunchServices, no QA environment)"
	open -n "$APP" --stdout "$o" --stderr "$o" --args "-settingsDir=$cfg" -nosession
	local i n peak=$base
	for i in 1 2 3; do
		sleep 10
		n=$(dock_count)
		(( n > peak )) && peak=$n
	done
	local p=$(pgrep -f "$PORT_PATTERN" | head -1)
	[[ -n $p ]] || bad "launch: the user-style launch did not start"
	[[ $(count_instances) == 1 ]] || bad "launch: $(count_instances) instances answering one launch"
	[[ $peak == $((base + 1)) ]] \
		|| bad "launch: our tiles reached $peak for a baseline of $base — a launch owns exactly ONE tile"
	if grep -q "self-test" "$o"; then
		bad "launch: a plain launch ran the self-test suite — it must be opt-in (NPP_QA_SELFTEST=1)"
	else
		say "    no suite in the launch's own log, our tiles peaked at $peak for a baseline of $base"
	fi
	[[ -n $p ]] && kill -TERM "$p" 2>/dev/null
	for i in $(seq 1 30); do
		[[ -z $(pgrep -f "$PORT_PATTERN") ]] && break
		sleep 1
	done
	no_instances "launch/user"
	# The tile goes away with the process, but not synchronously — the Dock takes a
	# moment to notice (the same release-in-flight the settle window at the end of this
	# file exists for). So the step waits for it and then judges: a launch that leaves its
	# one tile behind is exactly the failure this step was written for.
	for i in $(seq 1 30); do
		[[ $(dock_count) == $base ]] && break
		sleep 1
	done
	[[ $(dock_count) == $base ]] \
		|| bad "launch: our tiles are at $(dock_count), not the $base it started with — the launch left its tile behind"
	say "    after quit: $(dock_count) items, back to the $base it started from"

	say "--- B. the launch a developer asks for (NPP_QA_SELFTEST=1, no seam)"
	local s=$WORK/launch-suite.log
	mkdir -p "$WORK/cfg-suite" "$WORK/inst-suite"
	rm -f "$s"
	NPP_QA_SELFTEST=1 NPP_QA_INSTANCE_DIR="$WORK/inst-suite" "$BIN" "-settingsDir=$WORK/cfg-suite" \
		-nosession < /dev/null > "$s" 2>&1 &
	local sp=$!
	for i in 1 2 3; do
		sleep 10
		[[ $(dock_count) == $base ]] \
			|| bad "launch/suite: our tiles moved to $(dock_count) while a suite launch ran — it must never have one (baseline $base)"
	done
	for i in $(seq 1 180); do
		[[ $(grep -c "self-test: ALL" "$s") == 3 ]] && break
		sleep 1
	done
	[[ $(grep -c "self-test: ALL" "$s") == 3 ]] \
		|| bad "launch/suite: the suite did not answer with its three summaries"
	kill -TERM "$sp" 2>/dev/null
	for i in $(seq 1 30); do
		[[ -z $(pgrep -f "$PORT_PATTERN") ]] && break
		sleep 1
	done
	kill -9 "$sp" 2>/dev/null
	no_instances "launch/suite"
	say "    suite ran, our tiles held at $(dock_count) throughout (baseline $base)"
}

# A harness step: run the phase's own script, take its exit code, and quote its own
# verdict line. The full log stays in /tmp/p73-qa/<step>.log.
step_harness() {
	# Split for the same reason as run_suite: zsh evaluates a `local' list's right-hand
	# sides before any of its names exist.
	local step=$1
	local script=$PORT/qa/phase${step#p}/run.sh
	local log=$WORK/$step.log
	[[ -x $script ]] || { bad "$step: $script is missing or not executable"; return; }
	say "--- $step ($(basename "$(dirname "$script")")/run.sh)"
	"$script" > "$log" 2>&1
	local rc=$?
	if [[ $rc == 0 ]]; then
		say "    $(grep -E "^Phase [0-9]+ QA:" "$log" | tail -1)"
	else
		bad "$step: exit $rc — the details are in $log"
		grep -E "^FAIL:|Phase [0-9]+ QA:" "$log" | tail -6 | sed 's/^/        /' >&2
	fi
	no_instances "$step"
}

# ---------------------------------------------------------------------------
# the sweep
# ---------------------------------------------------------------------------

if [[ ${1:-} == --list ]]; then
	print "steps: ${ALL_STEPS[*]}"
	print "harnesses: ${HARNESS_STEPS[*]}"
	exit 0
fi

[[ -x "$BIN" ]] || { say "no built app at $BIN — build the Textoryx scheme first"; exit 2; }
# The suite's own working directory is part of its contract: NppSelfTest.cpp:1009 opens the
# shipped Resources/localization/english.xml through a path RELATIVE TO THE CWD and skips the
# 4 checks inside it when the open fails, so a launch from anywhere but the port root prints
# a green "ALL 195 checks passed" instead of 199. cd here, so this harness says the same
# thing wherever it was invoked from (qa/phase76/run.sh also pins the totals themselves).
cd "$PORT" || { say "cannot cd to $PORT"; exit 2; }
[[ -z $(pgrep -f "$PORT_PATTERN") ]] || {
	say "an instance of this build tree is already running — quit it first:"
	say "this sweep ends instances as part of its checks, and it must not end yours."
	exit 2
}

mkdir -p "$OUT" "$WORK"
snapshot_real_tree "$TREE_REAL_BEFORE"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"
DOCK_BEFORE=$(dock_count)

say "user's settings tree (witness): $(wc -l < "$TREE_REAL_BEFORE" | tr -d ' ') file(s)"
say "user's session.xml (witness): $(cat "$SESSION_BEFORE")"
say "user's Dock (witness): $DOCK_BEFORE of our tiles"
say "work dir: $WORK"
say ""

STEPS=("$@")
[[ ${#STEPS[@]} -eq 0 ]] && STEPS=($ALL_STEPS)
for s in $STEPS; do
	[[ $s == launch || $s == suite || ${HARNESS_STEPS[(r)$s]} == $s ]] || { say "unknown step '$s' — known: ${ALL_STEPS[*]}"; exit 2; }
done

# Each step's own Dock count is printed, because the count is the only evidence that
# tells WHICH harness made a tile — and a tile is the one side effect a run of this
# segment cannot be debugged afterwards, once every instance is gone. The number is
# read after the step's own cleanup, so what shows up here is a tile the step left,
# not the transient one it held while it was alive.
for s in $STEPS; do
	case $s in
		launch) step_launch ;;
		suite) step_suite ;;
		*)     step_harness $s ;;
	esac
	say "    (Dock ours after $s: $(dock_count), started at $DOCK_BEFORE · config.xml $(md5 -q "$USERDIR_REAL/config.xml" 2>/dev/null))"
done

# ---------------------------------------------------------------------------
# the invariants
# ---------------------------------------------------------------------------
say ""
snapshot_real_tree "$TREE_REAL_AFTER"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_AFTER" 2>/dev/null || echo none > "$SESSION_AFTER"

if diff -u "$TREE_REAL_BEFORE" "$TREE_REAL_AFTER" > /dev/null; then
	say "user's settings tree: identical to before"
else
	bad "the USER's settings tree changed:"
	diff -u "$TREE_REAL_BEFORE" "$TREE_REAL_AFTER" | sed 's/^/    /' >&2
	say "    (a \`<History />\` in config.xml is the suite's Phase-21 side effect finding a"
	say "     bare launch — see the Phase-72 entry and this file's run_suite() note)"
fi
if [[ $(cat "$SESSION_BEFORE") == $(cat "$SESSION_AFTER") ]]; then
	say "user's session.xml: unchanged ($(cat "$SESSION_AFTER"))"
else
	bad "the user's session.xml changed ($(cat "$SESSION_BEFORE") -> $(cat "$SESSION_AFTER")) — something escaped its sandbox"
fi

# The Dock is given time to catch up before it is judged, because the count is not a
# synchronous answer: a full 13-mode run of qa/phase68 leaves one blank tile at the
# moment it ends and the Dock takes it back on its own within ~10 s (measured
# 2026-12-08: 23 -> 24 at t+0, 23 from t+10 on, every mode individually 23 the whole
# time). That is a release in flight, not a leftover, and the invariant this sweep
# cares about is the one AGENTS.md hard constraint 8 states — no tile left behind once
# everything is done. A leftover (the SIGKILL-while-visible kind, or the +22 the tray's
# quit road used to make) never goes back by itself, so 90 s of waiting costs nothing
# on a good run and still catches it.
DOCK_AFTER=$(dock_count)
for i in $(seq 1 90); do
	[[ $(dock_count) == $DOCK_BEFORE ]] && break
	sleep 1
done
DOCK_AFTER=$(dock_count)
if [[ $DOCK_AFTER == $DOCK_BEFORE ]]; then
	say "Dock: $DOCK_AFTER of our tiles, exactly the $DOCK_BEFORE it started with"
else
	bad "the Dock holds $DOCK_AFTER of our tiles where it started with $DOCK_BEFORE, and did not settle in 90 s — a run left a tile behind (a tile named $(product_tile), or a blank one a killed instance left)."
	say "    A tile is never taken back by killing the app that made it: the repair is"
	say "    'killall Dock'. See AGENTS.md hard constraint 8 and qa/phase70's tile mode."
fi
no_instances "the sweep"

if [[ ${KEEP:-0} == 1 ]]; then
	say "KEEP=1 — leaving $WORK in place (the two suite sandboxes and every step's log)"
else
	rm -rf "$WORK"
fi

say ""
if [[ $fail -eq 0 ]]; then
	say "Phase 73 sweep: ${#STEPS[@]} step(s) green, the user's tree, session and Dock are untouched"
else
	say "Phase 73 sweep: $fail problem(s) — see above"
fi
exit $fail
