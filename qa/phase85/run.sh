#!/bin/zsh
# Phase-85 QA harness — the DockingManager chapter of config.xml.
#
# What is being held here is a file-format claim and a rebuild claim: that the
# layout on screen at exit is written to config.xml in the reference's shape, and
# that the next launch builds the same layout out of the file with no seam, no
# mouse and no screenshot in sight. Neither is visible in a picture — the panels
# are the same panels either way — so this harness reads the file and the port's
# own report of the layout, and compares them. The shutter stays in its box.
#
# The port reports three views of the layout (NPP_QA_PHASE85, see
# qa/phase85/README.md): `live` (the containers as they stand), `loaded` (what
# config.xml left in DockingManagerData — the reader's output, clamps and
# off-screen resets included) and `collected` (what the collector will write).
# `loaded` has to be printed before the collector runs, because the collector
# overwrites the struct it reads; that ordering is what makes the clamp and the
# reset checkable at all, since the file can say 99999 while the screen is 1728
# wide and only the reader's view says what became of it.
#
#   roundtrip  build a layout → quit → the chapter says exactly that → relaunch
#              with no seam → the same layout again, from the file alone
#   clamp      leftWidth/topHeight 99999 and rightWidth 5 → screen-18, screen-18
#              and 18. The TOP height is clamped against the WIDTH: the reference
#              hands one axis of nppSize to all four calls (Parameters.cpp:
#              7412-7427), so the port must too or the two programs disagree
#              about one and the same file
#   offscreen  a float rect at 9000,9000 — a monitor that is not plugged in —
#              → x=0 y=0 width=108 height=118, the reader's adjusted defaults
#   nosession  -nosession leaves the chapter byte-identical (the reference copies
#              the old node into the tree it rebuilds, :7639-7666 + :8300-8304;
#              the port never rebuilds the tree, so it leaves it alone) and opens
#              nothing; one keep-state flag brings exactly its panel back
#   hidden     an isVisible="no" row stays closed and is carried forward, so the
#              panel keeps the container it came from for whenever it is next
#              opened
#   suite      the three suites, totals pinned — the panels' module name changed
#              in this phase (it is the chapter's identity), and a total that
#              moved would say so
#
# Every launch is a sandbox: its own -settingsDir and NPP_QA_INSTANCE_DIR,
# NPP_QA_NO_DOCK=1, and no -nosession except where the step is about it. Each one
# ends with SIGTERM, which is what runs the exit collector — the phase's whole
# write path hangs off that exit, so a step that killed -9 would prove nothing.
# The user's settings tree, session.xml and Dock are witnessed before and after,
# and a run that moves any of them is a failing run even if every check passed.
#
# Nothing here prints to the user's screen, and nothing here touches the network.
#
# Usage:  ./run.sh                    every step, in the order above (~2.5 min)
#         ./run.sh roundtrip suite    only these steps
#         ./run.sh --list             the step names
#
# Env:    KEEP=1   leave /tmp/p85-qa in place (the sandboxes, logs, config files)

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
CHAPTER="$PORT/qa/phase85/chapter.py"

OUT="$PORT/qa/phase85"
WORK=/tmp/p85-qa

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p85-tree-before.txt
TREE_AFTER=/tmp/p85-tree-after.txt
SESSION_BEFORE=/tmp/p85-session-before.md5
SESSION_AFTER=/tmp/p85-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. It cannot reach the CrossOver reference — those processes
# are `winewrapper.exe`, `wineserver` and `Menu Helper`. See AGENTS.md hard
# constraint 6.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

ALL_STEPS=(roundtrip clamp offscreen nosession hidden suite)

# The reference's constants, restated so a check cannot follow the port's own
# numbers: HIGH_CAPTION is 18 (DockingCont.h:43) and is DockingManagerData's
# _minDockedPanelVisibility (Parameters.h:302-330), _minFloatingPanelSize is
# {6*18, 18}, and FWI_PANEL_WH_DEFAULT is 100 — hence the reset rect's 108 and
# 118 (= 18 + 100, Parameters.cpp:7449-7450).
MIN_PANEL=18
FLOAT_W=$((6 * MIN_PANEL))
FLOAT_H=$((MIN_PANEL + 100))

