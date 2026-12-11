#!/bin/zsh
# Phase-66 QA harness — the example plugin, installed the way an author installs
# it (SamplePlugin/, docs/PLUGIN_API.md §8).
#
# The Phase-66 suite proves the plugin against a host it swaps in itself, on a
# throwaway plugin root and a redirected plugin Config dir. This script proves
# the same package against the host the *boot* builds, from the ordinary place:
#
#   1. snapshot the user's plugin tree and session.xml — as a *witness*, not a
#      target: nothing here writes into the user's config dir any more
#   2. build a throwaway userPath (/tmp/p66-qa/cfg) and copy
#      NppSamplePlugin.bundle into <sandbox>/plugins
#   3. launch once per NPP_QA_PHASE66 mode with -settingsDir=<sandbox> (plus the
#      harness's own NPP_QA_INSTANCE_DIR), screenshot what the mode leaves on
#      screen, then end the instance with SIGTERM — the sandbox makes a clean exit
#      harmless, and one instance at a time plus a clean exit is what keeps the
#      user's Dock free of tiles (AGENTS.md hard constraint 8)
#   4. check the plugin's own settings file round-trips across launches
#   5. remove the package and the settings file
#   6. re-snapshot and refuse to call the run good unless both snapshots match
#
# Nothing here prints (the printer-safety rule) and nothing here touches the
# Windows reference — every shot is taken from the port.
#
# Usage:  ./run.sh              every mode, in the order the README lists
#         ./run.sh menu config  only these modes (the install/uninstall dance
#                               still runs, so the tree ends up clean)
#
# Env:    KEEP=1   leave the plugin installed and the shots' logs in /tmp/p66-qa

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/DerivedData/Build/Products/Debug/Notepad++.app"
BIN="$APP/Contents/MacOS/Notepad++"
PKG="$(dirname "$APP")/NppSamplePlugin.bundle"

# The user's own tree is a witness from Phase 73 on: this harness used to install
# its sample bundle straight into it and launch bare against it, which is both the
# user's data and (for a bare launch) a config dir a clean exit would write. The
# launches now get -settingsDir=<sandbox>, so the plugin root, the plugin's Config
# file and the session all live under /tmp/p66-qa, and the user's tree is only read
# — twice, before and after, to prove it never moved.
USERDIR_REAL="$HOME/Library/Application Support/Notepad++"
USERDIR=/tmp/p66-qa/cfg
INSTDIR=/tmp/p66-qa/inst
ROOT="$USERDIR/plugins"
SETTINGS="$ROOT/Config/NppSamplePlugin.ini"

OUT="$PORT/qa/phase66"
LOGDIR=/tmp/p66-qa
TREE_BEFORE=/tmp/p66-tree-before.txt
TREE_AFTER=/tmp/p66-tree-after.txt
TREE_REAL_BEFORE=/tmp/p66-tree-real-before.txt
TREE_REAL_AFTER=/tmp/p66-tree-real-after.txt
SESSION_BEFORE=/tmp/p66-session-before.md5
SESSION_AFTER=/tmp/p66-session-after.md5

# The main window's factory frame — the fallback crop when a mode's own
# p66-qa-frame: line is missing.
FALLBACK_FRAME=364,117,1000,672

# mode -> shot file, and mode -> which logged rect the crop comes from ("window"
# = the popup's own window, logged while the main thread is blocked in the menu
# tracking loop; "frame" = the main window).
typeset -A SHOT CROP
SHOT[menu]=port-plugins-menu.png          CROP[menu]=window
SHOT[submenu]=port-submenu.png            CROP[submenu]=window
SHOT[hello]=port-hello.png                CROP[hello]=frame
SHOT[docinfo]=port-docinfo.png            CROP[docinfo]=frame
SHOT[watch]=port-watch.png                CROP[watch]=frame
SHOT[watchcheck]=port-watchcheck.png      CROP[watchcheck]=window
SHOT[dialog]=port-dialog.png              CROP[dialog]=frame
SHOT[config]=port-config.png              CROP[config]=frame
SHOT[watchconfig]=port-watchconfig.png    CROP[watchconfig]=frame
SHOT[restored]=port-restored-check.png    CROP[restored]=window

