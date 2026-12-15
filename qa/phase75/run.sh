#!/bin/zsh
# Phase-75 QA harness — the port's window against the reference's, on screen.
#
# Phase 75 is the phase that LOOKS. Every phase before it asked "does the behaviour match";
# this one asks "does the window match", and answers it by measuring both applications'
# pixels and adjudicating every difference against the reference source. The engine is
# tools/nppshot.py (capture by window id, band and column geometry), tools/nppocr.m (Vision:
# what a capture says, in points) and tools/cgwinlist.m (which window belongs to which pid);
# the questions are qa/phase75/mainwindow.py and qa/phase75/bootdoc.py.
#
#   tools   the three helpers exist and BUILD. They are compiled on demand rather than
#           committed, so this step is also the check that a fresh clone can run the phase at
#           all — and that the Core Graphics and Vision helpers still compile against the
#           current SDK, which is the part of a screenshot harness that rots silently
#   boot    a launch that asks for NOTHING opens the reference's document: the empty "new 1"
#           in Normal text, "length: 0 · lines: 1". This is the phase's fix, asserted from
#           the status bar the user reads rather than from an internal counter
#   fixture the opposite assertion, in the same harness: a launch that NAMES the fixture
#           (NPP_QA_DEMO_DOC=1) still gets the Phase-3 demo document, byte for byte. The
#           suite depends on it — 3460 checks, and the Phase-23 restore source — so "the
#           demo is a fixture now" has to mean moved, not lost
#   diff    mainwindow.py: the structure, the edge-to-edge distances, the colours and the
#           text of both windows, with a source-level adjudication on every difference. Needs
#           a reference to compare against: it refreshes ref/main.png from a live reference
#           when one is on screen (capture only — never activated, never raised, never
#           clicked), and otherwise compares against the capture stored here
#   suite   the startup suite, sandboxed, unchanged by this phase: 199 / 159 / 3460
#           (3426 until Phase 79, whose accessibility block adds 31 checks to every launch —
#           the phase that moved the family, so its own harness says so here)
#
# Every launch carries NPP_QA_NO_DOCK=1 and its own -settingsDir and NPP_QA_INSTANCE_DIR; the
# suite step asks for the suite by name. AGENTS.md hard constraint 8: one launch owns exactly
# one Dock spot, and the measured way to own none is the accessory policy. Hard constraint 6:
# the harness ends every instance it starts. The user's settings tree, session.xml and Dock
# are witnessed before and after, and a run that moves any of them is a failing run even if
# every check above passed — this phase reads the user's screen, so that is not a formality.
#
# Nothing here prints to the network, and nothing here clicks anything that is not the port's
# own window.
#
# Usage:  ./run.sh                every step (~4 min; the suite is most of it)
#         ./run.sh tools boot     only these steps
#         ./run.sh --list         the step names
#
# Env:   KEEP=1   leave /tmp/p75-qa in place (the sandboxes and every log)
#        NOLIVE=1 do not refresh ref/main.png even if a reference is on screen

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
SHOT=$PORT/tools/nppshot.py
OCR_SRC=$PORT/tools/nppocr.m
WLIST_SRC=$PORT/tools/cgwinlist.m

OUT="$PORT/qa/phase75"
REF_PNG="$OUT/ref/main.png"
WORK=/tmp/p75-qa

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p75-tree-before.txt
TREE_AFTER=/tmp/p75-tree-after.txt
SESSION_BEFORE=/tmp/p75-session-before.md5
SESSION_AFTER=/tmp/p75-session-after.md5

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

ALL_STEPS=(tools boot fixture diff suite)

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

# no_instances <what> — hard constraint 6, after every step: a step that leaves its instance
# alive is a bug in that step, and the next step's launch would just hide it.
no_instances() {
	local what=$1 n
	n=$(count_instances)
	[[ $n == 0 ]] && return 0
	bad "$what: $n instance(s) of this build tree still running — the step must leave none"
	pkill -9 -f "$PORT_PATTERN" 2>/dev/null
	sleep 1
}

# qa_end <pid> — SIGTERM first (a clean exit tells LaunchServices the app is done, which
# is what takes its Dock entry back), SIGKILL only for a process that ignores it.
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

# The user's own tree, as a witness (the same walk qa/phase73 and qa/phase74 use, for the
# same reason: the whole pipeline inside the subshell, or a broken witness reports "identical").
snapshot_real_tree() {
	( cd "$USERDIR_REAL" && { find plugins -type f -print
		ls config.xml session.xml shortcuts.xml contextMenu.xml langs.xml stylers.xml \
		   workspace.xml themes.xml borrowing.xml 2>/dev/null
	} | sort | xargs md5 ) > "$1" 2>/dev/null
}

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

