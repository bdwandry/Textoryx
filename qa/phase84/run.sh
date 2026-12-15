#!/bin/zsh
# Phase-84 QA harness — the docked container's caption and tab strip, on screen.
#
# The claim this harness exists to hold is a drawing claim: HIGH_CAPTION of owner-drawn
# caption and a TCS_BOTTOM|TCS_OWNERDRAWFIXED tab strip, painted per DockingCont.cpp and
# reaching the screen in both appearances and in both active states. Nothing else in the
# repository can hold it. The suite's assertions are behavioural — its docking checks
# ask which container holds a panel, and not one of them looks at a pixel — and the
# earlier screenshot harnesses measure windows and dialogs, never a docked panel's chrome. That gap is how
# "the caption never reaches the screen" stood in the ledger for two phases while the
# caption drew correctly — a claim nothing could disagree with is not a verified claim,
# it is an unverified one.
#
# So the four steps each answer a question only they can answer:
#
#   geometry   the container's own arithmetic, asserted IN the process against the
#              reference's constants (DockingCont.h:43-51, DockingCont.cpp:538-541,
#              :565-566, :595-596, :611-630, :1084-1087, :1266) and logged as
#              `p84: container checks 34/34`. Restated from the reference rather than read
#              back from the constants the drawing uses, so a check cannot follow a bug.
#   interact   the caption and the tabs driven through the real mouse handlers with
#              synthetic events — a tab click selects, a caption double-click floats all
#              (DMM_FLOATALL) and docks all again (DMM_DOCKALL), a tab-strip double-click
#              moves the ACTIVE panel alone (DMM_FLOAT), a drag off a tab starts the
#              gripper with the from-tab flag, and the close button closes the panel.
#              `p84: interaction checks 15/15`.
#   pixels     four captures (light, dark, light-active, dark-active) read back at the
#              rects the PORT reported for them, by checkpx.py. The port says where it
#              painted; the harness says what landed there. Pairs carry the relations a
#              single capture cannot: the active caption's brush against the inactive
#              one's, and the dark tab content sitting 3pt lower than the light one's
#              (OffsetRect +4 at :714, then -1 in drawTabItem).
#   suite      the three C++/Objective-C suites, unchanged totals, no FAIL lines.
#
# Every launch is a sandbox: its own -settingsDir, its own NPP_QA_INSTANCE_DIR,
# NPP_QA_NO_DOCK=1, NPP_QA_SKIP_SELFTEST=1 (except the suite step) and -nosession.
# Captures go through tools/nppshot.py, which photographs by window id and never
# activates, raises or moves anything — so the user's CrossOver reference, which sits on
# the same screen, is never disturbed. The user's settings tree, session.xml and Dock are
# witnessed before and after, and a run that moves any of them is a failing run even if
# every check above passed.
#
# Nothing here prints to the user's screen, and nothing here touches the network.
#
# Usage:  ./run.sh                    every step, in the order above (~4 min)
#         ./run.sh pixels suite       only these steps
#         ./run.sh --list             the step names
#
# Env:    KEEP=1   leave /tmp/p84-qa in place (the sandboxes and every log)

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
NPPSHOT="$PORT/tools/nppshot.py"
CHECKPX="$PORT/qa/phase84/checkpx.py"

OUT="$PORT/qa/phase84"
WORK=/tmp/p84-qa

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p84-tree-before.txt
TREE_AFTER=/tmp/p84-tree-after.txt
SESSION_BEFORE=/tmp/p84-session-before.md5
SESSION_AFTER=/tmp/p84-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path, anchored
# at argv[0]. Unanchored it matches any process that merely NAMES the bundle (a harness,
# a tail, a build script); narrowed to this tree it misses a copy of the build launched
# from elsewhere, which carries no -settingsDir and so runs in the user's own tree. It
# cannot reach the CrossOver reference: those processes are `winewrapper.exe`,
# `wineserver` and `Menu Helper`. See AGENTS.md hard constraint 6.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

ALL_STEPS=(geometry interact pixels suite)

