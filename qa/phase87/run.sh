#!/bin/zsh
# Phase-87 QA harness — NPPM_GETMENUHANDLE answers the menu, and a plugin walks it.
#
# One message is the whole phase. For twenty-two phases the dispatcher answered 0
# for it, which is the reference's answer for a menuChoice that is neither of the
# two it knows — so the port was telling every plugin that this program has no
# Plugins menu and no menu bar. It answers the menus now: the live Plugins popup
# and a bar object whose thirteen submenus are the thirteen popups.
#
# That claim cannot be made by the host about itself. "The case returned a non-zero
# value" is equally true if the value is an empty NSMenu, a fresh copy made on the
# spot, or a bar wired to a popup the user no longer sees. So the harness is a
# plugin: the real loader finds it, the real dlopen maps it, setInfo hands it the
# real NppData, and NPPN_READY tells it to read the host's menu through the value
# the message handed back. qa/phase87/expected.txt is the reading of the reference
# that the rows are compared against.
#
# What the rows hold, in order: whether the two answers are non-zero and stable
# across calls (a plugin caches this value the way it caches an HMENU, so a fresh
# object per call would be a trap); whether the bar's Plugins submenu and the
# Plugins answer are one object — the reference's own invariant, because
# initMenu takes _hPluginsMenu with GetSubMenu(hMenu, MENUINDEX_PLUGINS)
# (PluginsManager.cpp:623); what the Plugins popup carries, including the probe's
# own row found by the command id the host assigned it and the rc file's
# "Open Plugins Folder..." row as the last one; what the bar carries, thirteen
# titles in MENUINDEX_* order with every submenu live; and that a third choice
# answers the reference's NULL — the branch the message used to answer for
# everything, which is why the two real choices needed their own rows.
#
# The steps:
#
#   probe   build the plugin, install it in the sandbox, launch the host, let the
#           plugin walk what it was handed, compare every row
#
#   suite   the three suites, totals pinned. Phase 87 changes one case body and
#           one suite check that had been asserting the old answer; neither may
#           move a total
#
# Every launch is a sandbox: its own -settingsDir (which is also the plugin root
# the bundle is installed into), its own NPP_QA_INSTANCE_DIR, NPP_QA_NO_DOCK=1 and
# NPP_QA_SKIP_SELFTEST=1. The user's settings tree, session.xml and Dock are
# witnessed before and after, and a run that moves any of them is a failing run
# even if every row compared. Nothing here sends anything to the network, and
# nothing here touches the CrossOver reference: the only processes any step kills
# are ones whose executable path is this build tree's own.
#
# Usage:  ./run.sh              both steps, in the order above (~1 min)
#         ./run.sh probe        only the probe
#         ./run.sh --list       the step names
#
# Env:    KEEP=1   leave /tmp/p87-qa in place (the sandbox, the report, the logs)

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
OUT="$PORT/qa/phase87"
PROBE_SRC="$OUT/probe/NppMenuProbePlugin.mm"
EXPECTED="$OUT/expected.txt"

WORK=/tmp/p87-qa
CFG=$WORK/cfg
INST=$WORK/inst
ROOT=$CFG/plugins
DOC_A=$WORK/a.txt
REPORT=$WORK/report.txt

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p87-tree-before.txt
TREE_AFTER=/tmp/p87-tree-after.txt
SESSION_BEFORE=/tmp/p87-session-before.md5
SESSION_AFTER=/tmp/p87-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. It cannot reach the CrossOver reference — those processes
# are `winewrapper.exe`, `wineserver` and `Menu Helper`. See AGENTS.md.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

ALL_STEPS=(probe suite)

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
# Objective-C++ and it links AppKit, and that is the point rather than an
# inconvenience: the value this message answers is an NSMenu, and reading it is
# messaging it. A plugin that wants the menu on this platform writes .mm for the
# same reason it links AppKit.
build_probe() {
	local out=$ROOT/NppMenuProbePlugin.bundle
	mkdir -p "$out/Contents/MacOS" "$WORK/build"
	xcrun clang++ -std=c++17 -g -dynamiclib -Wall \
		-framework AppKit \
		-I "$PORT/NppCore/include" \
		-I "$PORT/Vendor/scintilla/include" \
		-I "$PORT/Vendor/lexilla/include" \
		-o "$out/Contents/MacOS/NppMenuProbePlugin" "$PROBE_SRC" \
		|| { bad "the probe plugin did not compile"; return 1; }

	# The loader's questions, asked before the launch instead of after. It looks
	# each name up with dlsym and refuses a plugin that is missing one, and the
	# refusal is the reference's modal alert (PluginsManager.cpp:107-313, boxed by
	# AppDelegate.mm's load-failure handler) — a modal at boot is a host that never
	# comes up, so a missing export has to fail here, where it can name the symbol,
	# rather than hang there. This is the gate the probe's `extern "C"` exists to
	# satisfy: forget it and the names are C++-mangled, which the loader cannot see.
	local missing="" sym
	for sym in isUnicode setInfo getName getFuncsArray beNotified messageProc; do
		nm -gU "$out/Contents/MacOS/NppMenuProbePlugin" 2>/dev/null | grep -q "_$sym\$" \
			|| missing="$missing $sym"
	done
	[[ -n $missing ]] && { bad "the probe exports no$missing — the loader would refuse it"; return 1; }

	# The version string is the only part of Info.plist the loader reads
	# (NppPluginsManager.cpp:25-70 — the DLL file version's Tier-3 counterpart).
	cat > "$out/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key><string>NppMenuProbePlugin</string>
	<key>CFBundleIdentifier</key><string>org.textoryx.macos.qa.phase87probe</string>
	<key>CFBundleName</key><string>NppMenuProbePlugin</string>
	<key>CFBundlePackageType</key><string>BNDL</string>
	<key>CFBundleShortVersionString</key><string>1.0</string>
</dict>
</plist>
PLIST
	rm -rf "$out/Contents/MacOS/NppMenuProbePlugin.dSYM"
	say "    built: $out"
}

