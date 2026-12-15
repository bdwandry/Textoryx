#!/bin/zsh
# Phase-80 QA harness — the documents, checked against the code they describe.
#
# Phase 80 adds no behaviour. It adds five documents and the machinery that keeps them
# true, which means its gate cannot be "did the editor survive" (that is what `suite` and
# `baseline` are for) — it has to be "does every sentence a reader can follow still lead
# somewhere real". Three kinds of claim are checkable in a document, and this harness
# checks all three:
#
#   log         the phase log's own structure. 84 rows, one entry per phase whose row says
#               it is done, the header's progress count agreeing with the table, and the
#               generated index agreeing with both. The index links every entry with the
#               anchor GitHub would give it, so a heading rewrite breaks a gate rather
#               than a reader.
#   links       every markdown link target and every backticked path in the fourteen
#               documents PROSE names,
#               plus every `#anchor`. A path may be relative to the document or to the
#               repository — both are tried; a name that only exists as a runtime file
#               (session.xml and the rest of the settings tree) is excused, because that
#               claim is about a running machine, not this checkout.
#   cites       every `file.ext:NN` citation: the file must exist in one of the two
#               checkouts and the line must be inside it. Beyond that it reports how many
#               citations also *name* something in the file they cite, and fails only if
#               that number collapses — prose that compares two products can cite either
#               side, and a gate that pretends otherwise gets switched off.
#   guide       the twelve generated tables, re-derived from their sources and compared
#               byte for byte: the menu bar, the status bar, the gap list, the settings
#               files, the document index, both key tables, the six exports, the served
#               messages, the notification codes and the plugin layout. One fact, one
#               implementation, one place to be right.
#   plugin      the plugin guide's promises against the code: the two loaders resolve
#               exactly the six documented exports, the sample plugin defines them, the
#               folder literals the boot creates are the ones the guide draws, the served
#               and relayed `NPPM_*` counts agree with the switch, and every notification
#               that fires is documented.
#   coverage    every document in docs/ is in the index, and the index lists nothing that
#               is not on disk. The failure this prevents is the quiet one: a document
#               nobody was ever sent to.
#   suite       the editor suite with both corpora: 199 / 159 / 3559.
#   baseline    the same suite with no corpus: 3460, the number every earlier harness
#               pins. A documentation phase that moved either number touched code.
#
# Six of the eight steps need no build and no launch at all — a document is data. The two
# that do launch are the regression proof, and they launch the way every harness here
# does: accessory policy (AGENTS.md hard constraint 8), its own -settingsDir and
# NPP_QA_INSTANCE_DIR, ended by the harness (hard constraint 6). The Dock, the user's
# settings tree and session.xml are witnessed before and after; a run that moves any of
# them fails whatever the checks said. The CrossOver reference is not touched: every
# comparison here is between two files.
#
# Usage:  ./run.sh                 every step
#         ./run.sh log links       only these steps
#         ./run.sh --list          the step names
#
# Env:   KEEP=1  leave /tmp/p80-qa in place (the sandboxes and the logs)
#        NPP_QA_P80_BLESS=1  regenerate the generated blocks from the data (do it on
#                            purpose: `guide` is the gate that keeps them honest)

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
OUT="$PORT/qa/phase80"
WORK=/tmp/p80-qa
DOCS="$OUT/docs.py"

# The suite's totals, exactly as every earlier harness expects them. Phase 80 adds no
# in-app block, so these are not a number this phase chose — they are the number a
# documentation phase must not move.
# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
# they belong to the baseline rather than to a corpus, and every harness here took
# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
TOTAL_WITH_BOTH=3559
TOTAL_WITHOUT_CORPUS=3460
TOTAL_CORE=199
TOTAL_BUFFER=159

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p80-tree-before.txt
TREE_AFTER=/tmp/p80-tree-after.txt
SESSION_BEFORE=/tmp/p80-session-before.md5
CONFIG_BEFORE=/tmp/p80-config-before.md5
SESSION_AFTER=/tmp/p80-session-after.md5
CONFIG_AFTER=/tmp/p80-config-after.md5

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

