#!/bin/zsh
# Phase-86 QA harness — the plugin messages nobody answered, proven from a plugin.
#
# What is being held here is a surface: 48 NPPM_* messages that the port's switch
# now answers, and the claim about each one is what the REFERENCE's body does, not
# merely that a number came back. No log written by the host about itself can show
# that, because "answered the reference's failure value for the wrong reason" and
# "answered correctly" are the same line in such a log. So this harness loads a
# real plugin bundle through the real loader and asks it to call every message in
# the phase against a real host, then compares the 199 rows it writes with
# expected.txt — that reading of the reference, one row per question.
#
# The rows are not all successes. Several exist to pin a disagreement the port
# keeps because the Windows program has it: HIDETOOLBAR and HIDESTATUSBAR answer
# with the opposite sign to HIDEMENU and HIDETABBAR (all four answer "the state as
# it was", but two measure visibility and two hidden-ness);
# NPPM_SETLINENUMBERWIDTHMODE flips the line-number margin's width on every
# accepted call, because the internal message it sends TOGGLES the margin; and
# NPPM_GETTABCOLORID answers -1 for a view index that is neither view, because the
# reference's fallback is the active view. A port that "fixed" any of these would
# disagree with the Windows program about the same call, so the row is the
# prevention. Two other rows pin the opposite: a place where the port's first
# draft read the reference wrong and the reference turned out to say no. A null
# NPPM_GETDARKMODECOLORS struct answers FALSE (the case ends in that return, after
# the `if (currentColors != NULL)` brace — NppBigSwitch.cpp:3801), and a 7-bit
# ASCII file's buffer is NOT uni7Bit, because the loader resolves that to
# uniUTF8_NoBOM (Buffer.cpp:1165-1174). Both rows were written off the port's own
# behaviour first, and both were wrong.
#
# Two rows are the relay's, and only a plugin can see them: NPPM_RELOADFILE is the
# one published message the reference both answers and relays (it sets `result`
# and `break`s), so the probe counts its own messageProc hits — and counts zero
# for NPPM_ISTABBARHIDDEN, which the host answers and therefore never relays.
#
# The steps:
#
#   probe   build the plugin, install it in the sandbox, launch two documents,
#           let the plugin ask everything, compare all 199 rows
#   menu    NPPM_TRIGGERTABBARCONTEXTMENU is modal on both programs: the row that
#           proves it is that the call never returns, so the harness ends the
#           process while the menu is up and fails if TABMENU_RETURNED appears.
#           This step is the one thing here that draws on the user's screen: the
#           tab popup, at the pointer, for the two seconds the step needs
#
#   suite   the three suites, totals pinned — this phase moved the NPPN_READY
#           notification in the boot, and the suite is what says nothing else moved
#
# Every launch is a sandbox: its own -settingsDir (which is also the plugin root
# the bundle is installed into), its own NPP_QA_INSTANCE_DIR, NPP_QA_NO_DOCK=1 and
# NPP_QA_SKIP_SELFTEST=1. The user's settings tree, session.xml and Dock are
# witnessed before and after, and a run that moves any of them is a failing run
# even if every row compared. Nothing here sends anything to the network, and
# nothing here touches the CrossOver reference: the only processes any step kills
# are ones whose executable path is this build tree's own.
#
# Usage:  ./run.sh              every step, in the order above (~1.5 min)
#         ./run.sh probe suite  only these steps
#         ./run.sh --list       the step names
#
# Env:    KEEP=1   leave /tmp/p86-qa in place (the sandbox, the report, the logs)

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
OUT="$PORT/qa/phase86"
PROBE_SRC="$OUT/probe/NppProbePlugin.cpp"
EXPECTED="$OUT/expected.txt"

WORK=/tmp/p86-qa
CFG=$WORK/cfg
INST=$WORK/inst
ROOT=$CFG/plugins
DOC_A=$WORK/a.txt
DOC_B=$WORK/b.txt
MISSING=$WORK/missing.txt
REPORT=$WORK/report.txt

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p86-tree-before.txt
TREE_AFTER=/tmp/p86-tree-after.txt
SESSION_BEFORE=/tmp/p86-session-before.md5
SESSION_AFTER=/tmp/p86-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. It cannot reach the CrossOver reference — those processes
# are `winewrapper.exe`, `wineserver` and `Menu Helper`. See AGENTS.md.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

ALL_STEPS=(probe menu suite)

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

