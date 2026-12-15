#!/bin/zsh
# Phase-88 QA harness — a plugin docks a panel, and the dock holds it.
#
# Phase 88 is the last of the port's own surfaces to be wired to a plugin: the six
# NPPM_DMM* messages the reference answers for a dockable panel. The mechanism
# itself has been in the tree since Phase 17 and this program's own panels have
# registered through it since, but a plugin could not ask for a panel, because the
# handle the four messages name a panel by — the HWND the plugin created — was a
# thing this port had no equivalent of. It has one now: the plugin's own NSView,
# adopted into the container the way DockingCont.cpp:136 re-parents the window
# (docs/PLATFORM_MAPPING.md row 33 records that choice and the one it was made
# over).
#
# A host cannot make that claim about itself. "The case returned TRUE" is equally
# true when nothing was docked, when the view was adopted but never laid out, when
# the caption still showed the text the plugin had replaced, or when a float moved
# the container's records and left the plugin's pixels behind — which is exactly
# what the first run of this harness found, and what the fix in
# -removeDockedWidget: is about. So the harness is a plugin, and the rows are its
# reading of the host plus the host's reading of the panel, in one timeline.
#
# The steps:
#
#   panel   build the plugin, dock two panels, read them back through every one of
#           the six messages, then let the host float the container, dock it again
#           and press the close button twice — once on the panel that allows the
#           close and once on the one that vetoes DMN_CLOSE. Then quit, read the
#           <PluginDlg> chapter config.xml was left with, and launch again asking
#           for a DIFFERENT default container: the panels that come back where they
#           were came back there because of the chapter
#
#   suite   the three suites, totals pinned. Phase 88 adds cases and fixes a
#           Phase-17 bug; neither may move a total
#
# Every launch is a sandbox: its own -settingsDir (which is also the plugin root
# the bundle is installed into), its own NPP_QA_INSTANCE_DIR, NPP_QA_NO_DOCK=1 and
# NPP_QA_SKIP_SELFTEST=1. The user's settings tree, session.xml and Dock are
# witnessed before and after, and a run that moves any of them is a failing run
# even if every row compared. Nothing here sends anything to the network, and
# nothing here touches the CrossOver reference: the only processes any step kills
# are ones whose executable path is this build tree's own.
#
# Usage:  ./run.sh              both steps, in the order above (~2 min)
#         ./run.sh panel        only the panel step
#         ./run.sh --list       the step names
#
# Env:    KEEP=1   leave /tmp/p88-qa in place (the sandbox, the reports, the logs)

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
OUT="$PORT/qa/phase88"
PROBE_SRC="$OUT/probe/NppDockProbePlugin.mm"
EXPECTED="$OUT/expected.txt"
EXPECTED_RESTORE="$OUT/expected-restore.txt"

WORK=/tmp/p88-qa
CFG=$WORK/cfg
INST=$WORK/inst
ROOT=$CFG/plugins
DOC_A=$WORK/a.txt
REPORT=$WORK/report.txt
REPORT2=$WORK/report2.txt

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p88-tree-before.txt
TREE_AFTER=/tmp/p88-tree-after.txt
SESSION_BEFORE=/tmp/p88-session-before.md5
SESSION_AFTER=/tmp/p88-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. It cannot reach the CrossOver reference — those processes
# are `winewrapper.exe`, `wineserver` and `Menu Helper`. See AGENTS.md.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

ALL_STEPS=(panel suite)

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

# build_probe — the plugin, built the way an author builds one: one translation
# unit, the published headers, and the package layout the loader looks for. It is
# Objective-C++ with -fobjc-arc and it links AppKit, and that is the point rather
# than an inconvenience: the seam this phase adds is an NSView, so a plugin that
# docks a panel here writes its view in Objective-C++ for the same reason it links
# AppKit. Nothing in the file includes a header from Sources/App — the published
# NppPluginDocking.h is the whole of the host interface it uses.
build_probe() {
	local out=$ROOT/NppDockProbePlugin.bundle
	mkdir -p "$out/Contents/MacOS" "$WORK/build"
	xcrun clang++ -std=c++17 -g -dynamiclib -Wall -fobjc-arc \
		-framework AppKit \
		-I "$PORT/NppCore/include" \
		-I "$PORT/Vendor/scintilla/include" \
		-I "$PORT/Vendor/lexilla/include" \
		-o "$out/Contents/MacOS/NppDockProbePlugin" "$PROBE_SRC" \
		|| { bad "the probe plugin did not compile"; return 1; }

	# The loader's questions, asked before the launch instead of after: it looks
	# each name up with dlsym and refuses a plugin that is missing one, and the
	# refusal is a modal alert that stops the boot — which a harness has no click
	# for. This is the gate the probe's `extern "C"` exists to satisfy.
	local missing="" sym
	for sym in isUnicode setInfo getName getFuncsArray beNotified messageProc; do
		nm -gU "$out/Contents/MacOS/NppDockProbePlugin" 2>/dev/null | grep -q "_$sym\$" \
			|| missing="$missing $sym"
	done
	[[ -n $missing ]] && { bad "the probe exports no$missing — the loader would refuse it"; return 1; }

	cat > "$out/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key><string>NppDockProbePlugin</string>
	<key>CFBundleIdentifier</key><string>org.textoryx.macos.qa.phase88probe</string>
	<key>CFBundleName</key><string>NppDockProbePlugin</string>
	<key>CFBundlePackageType</key><string>BNDL</string>
	<key>CFBundleShortVersionString</key><string>1.0</string>
</dict>
</plist>
PLIST
	rm -rf "$out/Contents/MacOS/NppDockProbePlugin.dSYM"
	say "    built: $out"
}