# The order matters: the two config modes write the settings file the "restored"
# launch then reads, and the shots that need a clean slate come first.
ALL_MODES=(menu submenu hello docinfo watch watchcheck dialog config watchconfig restored)

fail=0
say() { print -u2 -- "$@"; }
bad() { fail=$((fail + 1)); print -u2 -- "FAIL: $*"; }

# "restored" is the submenu popup again, after the settings file says watcher=1.
mode_env() { [[ $1 == restored ]] && print submenu || print $1; }

snapshot_tree() {
	( cd "$1" && find . -type f | sort | xargs md5 ) > "$2" 2>/dev/null
}

preflight() {
	[[ -x "$BIN" ]] || { say "no built app at $BIN"; exit 2; }
	[[ -d "$PKG" ]] || { say "no built plugin at $PKG — build the NppSamplePlugin target first"; exit 2; }
	# The sandbox is built, not borrowed: a fresh userPath is exactly what the boot
	# would create on a first run, and the plugin root is where the harness installs.
	mkdir -p "$ROOT" "$INSTDIR"

	if [[ -n $(pgrep -f "^[^ ]*/Contents/MacOS/Notepad") ]]; then
		say "a Notepad++ instance from this build tree is already running — quit it first,"
		say "or this harness would kill your session when it cleans up after a shot."
		exit 2
	fi

	mkdir -p "$OUT" "$LOGDIR"
	snapshot_tree "$ROOT" "$TREE_BEFORE"
	snapshot_tree "$USERDIR_REAL/plugins" "$TREE_REAL_BEFORE"
	md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"
	say "plugin tree before:"; sed 's/^/    /' "$TREE_BEFORE" >&2
	say "session.xml before: $(cat "$SESSION_BEFORE")"

	# A stale package or settings file from an interrupted run would make the
	# shots lie, so both are cleared before the baseline is taken.
	if [[ -e "$SETTINGS" ]]; then
		say "note: removing a stale $SETTINGS from an earlier run"
		rm -f "$SETTINGS"
	fi
}

install_plugin() {
	rm -rf "$ROOT/NppSamplePlugin.bundle"
	cp -R "$PKG" "$ROOT/"
	[[ -x "$ROOT/NppSamplePlugin.bundle/Contents/MacOS/NppSamplePlugin" ]] \
		|| { say "the copy into $ROOT did not produce a loadable bundle"; exit 2; }
	say "installed: $ROOT/NppSamplePlugin.bundle"
}