# build_probe — the bundle, built the way an author builds one: one translation
# unit, the four published headers, and the package layout the loader looks for
# (<Name>.bundle/Contents/MacOS/<Name>). There is no Xcode target for the probe on
# purpose: it is a QA artifact, and a target would put it in the shipped project
# file and the artifact manifest for something no user ever installs.
build_probe() {
	local out=$ROOT/NppProbePlugin.bundle
	mkdir -p "$out/Contents/MacOS" "$WORK/build"
	xcrun clang++ -std=c++17 -g -dynamiclib -Wall -fblocks \
		-I "$PORT/NppCore/include" \
		-I "$PORT/Vendor/scintilla/include" \
		-I "$PORT/Vendor/lexilla/include" \
		-o "$out/Contents/MacOS/NppProbePlugin" "$PROBE_SRC" \
		|| { bad "the probe plugin did not compile"; return 1; }

	# The version string is the only part of Info.plist the loader reads
	# (NppPluginsManager.cpp:25-70 — the DLL file version's Tier-3 counterpart).
	cat > "$out/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key><string>NppProbePlugin</string>
	<key>CFBundleIdentifier</key><string>org.textoryx.macos.qa.phase86probe</string>
	<key>CFBundleName</key><string>NppProbePlugin</string>
	<key>CFBundlePackageType</key><string>BNDL</string>
	<key>CFBundleShortVersionString</key><string>1.0</string>
</dict>
</plist>
PLIST
	rm -rf "$out/Contents/MacOS/NppProbePlugin.dSYM"
	say "    built: $out"
}

# make_sandbox — a fresh settings dir, and two documents: A holds B's path on its
# first line, which is the fixture NPPM_GETFILENAMEATCURSOR reads, and both are
# 7-bit ASCII, which is what the two encoder rows turn on.
make_sandbox() {
	rm -rf "$WORK"
	mkdir -p "$CFG" "$INST" "$ROOT/Config"
	printf '%s\n' "$DOC_B" > "$DOC_A"
	printf 'second document\n' > "$DOC_B"
	[[ ! -e $MISSING ]] || bad "make_sandbox: $MISSING must not exist"
}

# launch <name> <mode> — one sandboxed instance with the two documents. Sets
# RUN_LOG. Waits for the probe's own line, then ends the instance.
launch() {
	local name=$1 mode=$2
	RUN_LOG=$WORK/$name.log
	rm -f "$RUN_LOG" "$REPORT"
	NPP_QA_PHASE86_REPORT="$REPORT" NPP_QA_PHASE86_MODE=$mode \
	NPP_QA_PHASE86_CFG="$CFG" NPP_QA_PHASE86_A="$DOC_A" NPP_QA_PHASE86_B="$DOC_B" \
	NPP_QA_PHASE86_MISSING="$MISSING" \
	NPP_QA_NO_DOCK=1 NPP_QA_SKIP_SELFTEST=1 NPP_QA_INSTANCE_DIR="$INST" \
		"$BIN" "-settingsDir=$CFG" "$DOC_A" "$DOC_B" < /dev/null > "$RUN_LOG" 2>&1 &
	LAUNCH_PID=$!
}
# wait_for <pattern> <seconds> <what>
wait_for() {
	local want=$1 secs=$2 what=$3 i
	for i in $(seq 1 $((secs * 2))); do
		kill -0 "$LAUNCH_PID" 2>/dev/null || return 1
		grep -q "$want" "$RUN_LOG" 2>/dev/null && return 0
		sleep 0.5
	done
	return 1
}

end_instance() {
	local what=$1
	kill -TERM "$LAUNCH_PID" 2>/dev/null
	for i in $(seq 1 12); do
		kill -0 "$LAUNCH_PID" 2>/dev/null || break
		sleep 0.5
	done
	kill -9 "$LAUNCH_PID" 2>/dev/null
	wait "$LAUNCH_PID" 2>/dev/null
	no_instances "$what"
}

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

step_probe() {
	say "--- probe: every message, asked by a plugin, compared row by row"
	make_sandbox
	build_probe || return

	# The loader's own reason for refusing a package is worth seeing in the log if
	# it ever happens, so the plugin's presence is checked before the launch.
	[[ -x $ROOT/NppProbePlugin.bundle/Contents/MacOS/NppProbePlugin ]] \
		|| { bad "probe: the bundle did not land in $ROOT"; return; }

	launch probe probe
	if ! wait_for "p86-qa: probe reported" 30 "the probe report"; then
		bad "probe: the plugin never reported — it did not load, or NPPN_READY never reached it"
		grep -i "plugin" "$RUN_LOG" | tail -8 | sed 's/^/        /' >&2
		end_instance "probe"
		return
	fi
	end_instance "probe"

	local rows=$(grep -c "" "$REPORT" 2>/dev/null)
	say "    the plugin reported $rows rows against $(( $(grep -c '^[A-Z]' "$EXPECTED") )) expected"

	# Row by row, so one wrong answer names itself instead of hiding in a diff of
	# 199 lines. ANY is allowed for the one row whose value follows the user's
	# appearance rather than the program's state.
	python3 - "$EXPECTED" "$REPORT" <<'PY'
import io, sys
want = [l.rstrip("\n") for l in io.open(sys.argv[1], encoding="utf-8") if l.strip() and not l.startswith("#")]
got = [l.rstrip("\n") for l in io.open(sys.argv[2], encoding="utf-8") if l.strip()]

bad = 0
if len(want) != len(got):
    print("FAIL: the probe wrote %d rows, the expected table has %d" % (len(got), len(want)))
    bad += 1

for i in range(max(len(want), len(got))):
    w = want[i] if i < len(want) else "<missing>"
    g = got[i] if i < len(got) else "<missing>"
    kw, _, vw = w.partition(" ")
    kg, _, vg = g.partition(" ")
    if kw != kg:
        print("FAIL: row %d: expected the key %s, the probe wrote %s" % (i + 1, kw, kg))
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
	[[ $? == 0 ]] || { bad "probe: the report does not match expected.txt (see above)"; }

	# The plugin's own presence must not have leaked into the user's tree, and the
	# sandbox's plugin list is the proof of where it went.
	say "    sandbox plugin root: $(cd "$ROOT" && ls -d *.bundle 2>/dev/null | tr '\n' ' ')"
	[[ $(find "$USERDIR_REAL/plugins" -name "NppProbePlugin.bundle" 2>/dev/null | wc -l | tr -d ' ') == 0 ]] \
		|| bad "probe: NppProbePlugin.bundle appeared in the USER's plugin root"
}

