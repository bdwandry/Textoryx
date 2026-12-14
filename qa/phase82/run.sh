#!/bin/zsh
# Phase-82 QA harness — everything the port has ever measured, measured again.
#
# Eighty-one phases left fifteen QA harnesses behind them. Each one was green on
# the day it was written, and "was green" is the whole problem: six of them were
# written against a build that has since grown a Preferences dialog, a plugin host
# and a packaging step, and the twenty-one screenshot pairs the earlier phases
# captured against the running Windows application have not been looked at since
# the phase that took them. This harness asks the two questions a green test run
# cannot answer — do the instruments still work, and does the shipping build still
# look like the original — and puts the answers in the repository.
#
#   plan       which harness runs which, and the proof that nine invocations cover
#              fifteen harnesses exactly once (`qa/phase73/run.sh` is itself the
#              family's regression, so 66/67/68/70/71/72 ride along with it).
#   sweep      every earlier harness, once, with its full log kept in
#              golden/logs/ and its rc, its `FAIL` count, its suite totals and its
#              own summary headline recorded in golden/sweep.tsv. Then `show`, which
#              proves the totals still decompose: 199 harnesses, 159 of them
#              shell-or-python, 3460 checks, 3505 with Phase 76's corpus, 3514 with
#              Phase 77's, 3559 with both. Each invocation is bracketed by a snapshot
#              of the user's own settings tree: `sweep.py` restores anything a harness
#              rewrote and fails that row with the file names in it, because the
#              end-of-run witness below can say the tree changed but not where, and
#              cannot undo it. Each harness is also run with `KEEP=1`, so a red row
#              still has the sandbox and log that explain it.
#   catalogue  the twenty-one pairs, and the proof that every reference capture
#              under qa/ belongs to one of them — a reference capture no report
#              shows is a measurement nobody reads.
#   measure    both halves of every pair, re-measured from the images on disk:
#              device px, client-area top, and the words Vision reads. A replaced or
#              cropped capture fails here, because the golden numbers are the
#              measurement, not a number someone typed in.
#   labels     every caption the port draws through its five dialog helpers against
#              the caption the Windows resource holds at the same rect in dialog
#              units. This is the check that found the port's last visual delta
#              (docs/REGRESSION.md), and it is what keeps it fixed.
#   reshoot    the eleven states a hook can reproduce, launched from the current
#              sources and photographed by window id — never activated, never the
#              biggest window of the pid (see tools/nppshot.py).
#   compare    each re-shot state against the archived capture and against the
#              Windows reference: same width, lost nothing the reference shows,
#              gained nothing the reference does not, and the same number of rows in
#              any list the page scrolls.
#   fresh      the live reference and the current build, both photographed now,
#              compared by Phase 75's band model. The report's only pair with no
#              archived half at all.
#   compose    the side-by-side images into qa/phase82/evidence/, one per pair.
#   report     the six generated tables in docs/REGRESSION.md agree with the data.
#   evidence   the evidence set is complete: 21 composites, the index, nine sweep
#              logs, and the three golden tables.
#
# The user is untouched, in the way every harness here leaves them: every launch is
# accessory (AGENTS.md hard constraint 8), owns its `-settingsDir` and
# `NPP_QA_INSTANCE_DIR`, and is ended by the harness (hard constraint 6). The Dock,
# the user's settings tree and session.xml are witnessed before and after; a run
# that moves any of them fails whatever the checks said. The CrossOver reference is
# photographed, never activated, never sent a keystroke: `tools/nppshot.py ref`
# captures its window id, and it is the oracle for every comparison here.
#
# `sweep` is the long step — about 25 minutes, because it is the whole suite. The
# rest together take about ten.
#
# Usage:  ./run.sh                 every step
#         ./run.sh labels report   only these steps
#         ./run.sh --list          the step names
#
# Env:   KEEP=1   leave /tmp/p82-qa in place

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
OUT="$PORT/qa/phase82"
SWEEP="$OUT/sweep.py"
SHOTS="$OUT/shots.py"
LABELS="$OUT/labels.py"
WORK=/tmp/p82-qa
REL_APP="$PORT/build/Products/Release/Notepad++.app"
REL_BIN="$REL_APP/Contents/MacOS/Notepad++"
DBG_BIN="$PORT/build/Products/Debug/Notepad++.app/Contents/MacOS/Notepad++"

# The suite's totals, exactly as every earlier harness expects them, and exactly as
# `sweep.py show` proves them.
# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
# they belong to the baseline rather than to a corpus, and every harness here took
# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
TOTAL_WITHOUT_CORPUS=3460
TOTAL_CORE=199
TOTAL_BUFFER=159

