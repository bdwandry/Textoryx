#!/bin/zsh
# Phase-71 QA harness — the auto-update mechanism + the crash-safe tail.
#
# The Phase-71 suite proves the mechanism's logic inside one process: the two
# helper paths, the parameter line token for token, the date gate, the marker
# file, the Help-menu deletion, the recovery dump's names and answer. What a
# single process cannot prove is the part that lives between processes, in the
# config file, and in a dying one:
#
#   1. snapshot the user's plugin tree and session.xml
#   2. run the modes below against a COPY of the built bundle. Phase 103: the
#      real helper now ships in that copy (Contents/Resources/updater/gup), so
#      the modes that want to read the helper's argv overwrite it with a stub
#      that records argv (exactly what the real helper would receive), and the
#      mode that proves the no-helper road (menu9) takes it out again
#   3. drive the startup road, the exit road, the SIGTERM road and the two
#      crash roads for real: SIGTERM is a real signal, the crashes are real
#      uncaught exceptions, the recovery boxes are dismissed through the
#      accessibility API (dismiss.applescript), and the dumps, the config
#      dates and the stub's argv are read back from OUTSIDE the process
#   4. end every instance — SIGTERM (the port's clean exit, and the only way the
#      Dock lets go of the app's tile), SIGKILL only for an instance the guard in
#      stop_pid cannot vouch for. Every launch also carries NPP_QA_NO_DOCK=1, so it
#      boots as an accessory and never owns a tile in the first place (AGENTS.md
#      hard constraint 8)
#   5. re-snapshot and refuse to call the run good unless both snapshots match
#
# Nothing here ever prints, and nothing here downloads: the stub never runs the
# network, and the modes that would launch the real helper seed a future date or
# the marker so the road stays asleep. The helper's own download/install work is
# phase103's subject, not this harness's (see NppUpdater.h and qa/phase103).
# The signature gate is compiled out of this Debug build, exactly like the
# reference's is out of its Debug build.
#
# Every launch gets its own -settingsDir (its config.xml carries the one
# noUpdate chapter the mode is about) and its own NPP_QA_INSTANCE_DIR, so
# these instances can neither hand a file to the user's running instance nor
# take the lock the user's instance holds. Every launch runs with
# NPP_QA_SKIP_SELFTEST=1, except the "selftest" mode, which is the suite — and
# which has been sandboxed like the rest since Phase 73, because the suite now
# neutralizes the command-line settings dir for its own duration (see
# -[AppDelegate _runEditorSelfTests]) and so survives a redirected tree.
#
# Usage:  ./run.sh                    every mode, in the order the README lists
#         ./run.sh startup crash      only these modes
#
# Env:    KEEP=1   leave /tmp/p71-qa (the logs, the bundle copy, the config
#                  dirs) and the RECOV dumps in place
#
# Needs: the shell that runs this to be trusted for Accessibility — the same
# permission p70 needed, and the only way the recovery boxes get their OK
# clicked.

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
SRC_APP="$PORT/build/Products/Debug/Textoryx.app"

USERDIR="$HOME/Library/Application Support/Textoryx"

OUT="$PORT/qa/phase71"
HERE="$PORT/qa/phase71"
WORK=/tmp/p71-qa
APP=$WORK/NppP71.app
BIN=$APP/Contents/MacOS/Textoryx
RES=$APP/Contents/Resources
STUB=$RES/updater/gup
LOGDIR=$WORK/logs
INSTDIR=$WORK/inst
STUBLOG=$WORK/stub-argv.txt

# The crash road's dumps: confstr(_CS_DARWIN_USER_TEMP_DIR) + "Notepad++
# RECOV" — the same path the port computes (getconf answers the darwin temp
# dir with its trailing slash).
RECOV="$(getconf DARWIN_USER_TEMP_DIR)Textoryx RECOV"
SIGDIR="$(getconf DARWIN_USER_TEMP_DIR)npp-p71-sigterm"

TREE_BEFORE=/tmp/p71-tree-before.txt
TREE_AFTER=/tmp/p71-tree-after.txt
SESSION_BEFORE=/tmp/p71-session-before.md5
SESSION_AFTER=/tmp/p71-session-after.md5

ALL_MODES=(selftest menu9 menu12 marker state startup gated exitlaunch
           sigterm critical crash cppthrow)

fail=0