ALL_STEPS=(log links cites guide plugin coverage suite baseline)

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

qa_end() {
	local pid=$1 i
	[[ -n $pid ]] || return 0
	kill -TERM "$pid" 2>/dev/null
	for i in $(seq 1 20); do
		kill -0 "$pid" 2>/dev/null || break
		[[ $(ps -o state= -p "$pid" 2>/dev/null | tr -d ' ') == Z* ]] && break
		sleep 0.5
	done
	kill -9 "$pid" 2>/dev/null
	wait "$pid" 2>/dev/null
	sleep 1
}

snapshot_real_tree() {
	( cd "$USERDIR_REAL" && { find plugins -type f -print
		ls config.xml session.xml shortcuts.xml contextMenu.xml langs.xml stylers.xml \
		   workspace.xml themes.xml borrowing.xml 2>/dev/null
	} | sort | xargs md5 ) > "$1" 2>/dev/null
}

# run_docs <step> <mode> [args...] — one mode of docs.py, its output echoed, its exit
# status the step's verdict. Every mode prints its own FAIL lines already, and every mode
# runs from the repository root because four of its source roots are relative.
run_docs() {
	local step=$1 mode=$2; shift 2
	local out rc
	out=$(cd "$PORT" && python3 "$DOCS" "$mode" "$@" 2>&1)
	rc=$?
	print -u2 -- "$out" | sed 's/^/    /'
	[[ $rc == 0 ]] || bad "$step: docs.py $mode exited $rc"
	return $rc
}

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

step_log() {
	say "--- log: the phase log's rows, entries, index and header"
	run_docs log log
	no_instances "log"
}

step_links() {
	say "--- links: every link, every backticked path, every anchor"
	run_docs links links
	no_instances "links"
}

step_cites() {
	say "--- cites: every citation resolves to a real file and a real line"
	run_docs cites cites
	no_instances "cites"
}

step_guide() {
	say "--- guide: the generated tables against the data they come from"
	if [[ -n ${NPP_QA_P80_BLESS:-} ]]; then
		run_docs guide guide --write
	else
		run_docs guide guide
	fi
	no_instances "guide"
}

step_plugin() {
	say "--- plugin: the plugin guide against the loader, the switch and project.yml"
	run_docs plugin plugin
	no_instances "plugin"
}

step_coverage() {
	say "--- coverage: every document is in the index, and the index is on disk"
	run_docs coverage coverage
	no_instances "coverage"
}

# run_suite <tag> <corpus> — one sandboxed launch of the editor suite. Phase 80 changes
# two comments and no behaviour, so these two steps are the regression proof: the totals
# are the ones the Phase-75…79 harnesses pin, and a move means code was touched.
run_suite() {
	local tag=$1 which=$2 want=$3
	local cfg=$WORK/$tag-cfg inst=$WORK/$tag-inst log=$WORK/$tag.log
	rm -rf "$cfg" "$inst" "$log"; mkdir -p "$cfg" "$inst"
	local -a envv=(NPP_QA_SELFTEST=1 NPP_QA_NO_DOCK=1 NPP_QA_INSTANCE_DIR="$inst")
	[[ $which == both ]] && envv+=(NPP_QA_P77_GOLDEN="$PORT/qa/phase77/golden" \
		NPP_QA_P76_GOLDEN="$PORT/qa/phase76/golden" NPP_QA_P76_OUT="$WORK/rewrite")
	# The cwd is part of the suite's contract — see qa/phase92's step_suite: the four
	# english.xml checks are skipped when the relative open fails, so a suite run
	# elsewhere reports 195 against the pinned 199.
	( cd "$PORT" && exec env PWD="$PORT" "${envv[@]}" "$BIN" "-settingsDir=$cfg" -nosession ) \
		< /dev/null > "$log" 2>&1 &
	local pid=$! i
	for i in $(seq 1 400); do
		kill -0 "$pid" 2>/dev/null || break
		grep -q "NppEditorView self-test:" "$log" 2>/dev/null && break
		sleep 1
	done
	qa_end "$pid"
	if ! grep -q "NppEditorView self-test:" "$log"; then
		bad "$tag: the suite never finished — the process was gone before the third summary"
		cp "$log" "$OUT/$tag-died.log" 2>/dev/null
		tail -6 "$log" 2>/dev/null | sed 's/^/        /' >&2
		return
	fi
	local line got
	for line in "NppCore self-test|$TOTAL_CORE" "NppBuffer self-test|$TOTAL_BUFFER" \
	           "NppEditorView self-test|$want"; do
		got=$(grep "${line%%|*}:" "$log" | tail -1 | sed 's/^.*Textoryx\[[0-9]*:[0-9]*\] //')
		[[ -n $got ]] || { bad "$tag: no '${line%%|*}:' line in $log"; continue; }
		[[ $got == *"ALL ${line##*|} checks"* ]] \
			|| bad "$tag: ${line%%|*} answered '$got', not the pinned ${line##*|}"
		say "    $got"
	done
	local n=$(grep -c "FAIL:" "$log")
	[[ ${n:-0} == 0 ]] || { bad "$tag: $n FAIL line(s)"; grep "FAIL:" "$log" | head -4 | sed 's/^/        /' >&2; }
}