# The four capture states. The names are the checkpx.py modes; the env is how the launch
# gets there (NPP_QA_DOCK=tabs puts two panels in the left container, which is the only
# way to get a tab strip; NPP_QA_PHASE74=dark forces the appearance; NPP_QA_PHASE84=focus
# hands the first responder to the docked panel so the caption draws ACTIVE).
MODES=(light dark active darkactive)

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

# no_instances <what> — hard constraint 6, after every step: a step that leaves its
# instance alive is a bug in that step, and the next step's launch would only hide it.
no_instances() {
	local what=$1 n
	n=$(count_instances)
	[[ $n == 0 ]] && return 0
	bad "$what: $n instance(s) of this build tree still running — the step must leave none"
	pkill -9 -f "$PORT_PATTERN" 2>/dev/null
	sleep 1
}

snapshot_real_tree() {
	# The whole pipeline inside the subshell: xargs outside it resolves relative names
	# against the harness's cwd, answers "No such file or directory" for every one, and
	# then reports "identical" — the most dangerous kind of broken check.
	( cd "$USERDIR_REAL" && { find plugins -type f -print
		ls config.xml session.xml shortcuts.xml contextMenu.xml langs.xml stylers.xml \
		   workspace.xml themes.xml borrowing.xml 2>/dev/null
	} | sort | xargs md5 ) > "$1" 2>/dev/null
}

# env_for <mode> — sets ENVV to the launch environment that produces one capture state.
# (It sets an array rather than printing words: zsh does not word-split an unquoted
# expansion the way a POSIX shell does, so a list handed back as one string would arrive
# as one argument.)
# NPP_QA_DOCK=tabs is what puts two panels in the left container, the only way to get a
# tab strip at all; NPP_QA_PHASE74=dark forces the appearance; NPP_QA_PHASE84 is the
# seam itself, and =focus hands the first responder to the docked panel so the caption
# draws in its ACTIVE state (refreshActiveStates, the IsChild test).
env_for() {
	case $1 in
		light)      ENVV=(NPP_QA_DOCK=tabs NPP_QA_PHASE84=1) ;;
		dark)       ENVV=(NPP_QA_DOCK=tabs NPP_QA_PHASE74=dark NPP_QA_PHASE84=1) ;;
		active)     ENVV=(NPP_QA_DOCK=tabs NPP_QA_PHASE84=focus) ;;
		darkactive) ENVV=(NPP_QA_DOCK=tabs NPP_QA_PHASE74=dark NPP_QA_PHASE84=focus) ;;
		*)          ENVV=(NPP_QA_DOCK=tabs NPP_QA_PHASE84=1) ;;
	esac
}

# pairs_for <mode> — sets PAIRV to the modes this one is judged against. The two brush
# relations (active vs inactive, dark vs light) and the dark theme's vertical shift are
# relations between two captures of the same container, so they need a partner.
pairs_for() {
	case $1 in
		light)      PAIRV=(active dark) ;;
		dark)       PAIRV=(light darkactive) ;;
		active)     PAIRV=(light) ;;
		darkactive) PAIRV=(dark light) ;;
		*)          PAIRV=() ;;
	esac
}

# shoot <mode> — one sandboxed capture through tools/nppshot.py, plus the console log the
# hook wrote. Sets SHOT_PNG and SHOT_LOG (globals, not stdout: a step that captured inside
# a command substitution would lose its own failures with the subshell that raised them).
# The shutter waits for the hook's own final line, so "the window is up" is never taken
# for "the caption has drawn".
shoot() {
	local mode=$1 kv
	SHOT_PNG=$WORK/$mode.png SHOT_LOG=$WORK/$mode.log
	local -a args
	env_for "$mode"
	for kv in $ENVV; do args+=(--env "$kv"); done
	if ! python3 "$NPPSHOT" port "p84-$mode" "$SHOT_PNG" \
		--wait "p84: container checks" --log "$SHOT_LOG" "${args[@]}" > "$WORK/$mode.shot" 2>&1; then
		bad "shoot/$mode: nppshot failed — $(tail -2 "$WORK/$mode.shot" | tr '\n' ' ')"
		return 1
	fi
	[[ -s $SHOT_PNG ]] || { bad "shoot/$mode: $SHOT_PNG is empty"; return 1; }
	[[ -s $SHOT_LOG ]] || { bad "shoot/$mode: the hook's log was not kept"; return 1; }
	return 0
}