# Hard constraint 6 of AGENTS.md — one instance at a time, zero when this
# script is done. Two patterns: the build tree (p70's) and this harness's own
# bundle copy under /tmp/p71-qa. Neither pattern can ever match the
# CrossOver bottle's notepad++.exe.
PORT_PATTERNS=('^[^ ]*/Contents/MacOS/Textoryx' '^[^ ]*p71-qa/NppP71.app/Contents/MacOS/Textoryx')

count_instances() {
	local n=0 p
	for p in "${PORT_PATTERNS[@]}"; do
		n=$(( n + $(pgrep -f "$p" | wc -l | tr -d ' ') ))
	done
	print "$n"
}

kill_all() {
	local p
	for p in "${PORT_PATTERNS[@]}"; do pkill -9 -f "$p" 2>/dev/null; done
	sleep 1
}

cleanup_on_exit() {
	kill_all
}
trap 'cleanup_on_exit; print -u2 -- "interrupted — every port instance is gone"; exit 130' INT TERM HUP
trap 'cleanup_on_exit' EXIT

say() { print -u2 -- "$@"; }
bad() { fail=$((fail + 1)); print -u2 -- "FAIL: $*"; }

snapshot_tree() {
	( cd "$USERDIR/plugins" && find . -type f | sort | xargs md5 ) > "$1" 2>/dev/null
}

one_at_a_time() {
	local left
	left=$(count_instances)
	[[ $left == 0 ]] && return 0
	say "    $left port instance(s) still alive — killing them before launching another"
	kill_all
	left=$(count_instances)
	[[ $left == 0 ]] || bad "one_at_a_time: $left instance(s) survived SIGKILL"
}

# ---------------------------------------------------------------------------
# the bundle copy, the stub, the seeded config
# ---------------------------------------------------------------------------

# fresh_copy — the built bundle, copied. Phase 103: the copy now CARRIES the
# real helper; the modes that read its argv overwrite it with seed_stub's
# stand-in, and the no-helper mode (menu9) calls remove_helper.
fresh_copy() {
	rm -rf "$APP"
	mkdir -p "$WORK"
	cp -R "$SRC_APP" "$APP"
}

# seed_stub — the helper stand-in (winmain.cpp:977-982's existence test reads
# it; runProcess spawns it; its argv is the mode's evidence).
seed_stub() {
	mkdir -p "$RES/updater"
	cat > "$STUB" <<'STUBSH'
#!/bin/zsh
print -r -- "=== run" >> "$P71_STUB_LOG"
for a in "$@"; do print -r -- "$a" >> "$P71_STUB_LOG"; done
STUBSH
	chmod 755 "$STUB"
}

# remove_helper — Phase 103: the helper now SHIPS in the bundle, so the mode
# that proves the no-helper road (menu9) has to take it out again; the shipped
# default is the helper-present one (menu12/state).
remove_helper() {
	rm -f "$RES/updater/gup"
}

# seed_cfg <dir> <nextUpdateDate> <autoUpdateMode> — the one config chapter
# this phase reads (Parameters.cpp:6848-6880's noUpdate).
seed_cfg() {
	local dir=$1 nd=$2 mode=$3
	rm -rf "$dir"
	mkdir -p "$dir"
	cat > "$dir/config.xml" <<XML
<?xml version="1.0" encoding="UTF-8" ?>
<!-- Notepad++ Settings -->
<NotepadPlus>
    <GUIConfig name="noUpdate" intervalDays="15" nextUpdateDate="$nd" autoUpdateMode="$mode">no</GUIConfig>
</NotepadPlus>
XML
}

# cfg_date <dir> — the nextUpdateDate the config.xml now carries.
cfg_date() {
	grep -o 'nextUpdateDate="[0-9]*"' "$1/config.xml" 2>/dev/null | head -1 | tr -dc '0-9'
}

# ---------------------------------------------------------------------------
# launches
# ---------------------------------------------------------------------------

# launch <log> <qa-mode|-> [extra app args...] — one instance against the
# copy; $cfg must already hold its config. The pid lands in LAUNCH_PID.
# -nosession is the default company for these instances (p70's); a mode that
# wants the session written passes -session-wanted as an extra arg marker
# and we drop it instead.
LAUNCH_PID=0
launch() {
	local log=$1 qa=$2; shift 2
	local nosession=1 a
	local extra=()
	for a in "$@"; do
		if [[ $a == "-session-wanted" ]]; then nosession=0; else extra+=("$a"); fi
	done
	one_at_a_time
	rm -f "$log" "$STUBLOG"
	local envs=(NPP_QA_INSTANCE_DIR="$INSTDIR" NPP_QA_SKIP_SELFTEST=1 NPP_QA_NO_DOCK=1 P71_STUB_LOG="$STUBLOG")
	[[ $qa != "-" ]] && envs+=(NPP_QA_PHASE71="$qa")
	local ns=()
	[[ $nosession == 1 ]] && ns=(-nosession)
	env "${envs[@]}" "$BIN" -settingsDir="$cfg" "${ns[@]}" "${extra[@]}" > "$log" 2>&1 &
	LAUNCH_PID=$!
}