step_tools() {
	say "--- tools: the engine this phase measures with"
	local f bin
	for f in "$WLIST_SRC" "$OCR_SRC"; do
		bin=${f%.m}
		if [[ ! -x $bin ]]; then
			# NOT through head/tail: a closed stdout kills clang before it writes the
			# binary, and the failure looks like a missing file rather than a compiler.
			local out=""
			out=$(clang -fobjc-arc -framework Quartz -framework AppKit -framework Vision \
				-framework CoreImage -o "$bin" "$f" 2>&1) \
				|| { bad "tools: $f does not build: ${out:0:400}"; continue; }
			say "    built $(basename "$bin")"
		else
			say "    $(basename "$bin") already built"
		fi
		[[ -x $bin ]] || bad "tools: $(basename "$bin") is missing and was not built"
	done
	python3 -c "import ast,sys; ast.parse(open('$SHOT').read())" \
		|| bad "tools: $SHOT does not parse"
	local n
	n=$(python3 "$SHOT" list 2>/dev/null | wc -l | tr -d ' ')
	[[ ${n:-0} -gt 0 ]] || bad "tools: nppshot.py list found no windows — screen-recording permission?"
	say "    nppshot.py list sees $n on-screen window(s)"
	# The helpers are only useful if they still agree with each other about what a
	# capture is: the OCR tool must read a real capture back. One existing file, no launch.
	local probe=$OUT/port/boot.png
	if [[ -f $probe ]]; then
		local boxes
		boxes=$("$PORT/tools/nppocr" "$probe" 2>/dev/null | wc -l | tr -d ' ')
		[[ ${boxes:-0} -gt 3 ]] || bad "tools: nppocr read $boxes text box(es) from $probe"
		say "    nppocr reads $boxes text box(es) from an existing capture"
	fi
	no_instances "tools"
}

# shoot <state> <out> [extra --env args...] — the port in one state, photographed, ended.
# All of the sandboxing lives in nppshot.py cmd_port, so the harness cannot forget it.
shoot() {
	local state=$1 out=$2; shift 2
	python3 "$SHOT" port "$state" "$out" "$@" 2>&1 | sed 's/^/    /' >&2
	return ${pipestatus[1]}
}