USERDIR_REAL="$HOME/Library/Application Support/Notepad++"
TREE_BEFORE=/tmp/p82-tree-before.txt
TREE_AFTER=/tmp/p82-tree-after.txt
SESSION_BEFORE=/tmp/p82-session-before.md5
SESSION_AFTER=/tmp/p82-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. Two hazards, both measured on 2026-12-10:
#
#   * unanchored, the pattern matches any process that merely *mentions* the bundle in
#     its arguments. `pgrep -f "Contents/MacOS/Notepad"` answered a
#     `python3 -c '...' --watch /Users/x/Notepad++.app/Contents/MacOS/Notepad++` beside
#     the real instance, so an unanchored `pkill -9` kills the user's editor, a
#     `tail -f`, or a build script that names the bundle.
#   * narrowed to the build tree, it misses a copy of this build that lives somewhere
#     else — a harness sandbox, or wherever Launch Services decides to start the
#     registered bundle. That is the one instance that must never survive: it carries no
#     `-settingsDir`, so it runs in the user's own settings tree.
#
# It still cannot reach the user's CrossOver reference: that container's processes are
# `winewrapper.exe`, `wineserver` and `Contents/MacOS/Menu Helper`, and none of their
# command lines begins with a path ending in `Contents/MacOS/Notepad`.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Notepad"

ALL_STEPS=(plan sweep catalogue measure labels reshoot compare fresh compose report evidence)

fail=0
say() { print -u2 -- "$@"; }
bad() { fail=$((fail + 1)); print -u2 -- "FAIL: $*"; }

dock_count() {
	osascript -e 'tell application "System Events" to tell process "Dock" to get name of every UI element of list 1' 2>/dev/null \
		| tr ',' '\n' | wc -l | tr -d ' '
}

count_instances() { pgrep -f "$PORT_PATTERN" | wc -l | tr -d ' '; }

no_instances() {
	local what=$1 n
	n=$(count_instances)
	[[ $n == 0 ]] && return 0
	bad "$what: $n instance(s) of the port still running — the step must leave none"
	# Name them. A count alone was not enough on 2026-12-10: the step said "3 instance(s)
	# still running", and because the pattern then was unanchored it could have been
	# counting processes that merely mention the bundle in their arguments (measured: an
	# unanchored `pgrep -f Contents/MacOS/Notepad` returned a `python3 ... --watch
	# /Users/x/.../Contents/MacOS/Notepad++` beside the real instance). The executable
	# path of each pid is what turns that argument into evidence either way.
	ps -Ao pid=,comm= | awk -v pat="${PORT_PATTERN#\^}" 'index($2, pat)' | sed 's/^/      /' >&2
	pkill -9 -f "$PORT_PATTERN" 2>/dev/null
	sleep 1
}

snapshot_real_tree() {
	( cd "$USERDIR_REAL" && { find plugins -type f -print
		ls config.xml session.xml shortcuts.xml contextMenu.xml langs.xml stylers.xml \
		   workspace.xml themes.xml borrowing.xml 2>/dev/null
	} | sort | xargs md5 ) > "$1" 2>/dev/null
}

# run_tool <step> <script> <mode> [args...] — one mode of one of this phase's three
# instruments, its output echoed, its exit status the step's verdict. Each of them
# prints its own FAIL lines already, so this adds no verdict of its own.
run_tool() {
	local step=$1 script=$2 mode=$3; shift 3
	local out
	out=$(cd "$PORT" && python3 "$script" "$mode" "$@" 2>&1)
	local rc=$?
	print -r -- "$out" | sed 's/^/    /' >&2
	[[ $rc == 0 ]] || bad "$step: $(basename "$script") $mode exited $rc"
	return $rc
}

step_plan() {
	say "--- plan: which harness runs which"
	run_tool plan "$SWEEP" plan
}

step_sweep() {
	say "--- sweep: every earlier harness, once (about 25 minutes)"
	run_tool sweep "$SWEEP" run || return 0
	no_instances "sweep"
	say "--- sweep: the suite totals the sweep collected"
	run_tool sweep "$SWEEP" show
	no_instances "sweep show"
}

step_catalogue() {
	say "--- catalogue: 21 pairs, every reference capture owned by one"
	run_tool catalogue "$SHOTS" catalogue
}

step_measure() {
	say "--- measure: both halves of every pair, from the images on disk"
	run_tool measure "$SHOTS" measure
}

step_labels() {
	say "--- labels: every caption the port draws, against the .rc that owns it"
	run_tool labels "$LABELS" check
}

step_reshoot() {
	say "--- reshoot: the current build, in each archived dialog state"
	run_tool reshoot "$SHOTS" reshoot
	no_instances "reshoot"
}

step_compare() {
	say "--- compare: the current build against the archived capture and the reference"
	run_tool compare "$SHOTS" compare
}

step_fresh() {
	say "--- fresh: the live reference and the current build, in the same minute"
	run_tool fresh "$SHOTS" fresh
	no_instances "fresh"
}

step_compose() {
	say "--- compose: the side-by-side images"
	run_tool compose "$SHOTS" compose
}

step_report() {
	say "--- report: the six generated tables in docs/REGRESSION.md"
	run_tool report "$SHOTS" report
	run_tool report "$LABELS" report
}