step_menu() {
	say "--- menu: NPPM_TRIGGERTABBARCONTEXTMENU blocks, as it does on Windows"
	# The sandbox and the bundle from the probe step are reused when they are still
	# there; a standalone `./run.sh menu` rebuilds them.
	[[ -x $ROOT/NppProbePlugin.bundle/Contents/MacOS/NppProbePlugin ]] || { make_sandbox; build_probe; }

	launch menu menu
	if ! wait_for "p86-qa: about-to-trigger-tab-menu" 40 "the tab-menu trigger"; then
		bad "menu: the probe never reached the tab-menu call"
		end_instance "menu"
		return
	fi

	# The menu is up and the plugin's call has not come back. Two witnesses, and
	# the second is the strong one:
	#
	#   * the report never gains the row the probe writes AFTER the call, which
	#     is what a host that answered immediately would do;
	#   * a one-second sample of the process shows the main thread INSIDE the
	#     popup controller's tracking loop — the port's answer to Windows'
	#     TrackPopupMenu message loop. A missing row alone could also mean the
	#     plugin died; this says where the process actually is.
	sleep 2
	local stack=$WORK/menu-stack.txt
	sample "$LAUNCH_PID" 1 -f "$stack" > /dev/null 2>&1
	local in_loop=$(grep -c "NppMenuPopupController _runLoop\|-\[NppMenuPopupController _runLoop\]" "$stack" 2>/dev/null)

	grep -q "TABMENU_RETURNED" "$REPORT" 2>/dev/null \
		&& bad "menu: NPPM_TRIGGERTABBARCONTEXTMENU answered while its menu was up — the popup is not modal"
	grep -q "TABMENU_ABOUT_TO_TRIGGER" "$REPORT" 2>/dev/null \
		|| bad "menu: the report never recorded the call at all"
	[[ ${in_loop:-0} -gt 0 ]] \
		&& say "    the main thread is in the popup tracking loop (sample: $in_loop hit(s))" \
		|| bad "menu: the sample found no popup tracking loop — the call is blocked somewhere else, and the missing row proves nothing
        its main thread: $(grep -m1 -A 6 "Thread.*Main Thread\|Thread 0" "$stack" 2>/dev/null | tail -5 | tr '\n' ' ')"

	# SIGKILL, not SIGTERM: a menu tracking loop is the one place a Win32 program
	# ignores a polite ask, and the reference's own menu loop behaves the same way.
	kill -9 "$LAUNCH_PID" 2>/dev/null
	wait "$LAUNCH_PID" 2>/dev/null
	no_instances "menu"
}

step_suite() {
	say "--- suite: the three suites, unchanged totals"
	local log=$WORK/suite.log cfg=$WORK/cfg-suite inst=$WORK/inst-suite
	rm -rf "$cfg" "$inst"; mkdir -p "$cfg" "$inst"
	rm -f "$log"
	# The cwd is part of the suite's contract — see qa/phase92's step_suite: the four
	# english.xml checks are skipped when the relative open fails, so a suite run
	# elsewhere reports 195.
	( cd "$PORT" && exec env PWD="$PORT" NPP_QA_SELFTEST=1 NPP_QA_NO_DOCK=1 \
		NPP_QA_INSTANCE_DIR="$inst" "$BIN" "-settingsDir=$cfg" -nosession ) \
		< /dev/null > "$log" 2>&1 &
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

	# Pinned. Phase 86 added 48 plugin messages and moved NPPN_READY to the
	# reference's point in the boot — neither touches the suites, and a total that
	# moved would say otherwise.
	local got_n
	# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
	# they belong to the baseline rather than to a corpus, and every harness here took
	# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
	local -a want=(199 159 3460)
	for i in 1 2 3; do
		got_n=$(grep "self-test:" "$log" | sed -n "${i}p" | sed -nE 's/.*ALL ([0-9]+) checks.*/\1/p')
		[[ $got_n == ${want[$i]} ]] \
			|| bad "suite: suite $i reported '$got_n', expected ${want[$i]} — Phase 86 must not move the totals"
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
		probe)    step_probe ;;
		menu)     step_menu ;;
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
	say "Phase 86 QA: all ${#STEPS[@]} step(s) passed, the user's tree, session and Dock are untouched"
else
	say "Phase 86 QA: $fail problem(s) — see above"
fi
exit $fail