# The Document Map's command id — IDM_VIEW + 80 (menuCmdID.h:359), which is the
# dlgID the panel reports (Notepad_plus.cpp:7953) and the chapter stores as
# <PluginDlg id="">.
ID_DOCMAP=44080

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

# no_instances <what> — hard constraint 6, after every step.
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

# launch <name> <cfgdir> <mode> [extra npp args] — one sandboxed instance, ended
# with SIGTERM so the exit collector and the chapter writer run. Sets RUN_LOG and
# RUN_CFG (globals: a caller that ran this in a command substitution would lose
# its own failures with the subshell that raised them).
launch() {
	local name=$1 cfg=$2 mode=$3; shift 3
	RUN_LOG=$WORK/$name.log RUN_CFG=$cfg
	local inst=$WORK/inst-$name
	mkdir -p "$cfg" "$inst"
	rm -f "$RUN_LOG"
	NPP_QA_PHASE85=$mode NPP_QA_NO_DOCK=1 NPP_QA_INSTANCE_DIR="$inst" \
		"$BIN" "-settingsDir=$cfg" "$@" < /dev/null > "$RUN_LOG" 2>&1 &
	local pid=$! i
	for i in $(seq 1 60); do
		kill -0 "$pid" 2>/dev/null || break
		grep -q 'p85: collected reported' "$RUN_LOG" 2>/dev/null && break
		sleep 1
	done
	grep -q 'p85: collected reported' "$RUN_LOG" 2>/dev/null \
		|| bad "launch/$name: the seam never reported — nothing was collected or written"
	kill -TERM "$pid" 2>/dev/null
	# The chapter is written inside the will-terminate notification, so the file is
	# only complete once the process is really gone.
	for i in $(seq 1 20); do
		kill -0 "$pid" 2>/dev/null || break
		sleep 1
	done
	kill -9 "$pid" 2>/dev/null
	wait "$pid" 2>/dev/null
	no_instances "launch/$name"
}

# report_lines <kind> — the seam's lines for one view, prefix stripped, the
# trailing count dropped, so the result is directly comparable with
# `chapter.py parse` of the file.
report_lines() {
	grep -o "p85: $1 .*" "$RUN_LOG" | sed "s/^p85: $1 //" | grep -v '^reported '
}

# file_lines <cfgdir> — the chapter as the file states it, in the same shape.
file_lines() { python3 "$CHAPTER" parse "$1/config.xml"; }

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