# shoot <mode> — launch, wait for the hook, capture the mode's crop, SIGKILL.
shoot() {
	local mode=$1 png=${SHOT[$1]} log="$LOGDIR/$1.log"
	rm -f "$log"
	# NPP_QA_SKIP_SELFTEST: the shots have to come from a process with a real
	# session's history. The suite tests the exit path, and NPPN_SHUTDOWN latches
	# the plugin host for the rest of the process (PluginsManager.cpp:726-730), so
	# a suite run in the same process leaves every later plugin reaction deaf —
	# including the caret watcher this harness exists to photograph.
	# -settingsDir=<sandbox> keeps every write (config, session, plugin Config dir)
	# inside /tmp/p66-qa; NPP_QA_INSTANCE_DIR keeps the handoff socket away from any
	# instance the user has running. The suite stays out of these launches for the
	# reason two lines below.
	NPP_QA_PHASE66="$(mode_env $mode)" NPP_QA_SKIP_SELFTEST=1 \
		NPP_QA_INSTANCE_DIR="$INSTDIR" "$BIN" -settingsDir="$USERDIR" -nosession > "$log" 2>&1 &
	local pid=$!

	# With the suite out of the way the hook's own 0.8 s delay is the only wait.
	# Window modes also wait for the popup's rect, logged 0.9 s into a loop that
	# never returns.
	local want="p66-qa: "
	[[ ${CROP[$mode]} == window ]] && want="p66-qa-window:"
	local i
	for i in {1..80}; do
		grep -q "$want" "$log" && break
		sleep 0.5
	done
	grep -q "$want" "$log" || bad "$mode: no '$want' in $log (the plugin did not load, or the hook did not run)"
	sleep 1.5

	local region
	if [[ ${CROP[$mode]} == window ]]; then
		region=$(grep "p66-qa-window:" "$log" | tail -1 \
			| sed -nE 's/.*rect=(-?[0-9]+),(-?[0-9]+),(-?[0-9]+),(-?[0-9]+).*/\1,\2,\3,\4/p')
	else
		region=$(grep "p66-qa-frame:" "$log" | tail -1 \
			| sed -nE 's/.*p66-qa-frame: (-?[0-9]+),(-?[0-9]+),(-?[0-9]+),(-?[0-9]+).*/\1,\2,\3,\4/p')
	fi
	[[ -z $region ]] && region=$FALLBACK_FRAME

	screencapture -x -o -R"$region" "$OUT/$png"
	# The plugin's settings file is copied to the log dir BEFORE the instance is
	# ended, because what the file says depends on how the process ends: the
	# plugin's NPPN_SHUTDOWN handler turns the caret watcher off and saves again
	# (SamplePlugin/PluginDefinition.cpp:496-509, deliberate and commented), so a
	# clean exit always leaves watcher=0 while the run itself leaves watcher=1.
	# The old harness proved the round trip only because it SIGKILLed the instance
	# and never let that shutdown write happen.
	cp -f "$SETTINGS" "$LOGDIR/$mode.ini" 2>/dev/null
	# SIGTERM: the instance is sandboxed, so its clean exit writes the sandbox, and
	# a clean exit is what tells the Dock the app is done. SIGKILL only if it ignores
	# the ask — and the sweep is the harness's own pattern, never a bare Notepad glob.
	kill -TERM "$pid" 2>/dev/null
	for i in {1..20}; do
		[[ -z $(pgrep -f "^[^ ]*/Contents/MacOS/Notepad") ]] && break
		sleep 0.5
	done
	pkill -9 -f "^[^ ]*/Contents/MacOS/Notepad" 2>/dev/null
	sleep 1

	say "--- $mode  crop=$region  shot=$png"
	grep "p66-qa" "$log" | sed 's/^.*Notepad++\[[0-9]*:[0-9]*\] //' | sed 's/^/    /' >&2
	[[ -s "$OUT/$png" ]] || bad "$mode: $png is empty"
}

# The settings file's own round trip, read from the file the plugin wrote (it
# lives in the user's real plugin Config dir for the whole run and is removed at
# the end). $2/$3 are the values the file must carry at that point.
# check_settings_file <what> <want runs> <want watcher> [source] — $4 is the file
# to read; it defaults to the live one, and the round-trip check passes the copy
# taken while the instance was still alive (see shoot()).
check_settings_file() {
	local what=$1 want_runs=$2 want_watcher=$3 src=${4:-$SETTINGS}
	if [[ ! -f $src ]]; then
		bad "$what: the plugin wrote no $src"
		return
	fi
	grep -q "^runs=$want_runs\$" "$src" \
		|| bad "$what: $src does not say runs=$want_runs — $(grep '^runs=' "$src")"
	grep -q "^watcher=$want_watcher\$" "$src" \
		|| bad "$what: $src does not say watcher=$want_watcher — $(grep '^watcher=' "$src")"
	say "$what: NppSamplePlugin.ini says runs=$want_runs, watcher=$want_watcher ($src)"
}

check_log() {
	local mode=$1 want=$2
	grep -q "$want" "$LOGDIR/$mode.log" \
		|| bad "$mode: '$want' is not in the log — $(grep 'p66-qa' "$LOGDIR/$mode.log" | head -2)"
}

# ---------------------------------------------------------------------------
preflight