# report_line <log> <pattern> — the hook's own summary, with the NSLog prefix stripped.
report_line() {
	grep -o "$2" "$1" 2>/dev/null | tail -1
}

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

step_geometry() {
	say "--- geometry: the caption/tab arithmetic, asserted in the process"
	local m png log got
	for m in light dark; do
		shoot "$m" || continue
		png=$SHOT_PNG log=$SHOT_LOG
		got=$(report_line "$log" 'p84: container checks [0-9]*/[0-9]* [A-Za-z]*')
		[[ -n $got ]] || { bad "geometry/$m: the container never reported its checks"; continue; }
		say "    $got"
		[[ $got == *"34/34 ok"* ]] \
			|| bad "geometry/$m: $got — the container's caption/tab arithmetic disagrees with the reference"
		# 34 is what the phase's own list holds: the caption's fill/text/close rects, the
		# isInRect zones, and the strip, client host and tab tiling. A smaller count means
		# a block stopped running, which is the failure shape a bare total hides best.
		say "      caption $(report_line "$log" 'caption [-0-9,]* active=[0-9]')"
		say "      strip   $(report_line "$log" 'strip [-0-9,]*')  tabs $(grep -c 'p84:   tab\[' "$log")"
		no_instances "geometry/$m"
	done
}

step_interact() {
	say "--- interact: the caption and tabs driven through the mouse handlers"
	local log=$WORK/interact.log png=$WORK/interact.png kv
	local -a args
	env_for light
	for kv in $ENVV; do args+=(--env "$kv"); done
	args+=(--env "NPP_QA_PHASE84=interact")
	python3 "$NPPSHOT" port p84-interact "$png" --wait "p84: interaction checks" \
		--log "$log" "${args[@]}" > "$WORK/interact.shot" 2>&1 \
		|| { bad "interact: nppshot failed — $(tail -2 "$WORK/interact.shot" | tr '\n' ' ')"; return; }
	local got
	got=$(report_line "$log" 'p84: interaction checks [0-9]*/[0-9]* [A-Za-z]*')
	[[ -n $got ]] || { bad "interact: the interaction checks never ran"; no_instances "interact"; return; }
	say "    $got"
	[[ $got == *"15/15 ok"* ]] \
		|| { bad "interact: $got"; grep 'p84: act ' "$log" | grep FAIL | head -6 | sed 's/^/        /' >&2; }
	grep -o 'p84: act .*' "$log" | sed 's/^/      /'
	no_instances "interact"
}