# stop_pid <pid> — ask the instance to quit (SIGTERM is the port's own clean
# exit: no prompt, nothing unsaved written), kill it only if it ignores that.
# The courtesy is not for the app's sake but for the user's Dock: an app that is
# SIGKILLed never tells the Dock it finished, and the Dock keeps a dead tile for
# it. Measured after a run of these harnesses: 17 tiles of the port sat in the
# Dock, and only restarting the Dock cleared them. Every launch below carries a
# throwaway -settingsDir, so its clean exit writes only that tree — never the
# user's. Since Phase 73 that is true of the suite launch too (see the header),
# so nothing here needs a hard kill any more; the guard below stays because it is
# what makes the rule enforceable rather than remembered.
# The guard is the point: a process may quit cleanly only when its own command
# line carries -settingsDir, because that is what keeps the exit writes inside
# the harness's tree. Asked to quit without it, an instance writes the user's
# session.xml — measured once, caught by this harness family's own md5 check, and
# undone from the port's session.xml.inCaseOfCorruption.bak. So the argv is read
# from ps rather than trusted from the caller's memory, and anything the guard
# does not vouch for is killed instead.
stop_pid() {
	local pid=$1
	[[ -z $pid ]] && return 0
	if ps -o command= -p "$pid" 2>/dev/null | grep -q -- "-settingsDir="; then
		kill -TERM "$pid" 2>/dev/null
		wait_gone "$pid" 20 && return 0
		say "    pid $pid ignored SIGTERM — killing it"
	fi
	kill -9 "$pid" 2>/dev/null
	sleep 1
	return 0
}

# wait_log <log> <pattern> <tries> — 0.5 s per try.
wait_log() {
	local log=$1 want=$2 tries=${3:-40} i
	for i in $(seq 1 "$tries"); do
		grep -q -- "$want" "$log" 2>/dev/null && return 0
		sleep 0.5
	done
	return 1
}

# wait_gone <pid> <tries> — the process ends on its own (quitnow, SIGTERM,
# the crash's abort). An aborted child is reaped by the shell only later, so
# a zombie (state Z) and a pid that is no longer in ps both count as gone.
wait_gone() {
	local pid=$1 tries=${2:-40} i st
	for i in $(seq 1 "$tries"); do
		kill -0 "$pid" 2>/dev/null || return 0
		st=$(ps -o state= -p "$pid" 2>/dev/null | tr -d ' ')
		[[ -z $st || $st == Z* ]] && return 0
		sleep 0.5
	done
	return 1
}

# want_stub_run <mode> — the stub was spawned at least once.
want_stub_run() {
	local mode=$1
	[[ -s "$STUBLOG" ]] || { bad "$mode: the helper was never spawned — no argv recorded"; return 1; }
	return 0
}

# no_stub_run <mode> — the stub was never spawned.
no_stub_run() {
	local mode=$1
	[[ -e "$STUBLOG" ]] && bad "$mode: the helper was spawned but must not have been — $(head -3 "$STUBLOG" | tr '\n' ' ')"
}

# ---------------------------------------------------------------------------
# the modes
# ---------------------------------------------------------------------------