# make_sandbox — a fresh settings dir and one document. The document is not what
# the rows are about, but a launch with no file is a launch with a session
# restore, and the walk should be of a host that came up the ordinary way.
make_sandbox() {
	rm -rf "$WORK"
	mkdir -p "$CFG" "$INST" "$ROOT/Config"
	printf 'phase 87 menu probe\n' > "$DOC_A"
}

# launch — one sandboxed instance. Sets RUN_LOG, waits for the plugin's own line,
# then ends the instance.
launch() {
	RUN_LOG=$WORK/probe.log
	rm -f "$RUN_LOG" "$REPORT"
	NPP_QA_PHASE87_REPORT="$REPORT" \
	NPP_QA_NO_DOCK=1 NPP_QA_SKIP_SELFTEST=1 NPP_QA_INSTANCE_DIR="$INST" \
		"$BIN" "-settingsDir=$CFG" "$DOC_A" < /dev/null > "$RUN_LOG" 2>&1 &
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
	say "--- probe: a plugin walks the menu the message handed it"
	make_sandbox
	build_probe || return

	# The loader's own reason for refusing a package is worth seeing in the log if
	# it ever happens, so the bundle's presence is checked before the launch.
	[[ -x $ROOT/NppMenuProbePlugin.bundle/Contents/MacOS/NppMenuProbePlugin ]] \
		|| { bad "probe: the bundle did not land in $ROOT"; return; }

	launch
	if ! wait_for "p87-qa: menu probe reported" 30 "the probe report"; then
		bad "probe: the plugin never reported — it did not load, or NPPN_READY never reached it"
		grep -i "plugin" "$RUN_LOG" | tail -8 | sed 's/^/        /' >&2
		# The loader's "1 plugin(s) loaded" line is the boot's own report of the scan.
		# Its absence means the boot never got past the scan, which is what a refused
		# plugin looks like: the failure goes to a modal alert, and the alert waits
		# for a click that no harness is going to give.
		grep -q "NppPluginsManager:" "$RUN_LOG" 2>/dev/null \
			|| say "    no NppPluginsManager: line at all — the boot stopped inside the scan, so the plugin was refused and its alert was never dismissed"
		end_instance "probe"
		return
	fi
	end_instance "probe"

	local rows=$(grep -c "" "$REPORT" 2>/dev/null)
	say "    the plugin reported $rows rows against $(( $(grep -c '^[A-Z]' "$EXPECTED") )) expected"

	# Row by row, so one wrong answer names itself instead of hiding in a diff.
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

	# The plugin's own presence must not have leaked into the user's tree.
	say "    sandbox plugin root: $(cd "$ROOT" && ls -d *.bundle 2>/dev/null | tr '\n' ' ')"
	[[ $(find "$USERDIR_REAL/plugins" -name "NppMenuProbePlugin.bundle" 2>/dev/null | wc -l | tr -d ' ') == 0 ]] \
		|| bad "probe: NppMenuProbePlugin.bundle appeared in the USER's plugin root"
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

	# Pinned. Phase 87 replaces one check's assertion (the p64 line that had been
	# pinning the 0 answer) with one compound check that asserts the served answer,
	# so the count is deliberately unchanged: a total that moved would mean the
	# phase grew the suite while it was at it.
	local got_n
	# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
	# they belong to the baseline rather than to a corpus, and every harness here took
	# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
	local -a want=(199 159 3460)
	for i in 1 2 3; do
		got_n=$(grep "self-test:" "$log" | sed -n "${i}p" | sed -nE 's/.*ALL ([0-9]+) checks.*/\1/p')
		[[ $got_n == ${want[$i]} ]] \
			|| bad "suite: suite $i reported '$got_n', expected ${want[$i]} — Phase 87 must not move the totals"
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
		probe)    step_probe ;;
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
	say "Phase 87 QA: all ${#STEPS[@]} step(s) passed, the user's tree, session and Dock are untouched"
else
	say "Phase 87 QA: $fail problem(s) — see above"
fi
exit $fail