step_boot() {
	say "--- boot: what a launch that asks for nothing opens"
	mkdir -p "$OUT/port"
	shoot boot "$OUT/port/boot.png" || { bad "boot: the capture failed"; no_instances "boot"; return; }
	python3 "$OUT/bootdoc.py" "$OUT/port/boot.png" empty 2>&1 | sed 's/^/    /' >&2
	[[ ${pipestatus[1]} == 0 ]] || bad "boot: the launch did not open the reference's empty document
	    boot: (the reference's own: FileManager::newEmptyDocument(), Buffer.cpp:1882)"
	no_instances "boot"
}

step_fixture() {
	say "--- fixture: what a launch that NAMES the demo document gets"
	mkdir -p "$OUT/port"
	shoot demo-doc "$OUT/port/demo-doc.png" --env NPP_QA_DEMO_DOC=1 \
		|| { bad "fixture: the capture failed"; no_instances "fixture"; return; }
	python3 "$OUT/bootdoc.py" "$OUT/port/demo-doc.png" demo 2>&1 | sed 's/^/    /' >&2
	[[ ${pipestatus[1]} == 0 ]] || bad "fixture: NPP_QA_DEMO_DOC=1 did not produce the Phase-3 demo
	    fixture: (the suite depends on that document; the boot must not install it on its own)"
	no_instances "fixture"
}

step_diff() {
	say "--- diff: the port's main window against the reference's"
	local port_png=$OUT/port/boot.png
	[[ -f $port_png ]] || { bad "diff: no $port_png — run the boot step"; return; }
	if [[ ${NOLIVE:-0} != 1 ]]; then
		# Capture only. This is the whole reason the harness photographs by window id:
		# -l<id> asks the window server for that window's bits, so the reference is never
		# activated, raised or moved, and the port never needs an activation that would
		# put a tile on the user's Dock.
		python3 "$SHOT" ref main "$REF_PNG" 2>&1 | sed 's/^/    /' >&2
		if [[ ${pipestatus[1]} != 0 ]]; then
			say "    no live reference on screen — comparing against the stored capture"
		fi
	fi
	[[ -f $REF_PNG ]] || { bad "diff: no reference capture at $REF_PNG and no reference running
	    diff: (start the CrossOver reference, or store a capture, or run the steps that made it)"; return; }
	python3 "$OUT/mainwindow.py" "$REF_PNG" "$port_png" 2>&1 | sed 's/^/    /' >&2
	[[ ${pipestatus[1]} == 0 ]] || bad "diff: mainwindow.py reported an unexplained delta"
	no_instances "diff"
}

step_suite() {
	say "--- suite: the startup suite, unchanged by this phase"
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
	qa_end "$pid"
	if [[ $ok != 1 ]]; then
		bad "suite: the suite never finished — the process was gone before the third summary"
		cp "$log" "$OUT/suite-died.log" 2>/dev/null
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

	# Phase 75 moved the demo document behind NppQaDemoDocumentRequested(), and the suite
	# is the one launch that still gets it. If the fixture had quietly stopped installing,
	# the editor suite would not fail — it would answer with a SMALLER number, or with
	# failures from the blocks that compare text against the demo. So the count is pinned
	# at the phase's baseline, not merely "greater than zero".
	local total
	total=$(grep "NppEditorView self-test:" "$log" | tail -1 | sed -nE 's/.*ALL ([0-9]+) checks.*/\1/p')
	[[ $total == 3460 ]] || bad "suite: the editor suite answered '$total', not the 3460 the baseline is"
	say "    editor suite: $total checks — the baseline the demo fixture's blocks depend on"

	# And the suite's own boot document: the suite launch is a fixture launch, so the same
	# proof the boot step makes in pixels is made here from the log.
	if grep -q "p75-state:" "$log"; then
		say "    (the suite launch also announced its state; harmless, and it means the hook"
		say "     the screenshot harness waits for is reachable from the suite path too)"
	fi
	no_instances "suite"
}

# ---------------------------------------------------------------------------
# the driver
# ---------------------------------------------------------------------------

if [[ ${1:-} == --list ]]; then
	print -r -- "${ALL_STEPS[@]}"
	exit 0
fi

STEPS=("${@:-}")
[[ ${#STEPS[@]} == 0 || -z ${STEPS[1]} ]] && STEPS=("$ALL_STEPS[@]")
for s in "${STEPS[@]}"; do
	[[ " ${ALL_STEPS[*]} " == *" $s "* ]] || { say "unknown step '$s'; known: ${ALL_STEPS[*]}"; exit 2; }
done

[[ -x $BIN ]] || { say "no $BIN — build the Textoryx scheme first"; exit 2; }
# The suite's own working directory is part of its contract: NppSelfTest.cpp:1009 opens the
# shipped Resources/localization/english.xml through a path RELATIVE TO THE CWD and skips the
# 4 checks inside it when the open fails, so a launch from anywhere but the port root prints
# a green "ALL 195 checks passed" instead of 199. cd here, so this harness says the same
# thing wherever it was invoked from (qa/phase76/run.sh also pins the totals themselves).
cd "$PORT" || { say "cannot cd to $PORT"; exit 2; }
mkdir -p "$WORK" "$OUT/ref" "$OUT/port"

DOCK_BEFORE=$(dock_count)
say "Dock before: $DOCK_BEFORE of our tiles"
say "user's config.xml: $(md5 -q "$USERDIR_REAL/config.xml" 2>/dev/null)  session.xml: $(md5 -q "$USERDIR_REAL/session.xml" 2>/dev/null)"
snapshot_real_tree "$TREE_BEFORE"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"

for s in "${STEPS[@]}"; do
	case $s in
		tools)    step_tools ;;
		boot)     step_boot ;;
		fixture)  step_fixture ;;
		diff)     step_diff ;;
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

for i in $(seq 1 90); do
	[[ $(dock_count) == $DOCK_BEFORE ]] && break
	sleep 1
done
if [[ $(dock_count) == $DOCK_BEFORE ]]; then
	say "Dock: $(dock_count) of our tiles, exactly the $DOCK_BEFORE it started with ($(dock_total) in the Dock)"
else
	bad "the Dock holds $(dock_count) of our tiles where it started with $DOCK_BEFORE, and did not settle in 90 s — a run left a tile behind (a tile named $(product_tile), or a blank one a killed instance left)"
	say "    A tile is never taken back by killing the app that made it; the repair is"
	say "    'killall Dock'. See AGENTS.md hard constraint 8."
fi
no_instances "the run"

if [[ ${KEEP:-0} == 1 ]]; then
	say "KEEP=1 — leaving $WORK in place"
else
	rm -rf "$WORK"
fi

say ""
if [[ $fail -eq 0 ]]; then
	say "Phase 75 QA: all ${#STEPS[@]} step(s) passed, the user's tree, session and Dock are untouched"
else
	say "Phase 75 QA: $fail problem(s) — see above"
fi
exit $fail