mode_selftest() {
	local log=$LOGDIR/selftest.log
	rm -f "$log"
	# No NPP_QA_SKIP_SELFTEST: this mode IS the suite. It runs against its own
	# throwaway settings dir: the suite writes config.xml as it goes, and the seams
	# in -[AppDelegate _runEditorSelfTests] (Phase 73) are what let its blocks run
	# inside a redirected tree at all — load() re-applies the command-line dir to
	# _userPath, which used to undo every block's own temp tree.
	one_at_a_time
	fresh_copy
	cfg=$WORK/cfg-selftest
	seed_cfg "$cfg" 20991231 1
	# The cwd is part of the suite's contract — see qa/phase92's step_suite: the four
	# english.xml checks are skipped when the relative open fails, so a suite run
	# elsewhere reports 195.
	( cd "$PORT" && exec env PWD="$PORT" NPP_QA_SELFTEST=1 \
		NPP_QA_INSTANCE_DIR="$INSTDIR" NPP_QA_NO_DOCK=1 \
		"$SRC_APP/Contents/MacOS/Textoryx" -settingsDir="$cfg" -nosession ) > "$log" 2>&1 &
	local pid=$!
	# The editor suite is the last of the three; NppCore/NppBuffer print their
	# lines first, so wait for the editor's own summary, not any "self-test:".
	local i ok=0
	for i in $(seq 1 240); do
		grep -q "NppEditorView self-test:" "$log" 2>/dev/null && { ok=1; break; }
		sleep 1
	done
	[[ $ok == 1 ]] || bad "selftest: the suite never finished"
	# The suite launch is sandboxed like every other one here, so it is ended the
	# same way — see stop_pid.
	stop_pid "$pid"
	local line
	line=$(grep "NppEditorView self-test:" "$log" | tail -1 | sed 's/^.*Textoryx\[[0-9]*:[0-9]*\] //')
	say "    $line"
	[[ $line == *"ALL"* ]] || bad "selftest: the editor suite did not pass — $line"
	local nbad
	nbad=$(grep -c "FAIL: p71:" "$log" 2>/dev/null)
	[[ ${nbad:-0} == 0 ]] || bad "selftest: $nbad failing p71 check(s) in $log"
	grep "self-test:" "$log" | sed 's/^.*Textoryx\[[0-9]*:[0-9]*\] /    /' >&2
}

# menu9 — no helper: _doesExistUpdater stays false and the Help menu loses the
# two updater rows + their separator (Notepad_plus_Window.cpp:1336-1341).
# Phase 103: the helper ships, so this mode takes it out again to prove the
# no-helper road; the shipped default (helper present) is menu12/state.
mode_menu9() {
	fresh_copy
	remove_helper
	cfg=$WORK/cfg-menu9
	seed_cfg "$cfg" 20991231 1
	local log=$LOGDIR/menu9.log
	launch "$log" menu
	wait_log "$log" "help-menu count=" || bad "menu9: the menu dump never arrived"
	local line
	line=$(grep -o "p71-qa: help-menu count=[0-9]*.*" "$log" | tail -1)
	say "    $line"
	[[ $line == "p71-qa: help-menu count=9 "* ]] || bad "menu9: the Help menu is not the nine-row one — $line"
	[[ $line == *"47006"* || $line == *"47009"* ]] && bad "menu9: an updater row survived the deletion — $line"
	stop_pid "$LAUNCH_PID"

	# and the state behind the menu
	launch "$log" state
	wait_log "$log" "p71-qa: state" || bad "menu9: the state line never arrived"
	line=$(grep -o "p71-qa: state.*" "$log" | tail -1)
	say "    $line"
	[[ $line == *"doesExistUpdater=0"* ]] || bad "menu9: doesExistUpdater should be 0 without the helper — $line"
	[[ $line == *"shouldDoUAC=1"* ]] || bad "menu9: the reference's APPDATA branch marks elevation (Parameters.cpp:1360-1361) — $line"
	no_stub_run menu9
	stop_pid "$LAUNCH_PID"
}

# menu12 — the helper present: the twelve rows live again, the two updater
# ids among them.
mode_menu12() {
	fresh_copy
	seed_stub
	cfg=$WORK/cfg-menu12
	seed_cfg "$cfg" 20991231 1
	local log=$LOGDIR/menu12.log
	launch "$log" menu
	wait_log "$log" "help-menu count=" || bad "menu12: the menu dump never arrived"
	local line
	line=$(grep -o "p71-qa: help-menu count=[0-9]*.*" "$log" | tail -1)
	say "    $line"
	[[ $line == "p71-qa: help-menu count=12 "* ]] || bad "menu12: the Help menu is not the twelve-row one — $line"
	[[ $line == *"id47006"* ]] || bad "menu12: 'Update Textoryx' (IDM_UPDATE_NPP=47006) is missing — $line"
	[[ $line == *"id47009"* ]] || bad "menu12: 'Set Updater Proxy...' (IDM_CONFUPDATERPROXY=47009) is missing — $line"

	launch "$log" state
	wait_log "$log" "p71-qa: state" || bad "menu12: the state line never arrived"
	line=$(grep -o "p71-qa: state.*" "$log" | tail -1)
	say "    $line"
	[[ $line == *"doesExistUpdater=1"* ]] || bad "menu12: doesExistUpdater should be 1 with the helper — $line"
	# Phase 103 re-pin: the startup road checks every launch (the owner's
	# requirement — forceCheck at AppDelegate.mm's startup call site), so
	# the future date no longer keeps it asleep. Both launches above woke
	# it; this mode's own claims are the menu rows and the state flags.
	[[ -s "$STUBLOG" ]] \
		|| bad "menu12: the startup road never spawned the helper — phase 103 checks every launch"
	stop_pid "$LAUNCH_PID"
}