step_roundtrip() {
	say "--- roundtrip: build a layout, quit, relaunch, same layout"
	local cfg=$WORK/rt-cfg
	rm -rf "$cfg"
	launch rt-build "$cfg" build
	[[ -s $RUN_LOG ]] || { bad "roundtrip: no log"; return; }

	# 1. the seam's own intent reached the collector.
	local got
	got=$(grep -o 'p85: collected sizes .*' "$RUN_LOG" | tail -1)
	say "    $got"
	[[ $got == "p85: collected sizes left 260 right 240 top 160 bottom 140" ]] \
		|| bad "roundtrip: the collector did not measure the sizes the layout was built with"
	got=$(grep -o 'p85: live cont 3 float 0 tabs 2 active 1' "$RUN_LOG" | tail -1)
	[[ -n $got ]] || bad "roundtrip: the BOTTOM container is not the two-tab, second-tab-showing container the seam built"
	grep -o 'p85: live .*' "$RUN_LOG" | sed 's/^/      /'

	# 2. the file says exactly what the collector said.
	local want have
	want=$(report_lines collected)
	have=$(file_lines "$cfg")
	if [[ $want != $have ]]; then
		bad "roundtrip: config.xml does not say what the collector reported"
		diff <(print -r -- "$want") <(print -r -- "$have") | sed 's/^/    /' >&2
	fi
	say "    config.xml: $(file_lines "$cfg" | wc -l | tr -d ' ') line(s) — sizes, $(grep -c 'p85: collected panel' "$RUN_LOG") panel rows, $(grep -c 'p85: collected float' "$RUN_LOG") float rect, $(grep -c 'p85: collected activetabs' "$RUN_LOG") active tabs"
	# The reference's element order is the writer's: the chapter's own shape is
	# part of what another program has to be able to read.
	grep -q '<GUIConfig name="DockingManager" leftWidth="260" rightWidth="240" topHeight="160" bottomHeight="140">' "$cfg/config.xml" \
		|| bad "roundtrip: the chapter's own attributes are not the reference's four, in the reference's order"
	grep -q '<FloatingWindow' "$cfg/config.xml" || bad "roundtrip: no <FloatingWindow> row for the floating container"
	grep -q '<PluginDlg pluginName="Notepad++::InternalFunction"' "$cfg/config.xml" \
		|| bad "roundtrip: no <PluginDlg> row — internal panels are not named by NPP_INTERNAL_FUNCTION_STR"
	grep -q '<ActiveTabs cont="3" activeTab="1" />' "$cfg/config.xml" \
		|| bad "roundtrip: <ActiveTabs> does not record which tab of the two was showing"
	cp "$cfg/config.xml" "$WORK/rt-chapter.xml"

	# 3. relaunch with NO seam: the file alone has to build the layout.
	launch rt-report "$cfg" report
	want=$(python3 "$CHAPTER" parse "$WORK/rt-chapter.xml")
	have=$(report_lines loaded)
	if [[ $want != $have ]]; then
		bad "roundtrip: the reader did not load the chapter as the file states it"
		diff <(print -r -- "$want") <(print -r -- "$have") | sed 's/^/    /' >&2
	fi
	want=$(grep -o 'p85: collected .*' "$WORK/rt-build.log" | sed 's/^p85: collected //' | grep -v '^reported ')
	have=$(report_lines collected)
	if [[ $want != $have ]]; then
		bad "roundtrip: the rebuilt layout differs from the layout that was saved"
		diff <(print -r -- "$want") <(print -r -- "$have") | sed 's/^/    /' >&2
	else
		say "    relaid out from config.xml: identical to the layout that was saved"
	fi
	got=$(grep -o 'p85: live cont 3 float 0 tabs 2 active 1' "$RUN_LOG" | tail -1)
	[[ -n $got ]] || bad "roundtrip: after the relaunch the BOTTOM container is not two tabs with the second showing"
	got=$(grep -o 'p85: live cont 4 float 1 tabs 1 active 0' "$RUN_LOG" | tail -1)
	[[ -n $got ]] || bad "roundtrip: after the relaunch the floating panel did not get its own container back"
	grep -o 'p85: live .*' "$RUN_LOG" | sed 's/^/      /'
}

step_clamp() {
	say "--- clamp: an out-of-range chapter, and the reference's width-for-heights quirk"
	local cfg=$WORK/clamp-cfg
	rm -rf "$cfg"; mkdir -p "$cfg"
	launch clamp-build "$cfg" build
	python3 "$CHAPTER" set-docking "$cfg/config.xml" leftWidth=99999 rightWidth=5 topHeight=99999 bottomHeight=200 \
		|| { bad "clamp: could not edit the chapter"; return; }
	launch clamp-report "$cfg" report

	local screen want got
	screen=$(grep -o 'p85: screen [0-9]* [0-9]*' "$RUN_LOG" | tail -1 | awk '{print $3}')
	[[ -n $screen ]] || { bad "clamp: the port never reported the primary screen"; return; }
	want=$((screen - MIN_PANEL))
	got=$(grep -o 'p85: loaded sizes .*' "$RUN_LOG" | tail -1)
	say "    screen width $screen, floor $MIN_PANEL"
	say "    $got"
	[[ $got == "p85: loaded sizes left $want right $MIN_PANEL top $want bottom 200" ]] \
		|| bad "clamp: expected left/top $want (screen minus the floor), right $MIN_PANEL, bottom 200 untouched"
	# The point of the two heights agreeing with the WIDTH: the reference's lambda
	# takes one axis and is called four times (Parameters.cpp:7412-7427), so a
	# 99999 height is bounded by the width. A "corrected" port would print
	# left 1710 top 1099 here, and would then read the Windows program's own
	# chapter differently from the way the Windows program does.
	say "    left and top both clamp against the width ($want): the reference's quirk, kept"
	[[ $got == *"top $want "* ]] || bad "clamp: topHeight was not clamped against the width"
}