make_sandbox() {
	rm -rf "$WORK"
	mkdir -p "$CFG" "$INST" "$ROOT/Config"
	printf 'phase 88 dock probe\n' > "$DOC_A"
}

# launch <mode> <dock> <report> <instance-dir> <log> — one sandboxed instance of
# the same settings dir. The settings dir is deliberately shared between the two
# launches: the second one is about what the first one wrote into it.
launch() {
	local mode=$1 dock=$2 want=$3
	RUN_LOG=$WORK/$4
	REPORT_PATH=$5
	local instdir=$6
	rm -f "$REPORT_PATH" "$RUN_LOG"
	NPP_QA_PHASE88=$mode \
	NPP_QA_PHASE88_REPORT="$REPORT_PATH" \
	NPP_QA_PHASE88_DOCK=$dock \
	NPP_QA_NO_DOCK=1 NPP_QA_SKIP_SELFTEST=1 NPP_QA_INSTANCE_DIR="$instdir" \
		"$BIN" "-settingsDir=$CFG" "$DOC_A" < /dev/null > "$RUN_LOG" 2>&1 &
	LAUNCH_PID=$!
	# The plugin's rows land at NPPN_READY and the host seam's 2.5 s later, so the
	# row to wait for is the last one that launch writes.
	if ! wait_for_row "$want" 40; then
		return 1
	fi
	return 0
}

wait_for_row() {
	local want=$1 secs=$2 i
	for i in $(seq 1 $((secs * 2))); do
		kill -0 "$LAUNCH_PID" 2>/dev/null || return 1
		[[ -f $REPORT_PATH ]] && grep -q "^$want " "$REPORT_PATH" 2>/dev/null && return 0
		sleep 0.5
	done
	return 1
}

end_instance() {
	local what=$1
	# SIGTERM, and the patience for the will-terminate observers to run: the
	# DockingManager chapter is written from that exit, so a step that killed
	# straight to -9 would be comparing a config.xml that was never written.
	kill -TERM "$LAUNCH_PID" 2>/dev/null
	for i in $(seq 1 20); do
		kill -0 "$LAUNCH_PID" 2>/dev/null || break
		sleep 0.5
	done
	kill -9 "$LAUNCH_PID" 2>/dev/null
	wait "$LAUNCH_PID" 2>/dev/null
	no_instances "$what"
}

# compare_rows <expected> <got> <what> — row by row, so one wrong answer names
# itself instead of hiding in a diff.
compare_rows() {
	python3 - "$1" "$2" "$3" <<'PY'
import io, sys
want = [l.rstrip("\n") for l in io.open(sys.argv[1], encoding="utf-8") if l.strip() and not l.startswith("#")]
got = [l.rstrip("\n") for l in io.open(sys.argv[2], encoding="utf-8") if l.strip()]
what = sys.argv[3]

bad = 0
if len(want) != len(got):
    print("FAIL: the %s report has %d rows, the expected table has %d" % (what, len(got), len(want)))
    bad += 1

for i in range(max(len(want), len(got))):
    w = want[i] if i < len(want) else "<missing>"
    g = got[i] if i < len(got) else "<missing>"
    kw, _, vw = w.partition(" ")
    kg, _, vg = g.partition(" ")
    if kw != kg:
        print("FAIL: row %d: expected the key %s, the report wrote %s" % (i + 1, kw, kg))
        bad += 1
    elif vw == "ANY":
        continue
    elif vw != vg:
        print("FAIL: %s: expected %s, got %s" % (kw, vw, vg))
        bad += 1

if bad == 0:
    print("all %d rows match the reference's reading" % len(want))
sys.exit(bad)
PY
}

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