MODES=("$@")
[[ ${#MODES[@]} -eq 0 ]] && MODES=($ALL_MODES)
for m in $MODES; do
	[[ -n ${SHOT[$m]:-} ]] || { say "unknown mode '$m' — known: ${ALL_MODES[*]}"; exit 2; }
done

install_plugin
say ""

for m in $MODES; do
	if [[ $m == restored ]]; then
		# The read-back path is about a file that REACHED a new launch, and a clean
		# exit cannot leave one saying watcher=1: the plugin's own NPPN_SHUTDOWN
		# handler turns the feature off and saves again (PluginDefinition.cpp:
		# 496-509). The harness therefore writes the file the way a killed or
		# crashed session would leave it — the state the restore path exists for —
		# and the previous mode's copy is what proves the plugin itself wrote that
		# value during the run.
		runs=$(grep '^runs=' "$SETTINGS" 2>/dev/null | cut -d= -f2)
		[[ -n $runs ]] || runs=2
		printf '%s\n' "# NppSamplePlugin — written by the harness for the read-back check." \
			"runs=$runs" "watcher=1" > "$SETTINGS"
		say "    seeded $SETTINGS with watcher=1 (the state a session that did not reach shutdown leaves)"
	fi
	shoot $m

	# The settings round trip, in the order the modes run: the first config write
	# counts 1 with the watcher off; watchconfig counts 2 with the watcher on; and
	# the "restored" launch is a new process reading that file back as the row's
	# check.
	if [[ $m == config ]]; then
		check_log config "(run 1)"
		check_settings_file "after config" 1 0
	fi
	if [[ $m == watchconfig ]]; then
		check_log watchconfig "(run 2)"
		# what the plugin wrote while it ran…
		check_settings_file "after watchconfig" 2 1 "$LOGDIR/watchconfig.ini"
		# …and what its shutdown write leaves behind. Both are the plugin's design,
		# and only the second one is visible from outside if the instance is ended
		# politely — which is exactly what changed in Phase 73.
		check_settings_file "watchconfig's NPPN_SHUTDOWN save" 2 0
	fi
	if [[ $m == restored ]]; then
		grep -q "Caret Watcher\[[0-9]*\]\[x\]" "$LOGDIR/restored.log" \
			&& say "restored: the Caret Watcher row came back checked from NppSamplePlugin.ini" \
			|| bad "restored: the row is not checked — the settings file did not reach the next launch"
	fi
done

say ""
if [[ ${KEEP:-0} == 1 ]]; then
	say "KEEP=1 — leaving the plugin installed and $SETTINGS in place"
	say "remove both with:  rm -rf '$ROOT/NppSamplePlugin.bundle' '$SETTINGS'"
else
	rm -rf "$ROOT/NppSamplePlugin.bundle"
	rm -f "$SETTINGS"
	say "uninstalled: the package and the plugin's settings file are gone"
fi

snapshot_tree "$ROOT" "$TREE_AFTER"
snapshot_tree "$USERDIR_REAL/plugins" "$TREE_REAL_AFTER"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_AFTER" 2>/dev/null || echo none > "$SESSION_AFTER"

# The point of the sandbox: the user's own tree must be bit-identical to the
# witness taken before the first launch.
if diff -u "$TREE_REAL_BEFORE" "$TREE_REAL_AFTER" > /dev/null; then
	say "user's plugin tree: identical to before"
else
	bad "the USER's plugin tree changed:"
	diff -u "$TREE_REAL_BEFORE" "$TREE_REAL_AFTER" | sed 's/^/    /' >&2
fi

say ""
if diff -u "$TREE_BEFORE" "$TREE_AFTER" > /dev/null; then
	say "sandbox plugin tree: identical to before"
else
	# The sandbox is the harness's own tree, and the run legitimately leaves its
	# plugin Config dir behind — that is what the round trip is. So this is a note,
	# not a failure; the user's own tree below is the one that must be identical.
	say "sandbox plugin tree changed (its own doing — the Config dir it wrote):"
	diff -u "$TREE_BEFORE" "$TREE_AFTER" | sed 's/^/    /' >&2
fi
if [[ $(cat "$SESSION_BEFORE") == $(cat "$SESSION_AFTER") ]]; then
	say "session.xml after: unchanged ($(cat "$SESSION_AFTER"))"
else
	bad "session.xml changed ($(cat "$SESSION_BEFORE") -> $(cat "$SESSION_AFTER")) — a snapshot tick wrote a shot's document"
fi

pkill -9 -f "^[^ ]*/Contents/MacOS/Notepad" 2>/dev/null

say ""
if [[ $fail -eq 0 ]]; then
	say "Phase 66 QA: all ${#MODES[@]} mode(s) captured, the user's tree and session are untouched"
else
	say "Phase 66 QA: $fail problem(s) — see above"
fi
exit $fail