step_offscreen() {
	say "--- offscreen: a float rect on a monitor that is not there"
	local cfg=$WORK/off-cfg
	rm -rf "$cfg"; mkdir -p "$cfg"
	launch off-build "$cfg" build
	python3 "$CHAPTER" set-float "$cfg/config.xml" x=9000 y=9000 width=9400 height=9400 \
		|| { bad "offscreen: could not edit the chapter"; return; }
	launch off-report "$cfg" report

	local got
	got=$(grep -o 'p85: loaded float .*' "$RUN_LOG" | tail -1)
	say "    $got"
	# Parameters.cpp:7444-7453 — a rect that intersects no monitor's work area is
	# reset to x=0 y=0 (so the panel lands on the primary monitor) and the
	# adjusted minimum size, not restored where no pixel can reach it.
	[[ $got == "p85: loaded float cont 4 x 0 y 0 width $FLOAT_W height $FLOAT_H" ]] \
		|| bad "offscreen: the off-screen rect was not reset to 0,0 ${FLOAT_W}x${FLOAT_H}"
	# And the same chapter still carries the panels: the reset is of the rect, not
	# of the container's existence.
	got=$(grep -o 'p85: live cont 4 float 1 tabs 1 active 0' "$RUN_LOG" | tail -1)
	[[ -n $got ]] || bad "offscreen: the panel whose rect was reset did not come back at all"
}

step_nosession() {
	say "--- nosession: the chapter is carried, the panels are not — until a flag says so"
	local cfg=$WORK/ns-cfg
	rm -rf "$cfg"; mkdir -p "$cfg"
	launch ns-build "$cfg" build
	python3 "$CHAPTER" raw "$cfg/config.xml" > "$WORK/ns-chapter-before.txt" \
		|| { bad "nosession: no chapter to witness"; return; }

	launch ns-plain "$cfg" report -nosession
	python3 "$CHAPTER" raw "$cfg/config.xml" > "$WORK/ns-chapter-after.txt"
	if diff -u "$WORK/ns-chapter-before.txt" "$WORK/ns-chapter-after.txt" > /dev/null; then
		say "    the chapter is byte-identical across a -nosession run ($(wc -c < "$WORK/ns-chapter-after.txt" | tr -d ' ') bytes)"
	else
		bad "nosession: -nosession rewrote the chapter — the panels it describes were never launched this session, so the live (empty) state would erase the user's layout"
		diff -u "$WORK/ns-chapter-before.txt" "$WORK/ns-chapter-after.txt" | sed 's/^/    /' >&2
	fi
	# Not one panel is open: every keep-state flag is "no", so Notepad_plus.cpp:
	# 904-925 says show nothing, and the reference's replay runs none of the ids.
	local n
	n=$(grep -o 'p85: live .* tabs [1-9][0-9]*' "$RUN_LOG" | wc -l | tr -d ' ')
	[[ $n == 0 ]] || bad "nosession: $n container(s) still hold panels with every keep-state flag off"
	say "    panels open with every flag off: $n"

	# One flag on, exactly its panel back. documentList is the Document List's
	# (Parameters.cpp:6958), and the Document List is the row that was floating.
	python3 "$CHAPTER" set-multiinst "$cfg/config.xml" documentList=yes \
		|| { bad "nosession: no multiInst chapter to edit"; return; }
	launch ns-keep "$cfg" report -nosession
	n=$(grep -o 'p85: live .* tabs [1-9][0-9]*' "$RUN_LOG" | wc -l | tr -d ' ')
	[[ $n == 1 ]] || bad "nosession: documentList=yes restored $n container(s), expected exactly 1"
	got=$(grep -o 'p85: live cont 4 float 1 tabs 1 active 0' "$RUN_LOG" | tail -1)
	[[ -n $got ]] || bad "nosession: the panel that came back is not the Document List in its float container"
	say "    with documentList=yes: $(grep -o 'p85: live .* tabs [1-9][0-9]*' "$RUN_LOG" | tail -1)"
	grep -o 'p85: live .*' "$RUN_LOG" | sed 's/^/      /'
}