step_pixels() {
	say "--- pixels: the caption and the tab strip read back at the rects the port reported"
	local m
	typeset -A ok_state=()
	for m in $MODES; do
		shoot "$m" || continue     # shoot already writes to $WORK/<mode>.{png,log}
		ok_state[$m]=1
		say "    $m: $m.png $(wc -c < $WORK/$m.png | tr -d ' ') bytes, log $(wc -l < $WORK/$m.log | tr -d ' ') lines"
		no_instances "pixels/$m"
	done
	local n_have=${#ok_state}
	(( n_have == ${#MODES} )) || { bad "pixels: only $n_have of ${#MODES} states were captured"; return; }

	# Each state is judged on its own and then against the states it pairs with: the two
	# brush relations need two captures of the same container, and so does the dark
	# theme's vertical shift.
	local p args n badn
	for m in $MODES; do
		args=()
		pairs_for "$m"
		for p in $PAIRV; do args+=(--pair $WORK/$p.png $WORK/$p.log $p); done
		python3 "$CHECKPX" $WORK/$m.png $WORK/$m.log $m "${args[@]}" > "$WORK/$m.px" 2>&1
		if [[ $? != 0 ]]; then
			badn=$(grep -c '^FAIL' "$WORK/$m.px")
			bad "pixels/$m: $badn pixel check(s) failed"
			grep '^FAIL' "$WORK/$m.px" | sed 's/^/        /' >&2
		fi
		n=$(grep -c '^ok' "$WORK/$m.px")
		say "    $m: $n ok, $(grep -c '^FAIL' "$WORK/$m.px") fail — $(tail -1 "$WORK/$m.px")"
	done
	say "    the full read-outs are kept at \$WORK/<mode>.px (KEEP=1 to look)"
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

	# The totals are pinned: Phase 84 changes how the caption and the tabs DRAW, and the
	# docking suite is behavioural, so a total that moved would mean this phase reached
	# further than it claims to. (`i` is already this function's local — the wait loop
	# above uses it — and zsh's `local` PRINTS a variable it is told about that already
	# has a value, which would leak "i=11" into the report.)
	local got_n
	# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
	# they belong to the baseline rather than to a corpus, and every harness here took
	# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
	local -a want=(199 159 3460)
	for i in 1 2 3; do
		got_n=$(grep "self-test:" "$log" | sed -n "${i}p" | sed -nE 's/.*ALL ([0-9]+) checks.*/\1/p')
		[[ $got_n == ${want[$i]} ]] \
			|| bad "suite: suite $i reported '$got_n', expected ${want[$i]} — Phase 84 must not move the totals"
	done
	say "    totals pinned: 199 / 159 / 3460"
	no_instances "suite"
}

# ---------------------------------------------------------------------------
# the sweep
# ---------------------------------------------------------------------------

if [[ ${1:-} == --list ]]; then
	print "steps: ${ALL_STEPS[*]}"
	exit 0
fi

[[ -x "$BIN" ]] || { say "no built app at $BIN — build the Textoryx scheme first"; exit 2; }
[[ -f $CHECKPX ]] || { say "no $CHECKPX"; exit 2; }
# The suite's cwd is part of its contract (NppSelfTest.cpp opens Resources/localization/
# english.xml through a path relative to the cwd and skips 4 checks when that open
# fails), so the suite step is right only from the port root.
cd "$PORT" || { say "cannot cd to $PORT"; exit 2; }
[[ -z $(pgrep -f "$PORT_PATTERN") ]] || {
	say "an instance of this build tree is already running — quit it first:"
	say "this sweep ends instances as part of its checks, and it must not end yours."
	exit 2
}

mkdir -p "$OUT" "$WORK"
snapshot_real_tree "$TREE_BEFORE"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"
DOCK_BEFORE=$(dock_count)

say "user's settings tree (witness): $(wc -l < "$TREE_BEFORE" | tr -d ' ') file(s)"
say "user's session.xml (witness): $(cat "$SESSION_BEFORE")"
say "user's Dock (witness): $DOCK_BEFORE of our tiles"
say "work dir: $WORK"
say ""

STEPS=("$@")
[[ ${#STEPS[@]} -eq 0 ]] && STEPS=($ALL_STEPS)
for s in $STEPS; do
	[[ ${ALL_STEPS[(r)$s]} == $s ]] || { say "unknown step '$s' — known: ${ALL_STEPS[*]}"; exit 2; }
done

for s in $STEPS; do
	case $s in
		geometry) step_geometry ;;
		interact) step_interact ;;
		pixels)   step_pixels ;;
		suite)    step_suite ;;
	esac
	say "    (Dock ours after $s: $(dock_count), started at $DOCK_BEFORE · config.xml $(md5 -q "$USERDIR_REAL/config.xml" 2>/dev/null))"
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

# The Dock gets time to settle before it is judged: the count is not synchronous, and a
# release in flight looks like a leftover for ~10 s. A real leftover never goes back by
# itself, so waiting costs nothing on a good run and still catches the bad one.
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
	say "Phase 84 QA: all ${#STEPS[@]} step(s) passed, the user's tree, session and Dock are untouched"
else
	say "Phase 84 QA: $fail problem(s) — see above"
fi
exit $fail