step_panel() {
	say "--- panel: a plugin docks two panels, and the dock holds them"
	make_sandbox
	build_probe || return

	[[ -x $ROOT/NppDockProbePlugin.bundle/Contents/MacOS/NppDockProbePlugin ]] \
		|| { bad "panel: the bundle did not land in $ROOT"; return; }

	# Launch 1: the drive. The last row is the host's, written after the plugin's
	# own section, so waiting for it waits for the whole timeline.
	if ! launch drive left veto-b-visible probe.log "$REPORT" "$INST"; then
		bad "panel: the drive never finished reporting — the plugin did not load, NPPN_READY never reached it, or the host seam never ran"
		grep -i "plugin\|p88" "$WORK/probe.log" 2>/dev/null | tail -8 | sed 's/^/        /' >&2
		end_instance "panel"
		return
	fi
	end_instance "panel"

	say "    the plugin and the host reported $(grep -c '' "$REPORT") rows together"
	compare_rows "$EXPECTED" "$REPORT" drive || bad "panel: the report does not match expected.txt (see above)"

	# The chapter the quit left behind. The plugin's panels are named by their own
	# bundle, not by NPP_INTERNAL_FUNCTION_STR (Docking.h:60-67 — pszModuleName is
	# the DLL, or here the .bundle, file name), and a closed panel keeps its row
	# with isVisible="no" rather than losing it.
	local cfg=$CFG/chapter.txt
	grep -o '<PluginDlg pluginName="NppDockProbePlugin[^>]*/>' "$CFG/config.xml" > "$cfg" 2>/dev/null
	local want_b='<PluginDlg pluginName="NppDockProbePlugin.bundle" id="48002" curr="0" prev="4" isVisible="yes" />'
	local want_a='<PluginDlg pluginName="NppDockProbePlugin.bundle" id="48001" curr="0" prev="4" isVisible="no" />'
	grep -qF "$want_b" "$cfg" \
		|| bad "panel: no <PluginDlg> row for the visible panel — expected $want_b, got $(tr '\n' ' ' < "$cfg")"
	grep -qF "$want_a" "$cfg" \
		|| bad "panel: no <PluginDlg> row for the closed panel — expected $want_a, got $(tr '\n' ' ' < "$cfg")"
	# No internal row may claim the plugin's name, and the plugin's rows must not
	# have been written under the internal name either.
	grep -q 'pluginName="Notepad++::InternalFunction" id="4800' "$cfg" \
		&& bad "panel: a probe panel was persisted as an internal function"
	say "    config.xml kept: $(wc -l < "$cfg" | tr -d ' ') <PluginDlg> row(s) for the probe"

	# Launch 2: the same settings dir, a different default container asked for, and
	# no drive — the report is only what the host can see of the restored panels.
	mkdir -p "$WORK/inst2"
	if ! launch restore right at-b-view-sized restore.log "$REPORT2" "$WORK/inst2"; then
		bad "panel: the restore launch never reported"
		grep -i "p88" "$WORK/restore.log" 2>/dev/null | tail -6 | sed 's/^/        /' >&2
		return
	fi
	end_instance "panel restore"

	say "    the restore launch reported $(grep -c '' "$REPORT2") rows"
	compare_rows "$EXPECTED_RESTORE" "$REPORT2" restore || bad "panel: the restore report does not match expected-restore.txt (see above)"

	say "    sandbox plugin root: $(cd "$ROOT" && ls -d *.bundle 2>/dev/null | tr '\n' ' ')"
	[[ $(find "$USERDIR_REAL/plugins" -name "NppDockProbePlugin.bundle" 2>/dev/null | wc -l | tr -d ' ') == 0 ]] \
		|| bad "panel: NppDockProbePlugin.bundle appeared in the USER's plugin root"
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

	# Pinned. Phase 88 adds six dispatcher cases, a plugin-facing record and one
	# Phase-17 fix, and touches no check: a total that moved would mean the phase
	# grew the suite while it was at it.
	local got_n
	# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
	# they belong to the baseline rather than to a corpus, and every harness here took
	# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
	local -a want=(199 159 3460)
	for i in 1 2 3; do
		got_n=$(grep "self-test:" "$log" | sed -n "${i}p" | sed -nE 's/.*ALL ([0-9]+) checks.*/\1/p')
		[[ $got_n == ${want[$i]} ]] \
			|| bad "suite: suite $i reported '$got_n', expected ${want[$i]} — Phase 88 must not move the totals"
	done
	say "    totals pinned: 199 / 159 / 3460"
	no_instances "suite"
}

# ---------------------------------------------------------------------------
# preflight
# ---------------------------------------------------------------------------

[[ -x "$BIN" ]] || { say "no built app at $BIN"; exit 2; }
[[ -f "$PROBE_SRC" ]] || { say "no probe plugin at $PROBE_SRC"; exit 2; }
[[ -f "$EXPECTED" ]] || { say "no expected table at $EXPECTED"; exit 2; }
[[ -f "$EXPECTED_RESTORE" ]] || { say "no expected table at $EXPECTED_RESTORE"; exit 2; }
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
		panel)    step_panel ;;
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
	say "Phase 88 QA: all ${#STEPS[@]} step(s) passed, the user's tree, session and Dock are untouched"
else
	say "Phase 88 QA: $fail problem(s) — see above"
fi
exit $fail