step_suite() {
	say "--- suite: both corpora (the family this phase must not have broken)"
	run_suite suite both $TOTAL_WITH_BOTH
	no_instances "suite"
}

step_baseline() {
	say "--- baseline: the same suite with no corpus at all"
	run_suite baseline none $TOTAL_WITHOUT_CORPUS
	no_instances "baseline"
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

[[ -f $DOCS ]] || { bad "docs.py is missing: $DOCS"; exit 1; }
if [[ ${steps[(I)suite|baseline]} != 0 ]] && [[ ! -x $BIN ]]; then
	bad "the Debug bundle is not built: $BIN"
	exit 1
fi

# Measuring next to a running instance proves nothing, and this harness's own cleanup
# would kill it — so refuse to start instead.
if [[ $(count_instances) != 0 ]]; then
	bad "an instance of this build tree is already running — end it first"
	exit 1
fi

rm -rf "$WORK"; mkdir -p "$WORK"
DOCK_BEFORE=$(dock_count)
snapshot_real_tree "$TREE_BEFORE"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null
md5 -q "$USERDIR_REAL/config.xml" > "$CONFIG_BEFORE" 2>/dev/null
say "witnesses: Dock $DOCK_BEFORE of our tiles · the user's settings tree snapshotted · session.xml $(cat "$SESSION_BEFORE") · config.xml $(cat "$CONFIG_BEFORE")"

for s in "${steps[@]}"; do
	function_name="step_$s"
	if (( ! $+functions[$function_name] )); then
		bad "no such step: $s  (try: ${ALL_STEPS[*]})"
		continue
	fi
	$function_name
done

DOCK_AFTER=$(dock_count)
snapshot_real_tree "$TREE_AFTER"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_AFTER" 2>/dev/null
md5 -q "$USERDIR_REAL/config.xml" > "$CONFIG_AFTER" 2>/dev/null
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
	bad "the user's session.xml changed ($(cat "$SESSION_BEFORE")) -> ($(cat "$SESSION_AFTER"))"
fi
if [[ $(cat "$CONFIG_BEFORE") == $(cat "$CONFIG_AFTER") ]]; then
	say "user's config.xml: untouched ($(cat "$CONFIG_AFTER"))"
else
	bad "the user's config.xml changed ($(cat "$CONFIG_BEFORE")) -> ($(cat "$CONFIG_AFTER"))"
fi
if [[ $DOCK_AFTER == $DOCK_BEFORE ]]; then
	say "Dock: $DOCK_AFTER of our tiles, exactly the $DOCK_BEFORE it started with"
else
	bad "the Dock went from $DOCK_BEFORE of our tiles to $DOCK_AFTER"
fi
no_instances "the end of the run"

say ""
if (( fail == 0 )); then
	say "Phase 80: OK — ${#steps[@]} step(s) green; the fourteen documents' links, citations and generated tables agree with the code"
else
	say "Phase 80: $fail failure(s)"
fi
exit $(( fail > 0 ))