# marker — disableNppAutoUpdate.xml next to the app: the startup road is
# gated (winmain.cpp:991) and the Help menu deletes (1336-1341 reads the
# same flag) — even though the helper is present. The exit road's asymmetry
# (no marker check at :1063) is the exitlaunch-marker note in the README.
mode_marker() {
	fresh_copy
	seed_stub
	printf '<?xml version="1.0" encoding="UTF-8" ?>\n' > "$RES/disableNppAutoUpdate.xml"
	cfg=$WORK/cfg-marker
	seed_cfg "$cfg" 20200101 1
	local log=$LOGDIR/marker.log
	launch "$log" state
	wait_log "$log" "p71-qa: state" || bad "marker: the state line never arrived"
	local line
	line=$(grep -o "p71-qa: state.*" "$log" | tail -1)
	say "    $line"
	[[ $line == *"autoUpdateDisabled=1"* ]] || bad "marker: the marker file did not switch the flag — $line"
	[[ $line == *"doesExistUpdater=1"* ]] || bad "marker: the helper is still there — $line"
	no_stub_run marker	# an old date, yet the marker keeps the startup road shut
	stop_pid "$LAUNCH_PID"

	launch "$log" menu
	wait_log "$log" "help-menu count=" || bad "marker: the menu dump never arrived"
	line=$(grep -o "p71-qa: help-menu count=[0-9]*.*" "$log" | tail -1)
	say "    $line"
	[[ $line == "p71-qa: help-menu count=9 "* ]] || bad "marker: the marker file must delete the rows too — $line"
	stop_pid "$LAUNCH_PID"
}

# state — the Debug Info / Preferences pair's inputs, in the shipped default.
# Phase 103: the shipped default now CARRIES the helper, so the state line reads
# doesExistUpdater=1 here (the no-helper road is menu9's). The date is future so
# the startup road stays asleep and the test never launches the real helper.
mode_state() {
	fresh_copy
	cfg=$WORK/cfg-state
	seed_cfg "$cfg" 20991231 1
	local log=$LOGDIR/state.log
	launch "$log" state
	wait_log "$log" "p71-qa: state" || bad "state: the state line never arrived"
	local line
	line=$(grep -o "p71-qa: state.*" "$log" | tail -1)
	say "    $line"
	[[ $line == *"doesExistUpdater=1"* && $line == *"autoUpdateDisabled=0"* ]] \
		|| bad "state: the shipped default is helper-present, marker-absent — $line"
	stop_pid "$LAUNCH_PID"
}

# the argv the stub must record — buildGupParams (Parameters.cpp:9526-9561)
# token by token, through parseCommandLine's quoting rules (a quote right
# after '=' keeps the quotes, NppCmdLine.cpp:140-147).
# The version token is the bundle's own marketing version, read out of the
# bundle under test rather than typed: the hardcoded "-v1.0.3" went stale at
# the v1.1.0 cut and every argv check comparing against it has been red
# since — the Phase-97 lesson (a harness that hardcodes the product's name
# breaks the day it changes) in parameter form.
bundle_version() {
	/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" \
		"$APP/Contents/Info.plist" 2>/dev/null
}

expected_stub_log() {	# expected_stub_log <cfgdir>
	print -r -- "=== run"
	print -r -- "-v$(bundle_version)"
	print -r -- "-parm64"
	print -r -- "-infoUrl=https://api.github.com/repos/bdwandry/Textoryx/releases/latest"
	print -r -- "-forceDomain=https://github.com/bdwandry/Textoryx/"
	print -r -- "-chkCert4InfoXML"
	print -r -- "-chkCertKeyId4XML=CC0D94922CDA3A18A7D286138525AF9C3942E9E7"
	print -r -- "-chkCertSig=yes"
	print -r -- "-chkCertRevoc"
	print -r -- "-chkCertTrustChain"
	print -r -- "-chkCertName=NOTEPAD++"
	print -r -- "-chkCertSubject=\"C=FR, S=Île-de-France, L=Paris, O={QUOTE}NOTEPAD++{QUOTE}, CN={QUOTE}NOTEPAD++{QUOTE}, E=don.h@free.fr\""
	print -r -- "-chkCertKeyId=CC0D94922CDA3A18A7D286138525AF9C3942E9E7"
	print -r -- "-errLogPath=\"$1/log/securityError.log\""
}