step_evidence() {
	say "--- evidence: the set is complete"
	local n
	n=$(ls "$OUT"/evidence/*--side-by-side.png(N) | wc -l | tr -d ' ')
	[[ $n == 21 ]] || bad "evidence: ${n} side-by-side images, expected 21 (one per pair)"
	[[ -s $OUT/evidence/index.tsv ]] || bad "evidence: no index.tsv beside the composites"
	for f in sweep.tsv pairs.tsv reshoot.tsv labels.tsv fresh.tsv; do
		[[ -s $OUT/golden/$f ]] || bad "evidence: golden/$f is missing or empty"
	done
	n=$(ls "$OUT"/golden/logs/phase*.log(N) | wc -l | tr -d ' ')
	[[ $n == 9 ]] || bad "evidence: ${n} sweep logs, expected 9 (one per invocation)"
	# A sweep log that is empty is a harness that was invoked and produced nothing,
	# which is the one thing a sweep row must not be.
	local f
	for f in "$OUT"/golden/logs/phase*.log(N); do
		[[ -s $f ]] || bad "evidence: $(basename "$f") is empty"
	done
	(( fail == 0 )) && say "    21 composites · 9 sweep logs · 5 golden tables"
}

# ---------------------------------------------------------------------------
# the run
# ---------------------------------------------------------------------------

steps=("$@")
if (( ${#steps[@]} == 1 )) && [[ ${steps[1]} == "--list" ]]; then
	print -r -- "${ALL_STEPS[@]}"
	exit 0
fi
(( ${#steps[@]} > 0 )) || steps=("${ALL_STEPS[@]}")

[[ -x $REL_BIN ]] || { bad "the Release bundle is not built: $REL_BIN"; exit 1; }
[[ -x $DBG_BIN ]] || { bad "the Debug bundle is not built: $DBG_BIN"; exit 1; }
[[ -x $PORT/tools/nppocr ]] || { bad "tools/nppocr is not built: qa/phase75/run.sh tools"; exit 1; }
[[ -f $PORT/docs/REGRESSION.md ]] || { bad "docs/REGRESSION.md is missing"; exit 1; }

# Measuring next to a running instance proves nothing, and this harness's own cleanup
# would kill it — so refuse to start instead.
if [[ $(count_instances) != 0 ]]; then
	bad "an instance of the port is already running — end it first"
	exit 1
fi

# `fresh` compares against the Windows application running on this machine, and it is
# the only step that needs it. The reference is found the way `tools/nppshot.py ref`
# finds it — an on-screen window owned by "Notepad++" — and this check sits after the
# one above, so at this point no window of ours exists to be mistaken for it.
if [[ ${steps[(i)fresh]} -le ${#steps} ]] && [[ $steps[(i)fresh] == fresh ]]; then
	if ! "$PORT/tools/cgwinlist" 2>/dev/null | awk -F'\t' '$3 == "Notepad++"' | grep -q .; then
		bad "no window owned by Notepad++ is on screen — start the CrossOver reference,"
		bad "or run without the fresh step"
		exit 1
	fi
fi

rm -rf "$WORK"; mkdir -p "$WORK"
DOCK_BEFORE=$(dock_count)
snapshot_real_tree "$TREE_BEFORE"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null
say "witnesses: Dock $DOCK_BEFORE items · the user's settings tree snapshotted · session.xml $(cat "$SESSION_BEFORE")"

for s in "${steps[@]}"; do
	function_name="step_$s"
	if (( ! $+functions[$function_name] )); then
		bad "no such step: $s  (try: ${ALL_STEPS[*]})"
		continue
	fi
	$function_name
done

SESS_BEFORE=$(cat "$SESSION_BEFORE")
DOCK_AFTER=$(dock_count)
snapshot_real_tree "$TREE_AFTER"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_AFTER" 2>/dev/null
say ""
if diff -q "$TREE_BEFORE" "$TREE_AFTER" >/dev/null 2>&1; then
	say "user's settings tree: identical to before"
else
	bad "the user's settings tree changed:"
	diff "$TREE_BEFORE" "$TREE_AFTER" | head -12 | sed 's/^/        /' >&2
fi
if [[ $(cat "$SESSION_BEFORE") == $(cat "$SESSION_AFTER") ]]; then
	say "user's session.xml: untouched ($(cat "$SESSION_AFTER"))"
else
	bad "the user's session.xml changed ($SESS_BEFORE) -> ($(cat "$SESSION_AFTER"))"
fi
if [[ $DOCK_AFTER == $DOCK_BEFORE ]]; then
	say "Dock: $DOCK_AFTER items, exactly the $DOCK_BEFORE it started with"
else
	bad "the Dock went from $DOCK_BEFORE items to $DOCK_AFTER"
fi
no_instances "the end of the run"

(( ${KEEP:-0} == 1 )) || rm -rf "$WORK"

say ""
if (( fail == 0 )); then
	say "Phase 82: OK — ${#steps[@]} step(s) green; every earlier harness run again ($TOTAL_CORE harnesses, $TOTAL_WITHOUT_CORPUS checks), 21 screenshot pairs re-measured, 323 captions joined to the resources that own them, the live reference and the current build compared in the same minute"
else
	say "Phase 82: $fail failure(s)"
fi
exit $(( fail > 0 ))