step_hidden() {
	say "--- hidden: an isVisible=\"no\" row stays closed and is carried forward"
	local cfg=$WORK/hid-cfg
	rm -rf "$cfg"; mkdir -p "$cfg"
	launch hid-build "$cfg" build
	python3 "$CHAPTER" set-panel "$cfg/config.xml" $ID_DOCMAP isVisible=no \
		|| { bad "hidden: no Document Map row to hide"; return; }
	launch hid-report "$cfg" report

	# The panel is not opened ...
	local got
	got=$(grep -o 'p85: live cont 3 float 0 tabs 1 active 0' "$RUN_LOG" | tail -1)
	[[ -n $got ]] || bad "hidden: the BOTTOM container holds something other than the one panel that was visible=yes"
	say "    $got"
	# ... and its row survives the collector, container and all, so the next time
	# the user opens the Document Map it lands where it was, not in its factory
	# container. This is the "add the missing information" pass
	# (Notepad_plus.cpp:1121-1164): a closed panel has no live widget to describe
	# itself, so without it the chapter would simply forget the panels the user
	# closed.
	got=$(grep -o 'p85: collected panel .* id 44080 .*' "$RUN_LOG" | tail -1)
	say "    $got"
	[[ $got == "p85: collected panel Notepad++::InternalFunction id $ID_DOCMAP curr 3 prev -1 visible 0" ]] \
		|| bad "hidden: the closed panel's row was not carried forward with its container"
	grep -q "<PluginDlg pluginName=\"Notepad++::InternalFunction\" id=\"$ID_DOCMAP\" curr=\"3\" prev=\"-1\" isVisible=\"no\" />" "$cfg/config.xml" \
		|| bad "hidden: config.xml lost the closed panel's row"
	# A carried-forward row goes after the live ones — the reference builds
	# vPluginDockInfo live-first (:1081-1119) and appends the missing ones (:1159).
	local order
	order=$(file_lines "$cfg" | grep -n 'panel ' | tail -1)
	[[ $order == *":panel Notepad++::InternalFunction id $ID_DOCMAP "* ]] \
		|| bad "hidden: the carried-forward row is not last, as the reference's collector appends it"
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

	# Pinned. Phase 85 changed the internal panels' pszModuleName to the string
	# the reference actually uses (it is the chapter's identity), and the docking
	# suite checks that field twice — same count, same totals, different value.
	local got_n
	# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
	# they belong to the baseline rather than to a corpus, and every harness here took
	# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
	local -a want=(199 159 3460)
	for i in 1 2 3; do
		got_n=$(grep "self-test:" "$log" | sed -n "${i}p" | sed -nE 's/.*ALL ([0-9]+) checks.*/\1/p')
		[[ $got_n == ${want[$i]} ]] \
			|| bad "suite: suite $i reported '$got_n', expected ${want[$i]} — Phase 85 must not move the totals"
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
[[ -f $CHAPTER ]] || { say "no $CHAPTER"; exit 2; }
# The suite's cwd is part of its contract (NppSelfTest.cpp opens Resources/
# localization/english.xml through a path relative to the cwd).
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
		roundtrip)  step_roundtrip ;;
		clamp)      step_clamp ;;
		offscreen)  step_offscreen ;;
		nosession)  step_nosession ;;
		hidden)     step_hidden ;;
		suite)      step_suite ;;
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
	say "Phase 85 QA: all ${#STEPS[@]} step(s) passed, the user's tree, session and Dock are untouched"
else
	say "Phase 85 QA: $fail problem(s) — see above"
fi
exit $fail