# check_stub_log <mode> — argv recorded, in the reference's order. The
# -errLogPath line is matched by shape (its folder is the port's Tier-2
# counterpart of %LOCALAPPDATA%\Notepad++, whose exact spelling belongs to
# the machine).
check_stub_log() {
	local mode=$1
	want_stub_run "$mode" || return 0
	# the first twelve argv tokens, exactly; the thirteenth by shape
	local i badline=0 g w
	for i in {1..12}; do
		g=$(sed -n "$((i + 1))p" "$STUBLOG")
		w=$(expected_stub_log "$cfg" | sed -n "$((i + 1))p")
		[[ $g == "$w" ]] || { badline=$((badline + 1)); bad "$mode: argv line $i is '$g', expected '$w'"; }
	done
	local last
	last=$(sed -n '14p' "$STUBLOG")
	[[ $last == -errLogPath=\"*/log/securityError.log\" ]] \
		|| bad "$mode: argv line 13 is '$last', expected the -errLogPath of <local settings>/log/securityError.log"
	[[ $(grep -c "=== run" "$STUBLOG") == 1 ]] \
		|| bad "$mode: the helper was spawned $(grep -c '=== run' "$STUBLOG") times, expected exactly once"
	[[ $badline == 0 ]] && say "    argv recorded: 13 tokens, the reference's order"
}

# startup — the boot road (winmain.cpp:988-994): helper present, "on
# startup" mode, the date due -> the helper is spawned before the first
# window, and the quit-time config save carries the advanced date. Phase
# 103: the port's road checks every launch (forceCheck), so the stale date
# seeded here is not what wakes it — the mode still proves the spawn's argv
# and the advanced date, which is what it was always for.
mode_startup() {
	fresh_copy
	seed_stub
	cfg=$WORK/cfg-startup
	seed_cfg "$cfg" 20200101 1
	local log=$LOGDIR/startup.log
	launch "$log" quitnow
	wait_gone "$LAUNCH_PID" 60 || bad "startup: the instance never quit"
	wait_log "$STUBLOG" "securityError.log" 10 || bad "startup: the helper never recorded its argv"
	check_stub_log startup
	local want_now got_now
	want_now=$(date -v+15d +%Y%m%d)
	got_now=$(cfg_date "$cfg")
	[[ $got_now == "$want_now" ]] \
		|| bad "startup: config.xml carries nextUpdateDate=$got_now, expected the interval's $want_now"
	say "    nextUpdateDate advanced to $got_now (interval 15)"
}

# gated — re-pinned at phase 103's owner requirement. The reference gates the
# startup road on the date (winmain.cpp:838-841): today < nextUpdateDate
# keeps the helper asleep. The port's road checks EVERY launch instead —
# forceCheck at AppDelegate.mm's startup call site, "a stale future
# nextUpdateDate can never suppress the prompt for an update that is out" —
# so the future date no longer sleeps the road: it wakes it, the quit-time
# save carries the advanced date, and what this mode proves is that the wake
# is the road's own (one launch, one spawn, the full argv) and that the
# advanced date is the one the saved config carries.
mode_gated() {
	fresh_copy
	seed_stub
	cfg=$WORK/cfg-gated
	seed_cfg "$cfg" 20991231 1
	local log=$LOGDIR/gated.log
	launch "$log" quitnow
	wait_gone "$LAUNCH_PID" 60 || bad "gated: the instance never quit"
	wait_log "$STUBLOG" "securityError.log" 10 \
		|| bad "gated: the startup road never spawned the helper — phase 103 checks every launch"
	check_stub_log gated
	local want_now got_now
	want_now=$(date -v+15d +%Y%m%d)
	got_now=$(cfg_date "$cfg")
	[[ $got_now == "$want_now" ]] \
		|| bad "gated: config.xml carries nextUpdateDate=$got_now, expected the interval's $want_now"
	say "    the road woke despite the future date — every launch, phase 103 — argv exact, date advanced to $got_now"
}

# exitlaunch — the exit road (winmain.cpp:1061-1070): "on exit" mode never
# launches at boot; the quit tail launches here, and the exit path re-saves
# config.xml so the advanced date lands in the already-saved file.
mode_exitlaunch() {
	fresh_copy
	seed_stub
	cfg=$WORK/cfg-exit
	seed_cfg "$cfg" 20200101 2
	local log=$LOGDIR/exitlaunch.log
	launch "$log" quitnow
	wait_gone "$LAUNCH_PID" 60 || bad "exitlaunch: the instance never quit"
	wait_log "$STUBLOG" "securityError.log" 10 || bad "exitlaunch: the exit road never spawned the helper"
	check_stub_log exitlaunch
	local want_now got_now
	want_now=$(date -v+15d +%Y%m%d)
	got_now=$(cfg_date "$cfg")
	[[ $got_now == "$want_now" ]] \
		|| bad "exitlaunch: the exit road did not re-save the advanced date — config says $got_now, expected $want_now"
	say "    the exit road spawned the helper and re-saved the date ($got_now)"
}

# sigterm — the WM_ENDSESSION counterpart: a SIGTERM (the OS ending the
# session) marks the session critical, and the whole quit is silent — no
# save prompt, no updater, the dirty file stays exactly as it is on disk,
# and the session itself is written.
mode_sigterm() {
	fresh_copy
	seed_stub
	cfg=$WORK/cfg-sigterm
	seed_cfg "$cfg" 20200101 2
	rm -rf "$SIGDIR"
	local log=$LOGDIR/sigterm.log
	launch "$log" dirty -session-wanted
	wait_log "$log" "p71-qa: dirty buffer" || bad "sigterm: the dirty buffer never opened"
	sleep 1
	kill -TERM "$LAUNCH_PID"
	wait_gone "$LAUNCH_PID" 40 || bad "sigterm: the instance did not quit on SIGTERM — a prompt blocked it?"
	sleep 1
	local f=$SIGDIR/unsaved.txt
	if [[ -f $f ]]; then
		local c
		c=$(cat "$f")
		[[ $c == "before" ]] || bad "sigterm: the critical quit saved over the unsaved edits — file says '$c'"
	else
		bad "sigterm: the document file vanished"
	fi
	say "    the unsaved edits were neither prompted for nor written (the file still says 'before')"
	no_stub_run sigterm
	local got
	got=$(cfg_date "$cfg")
	[[ $got == 20200101 ]] || bad "sigterm: a critical session end must not start an updater — the date moved to $got"
	if grep -q "unsaved.txt" "$cfg/session.xml" 2>/dev/null; then
		say "    session.xml still written with the open document"
	else
		bad "sigterm: session.xml does not carry the open document"
	fi
	grep -q "Recovery" "$log" && bad "sigterm: the crash road ran on a clean SIGTERM quit"
	rm -rf "$SIGDIR"
}

# critical — the two gates the WM_ENDSESSION/ENDSESSION_CRITICAL block
# leaves behind: the speaker's boxes and doSaveOrNot both answer IDCANCEL
# without ever showing anything.
mode_critical() {
	fresh_copy
	cfg=$WORK/cfg-critical
	seed_cfg "$cfg" 20991231 1
	local log=$LOGDIR/critical.log
	launch "$log" critical
	wait_log "$log" "p71-qa: critical answers" || bad "critical: the verdict line never arrived"
	local line
	line=$(grep -o "p71-qa: critical answers.*" "$log" | tail -1)
	say "    $line"
	[[ $line == *"speaker=2"* && $line == *"doSaveOrNot=2"* ]] \
		|| bad "critical: both gates must answer IDCANCEL (2) — $line"
	stop_pid "$LAUNCH_PID"
}

# the crash roads. NPP_QA_PHASE71=crash raises a real uncaught Objective-C
# exception; =cppthrow throws a real std::runtime_error past the run loop.
# Both reach the reference's catch family: the exception's own box, "Recovery
# initiating", the dump into <temp>/Notepad++ RECOV, "Recovery success" —
# every box dismissed by clicking its OK through the accessibility API.
crash_run() {	# crash_run <mode> <qa-mode>
	local mode=$1 qa=$2
	fresh_copy
	cfg=$WORK/cfg-$mode
	seed_cfg "$cfg" 20991231 1
	rm -rf "$SIGDIR"
	local recov_before=""
	[[ -d $RECOV ]] && recov_before=$(ls "$RECOV")
	local log=$LOGDIR/$mode.log
	launch "$log" "$qa"
	# Dismiss the boxes only while the copy's instance is actually there:
	# the first second of the launch has no process yet, and "noprocess"
	# then means "not up", not "gone".
	local seen=0 i clicked=0 res
	for i in $(seq 1 120); do
		if pgrep -f "${PORT_PATTERNS[2]}" > /dev/null 2>&1; then
			seen=1
			res=$(osascript "$HERE/dismiss.applescript" 2>/dev/null)
			[[ $res == clicked ]] && clicked=$((clicked + 1))
		fi
		[[ $seen == 1 ]] && ! pgrep -f "${PORT_PATTERNS[2]}" > /dev/null 2>&1 && break
		sleep 0.5
	done
	wait_gone "$LAUNCH_PID" 20 || { bad "$mode: the process survived its own crash"; kill -9 "$LAUNCH_PID" 2>/dev/null; }
	sleep 1
	[[ $clicked -ge 3 ]] || bad "$mode: $clicked box(es) dismissed, expected at least 3 (exception, initiating, result)"
	say "    $clicked box(es) dismissed through the accessibility API"

	# The dump: FileNNN[_utf8].dump carrying the typed text, in the RECOV
	# directory (winmain.cpp:397-398 + Notepad_plus.cpp:6682-6687).
	local found="" n
	if [[ -d $RECOV ]]; then
		for n in "$RECOV"/File*.dump(N); do
			grep -q "after the verdict" "$n" && found=1
		done
	fi
	[[ $found == 1 ]] || bad "$mode: no FileNNN[_utf8].dump with the unsaved text in $RECOV — $(ls "$RECOV" 2>/dev/null | tr '\n' ' ')"
	[[ $found == 1 ]] && say "    the dump holds what was typed, not what was on disk"

	# Clean up only what this run created.
	if [[ -z $recov_before ]]; then
		rm -rf "$RECOV"
	else
		for n in "$RECOV"/File*.dump(N); do
			print -r -- "$recov_before" | grep -qx -- "$(basename "$n")" || rm -f "$n"
		done
	fi
	rm -rf "$SIGDIR"
}

mode_crash()    { crash_run crash    crash; }
mode_cppthrow() { crash_run cppthrow cppthrow; }

# ---------------------------------------------------------------------------
# the run
# ---------------------------------------------------------------------------

mkdir -p "$LOGDIR" "$INSTDIR"

snapshot_tree "$TREE_BEFORE"
md5 -q "$USERDIR/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"

MODES=("$@")
[[ ${#MODES[@]} == 0 ]] && MODES=("${ALL_MODES[@]}")

for m in "${MODES[@]}"; do
	one_at_a_time
	say "== $m"
	if ! typeset -f "mode_$m" > /dev/null; then
		bad "unknown mode '$m'"
		continue
	fi
	"mode_$m"
done

if [[ ${KEEP:-0} != 1 ]]; then
	rm -rf "$WORK"
else
	say "KEEP=1 — leaving $WORK in place (the bundle copy, the logs, the config dirs)"
fi

snapshot_tree "$TREE_AFTER"
md5 -q "$USERDIR/session.xml" > "$SESSION_AFTER" 2>/dev/null || echo none > "$SESSION_AFTER"

say ""
if diff -u "$TREE_BEFORE" "$TREE_AFTER" > /dev/null; then
	say "plugin tree after: identical to before"
else
	bad "the plugin tree changed:"
	diff -u "$TREE_BEFORE" "$TREE_AFTER" | sed 's/^/    /' >&2
fi
if [[ $(cat "$SESSION_BEFORE") == $(cat "$SESSION_AFTER") ]]; then
	say "session.xml after: unchanged ($(cat "$SESSION_AFTER"))"
else
	bad "session.xml changed ($(cat "$SESSION_BEFORE") -> $(cat "$SESSION_AFTER")) — a mode wrote to the user's session"
fi

kill_all
[[ $(count_instances) == 0 ]] || bad "instances survived the final kill"

say ""
if [[ $fail -eq 0 ]]; then
	say "Phase 71 QA: all ${#MODES[@]} mode(s) passed, the user's tree and session are untouched"
else
	say "Phase 71 QA: $fail problem(s) — see above"
fi
exit $fail
