#!/bin/zsh
# Phase-92 QA harness — the console Xcode shows, measured instead of asserted.
#
# The user's report of 2026-12-13, one day after Phase 91 closed the three
# families it could fix: "Ok really, you removed ALL warnings and errors? Huh
# Weird, cause why am I getting these when I launch the app. Remember, the main
# goal is to clean up and remove all warning and errors", with 13 lines pasted.
#
# Phase 91 had reported those 13 as two families it "documented rather than
# fixed". That was the wrong verb: they were unmeasured, and the harness that
# was supposed to notice was reading the wrong surface. Every harness in this
# repository launches the bundle directly and reads its stderr. Xcode does not:
# it attaches a debugger, and while a debugger is attached os_log records are
# mirrored onto stderr. Measured on the same bundle with the same arguments:
#
#     launched directly ......... 4 console lines
#     launched under a debugger . 13 console lines
#
# The 9 extra AppIntents lines and the 1 BaseBoard line are what the paste was.
# So this harness launches the way Xcode launches — under a debugger — and reads
# what appears there. A family that only a debugger can see is still a family.
#
# What the 9 AppIntents lines are, and why they are not fixable in code:
#
#   AppKit registers every app with the App Intents process-instance registry
#   while it finishes launching. The chain, caught at the moment the connection
#   is created (the `reason` step re-catches it):
#
#     xpc_connection_create_mach_service
#     -[NSXPCConnection initWithMachServiceName:options:]                Foundation
#     +[NSXPCConnection(ApplicationService) ln_applicationServiceWithError:]  LinkServices
#     -[LNProcessInstanceRegistryClient _makeXPCConnection]              AppIntents
#     -[LNProcessInstanceRegistryClient _performRegistrationWithCompletionHandler:]
#
#   It asks for the mach service com.apple.linkd.autoShortcut, and linkd answers
#   with its own two records:
#
#     Failed to generate bundleIdentity: -Unable to get teamId from org.textoryx.macos
#     Rejecting invalid client due to requiresValidatedBundle
#
#   because the bundle is signed ad-hoc: project.yml pins CODE_SIGN_STYLE Manual
#   and CODE_SIGN_IDENTITY "-", so `codesign -dvv` reports TeamIdentifier=not
#   set, and a team ID is exactly what linkd wants. AppIntents then retries four
#   times with a fixed backoff, which is why 9 lines and not 1: 4 x
#   remoteObjectProxy, 3 x re-register, 1 x "Will NOT re-try", 1 x AppKit's
#   "Error registering app with AppIntents framework".
#
#   The comparison that settles it is on this machine, in the same log: Bambu
#   Studio (TeamIdentifier T3UBR9Y3B2) launches, asks for the same service in the
#   same second, and linkd answers `Emitting connection accepted [thirdParty]`,
#   the audit record `appintents:register process` is written, and no error
#   record is produced at all. Its own registration is silent; only its
#   WebContent children log, and they log the entitlement message.
#
# What was ruled out, by measurement rather than by reading:
#
#   * a bundle-side opt-out. LinkMetadata has -[LSApplicationRecord(LNAdditions)
#     ln_isAppIntentsEnabled], the property that decides a bundle is App-Intents
#     enabled. Breakpoints on it and on the LSBundleRecord copy are counted by
#     the `reason` step: on this path they are never consulted, so there is
#     nothing in the bundle to flip.
#   * the entitlement that would bypass the check is
#     com.apple.private.appintents.bypass-bundle-validation — Apple-only.
#   * the hardened runtime: the staged bundle (runtime flag set,
#     get-task-allow cleared) measures identical to the build-tree bundle.
#   * how the app is started: exec'ing the binary and `open`-ing the bundle
#     through LaunchServices both get the same refusal.
#   * a locally created identity carrying a team ID. It became a valid signing
#     identity, but only after macOS raised a trust-settings authorization
#     dialog; the user's answer on 2026-12-13 was "no cert signing. i dont have
#     a cert and i dont want one", so signing is not this port's to use and the
#     keychain was left exactly as it was found.
#
# So the 9 lines are the operating system refusing an unsigned bundle. The port
# cannot fix them without an identity, and the owner does not want one. What
# this harness does instead is refuse to let them be hand-waved: it pins the
# count, pins the four message shapes, requires linkd's own refusal records in
# the same run as the reason, and requires that every other line on the console
# is either the port's own or one of the two evidenced system families. Any new
# family under a debugger fails this step, which is the class of thing that hid
# here for ninety phases. And it flips itself: read the bundle's TeamIdentifier,
# and if a bundle ever does carry one, the expected count becomes 0 — the
# expectation follows the evidence rather than the memory.
#
# The BaseBoard line — `Unable to obtain a task name port right for pid <N>` —
# is counted but not pinned: it came 1 of 3 times across the runs behind this
# file, its pid is WindowServer's, its sender is [com.apple.BaseBoard:Common],
# and Apple's own SafariPlatformSupport.Helper logs the mirror of it. A family
# that appears most launches but not all of them is a range, not a zero.
#
# A fourth family, found here and fixed here: a run of
# `[PreviewsAgentExecutorLibrary] …` lines on every Debug launch under a
# debugger. Xcode 15+ builds a Debug app as a stub whose code is injected at
# launch, so Contents/MacOS carried Textoryx.debug.dylib and __preview.dylib
# beside the port's own binary. The app has no SwiftUI previews and nothing can
# inject into it, so `ENABLE_DEBUG_DYLIB = NO` (project.yml) turns it off, and
# the PREVIEWS family stays in this file pinned at 0 so that if the setting is
# ever lost the lines are named rather than counted as unexplained.
#
# One rule this file had to learn about its own launches. The port reads its
# startup directory while it loads (Parameters.cpp:374-378), and macOS guards
# that read when the process started inside Desktop, Documents or Downloads: the
# launch blocks in getcwd() on a consent dialog on the user's screen. This
# checkout lives in ~/Desktop, so a harness that launches from it asks the user a
# question on every run and then reports the wait as a boot that never happened.
# Every launch below therefore starts from LAUNCH_CWD, and a launch that still
# does not boot is sampled and named — see LAUNCH_CWD and boot_attached. The
# suite is the exception, and the reason is in step_suite.
#
# The steps:
#
#   console   the console, both surfaces, per configuration: the plain launch
#             (what every harness here reads) and the debugged launch (what
#             Xcode shows). Every line classified; nothing unexplained; the
#             AppIntents count compared against what the bundle's signature
#             says it must be.
#
#   reason    the explanation itself, re-read from the machine: the bundle's
#             TeamIdentifier, linkd's two refusal records from this launch, the
#             frames that created the connection, and the count of LaunchServices
#             gate consultations.
#
#   suite     the three suites, totals pinned at 199 / 159 / 3460.
#
# Every launch is a sandbox: its own -settingsDir, its own NPP_QA_INSTANCE_DIR,
# -nosession, NPP_QA_NO_DOCK=1. The user's settings tree and session.xml are
# witnessed before and after, and a run that moves either is a failing run even
# if every row compared. Nothing here sends anything to the network, and nothing
# here touches the CrossOver reference: the only processes any step kills are
# ones whose executable path is this build tree's own.
#
# Usage:  ./run.sh                    all three steps (~5 min)
#         ./run.sh console            just the console
#         ./run.sh --list             the step names
# Env:    KEEP=1   leave /tmp/p92-qa in place

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
APP_REL="$PORT/build/Products/Release/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
OUT="$PORT/qa/phase92"
EXPECTED="$OUT/expected.txt"
PROBE="$OUT/gate_probe.py"

WORK=/tmp/p92-qa

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p92-tree-before.txt
TREE_AFTER=/tmp/p92-tree-after.txt
SESSION_BEFORE=/tmp/p92-session-before.md5
SESSION_AFTER=/tmp/p92-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. It cannot reach the CrossOver reference — those processes
# are `winewrapper.exe`, `wineserver` and `Menu Helper`. See AGENTS.md.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

# How long a booting instance under a debugger is watched after it finishes
# booting. The retry backoff AppIntents uses runs about 8 s after the first
# refusal, so this is 18 s: enough for the last pair of lines to arrive, short
# enough not to sit on an idle editor.
ATTACH_GRACE=18

# Where every launch here starts from, and the reason it is not the repository.
#
# The port reads its own startup directory while it loads — NppCore/src/
# Parameters.cpp:374-378, Phase 56's mapping of the reference's
# GetCurrentDirectory — and macOS guards that read when the directory is one of
# the privacy folders (Desktop, Documents, Downloads). The answer is a dialog on
# the user's screen, and the launch does not continue until it is answered: a
# backtrace taken on 2026-12-13 shows the instance parked in
#
#     __open_nocancel  open$NOCANCEL  __getcwd  __private_getcwd
#     NppParameters::load(...) at Parameters.cpp:376
#     main(...) at main.mm:298
#
# with the main thread blocked there for tens of seconds. This checkout lives in
# ~/Desktop, so a harness that launches from it asks the user a privacy question
# on every run, and worse, reads the resulting wait as "the instance never
# finished booting". Launching from /private/tmp asks nothing: the startup
# directory the port reads is then a directory nobody guards, which is also what
# a user gets when the app is installed normally in /Applications.
LAUNCH_CWD=/private/tmp

# The console prefix, both forms. NSLog writes `2026-12-13 14:52:45.506
# Notepad++[16575:273878] ` normally and `2026-12-13 14:52:55.756217-0500
# Notepad++[16588:274272] ` when a debugger is attached; the messages are the
# same, so every measurement here strips the prefix and compares messages.
MSG_PREFIX='^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9:.]+( ?[-+][0-9]{4})? Textoryx\[[0-9]+:[0-9a-f]+\] '

# Lines the port prints on purpose. The first three are the launch; the last is
# the quit path, which a SIGTERM'd instance writes (Phase 21's seam marker).
# The launch line names TWO numbers on purpose — this port's own release and the
# upstream release its code came from — so the pattern names both: a build that
# dropped either half is a build whose About dialog no longer tells a reader which
# product the number belongs to.
OWN=(
	'^Textoryx v[0-9.]+ \(port of Notepad\+\+ [0-9.]+\) — NppCore linked, C\+\+ ABI OK$'
	'^NppPluginsManager: [0-9]+ plugin\(s\) loaded from .*index record\(s\).*'
	'^NppInstance: receiver listening \(.*\)$'
	'^p21: applicationWillTerminate$'
)

# The AppIntents refusal, as the framework words it. Four shapes, nine lines.
APPINTENTS=(
	'^\[Connection\] Unable to get remoteObjectProxy'
	'^\[Connection\] Unable to re-register with Process Instance Registry'
	'^\[Connection\] Will NOT re-try to establish the connection$'
	'^\[Application\] Error registering app with AppIntents framework'
)

# Xcode's debug-dylib injection announcing itself. It is off now
# (ENABLE_DEBUG_DYLIB = NO, project.yml), so the count is pinned at 0; the
# family exists here so that if the setting is ever lost, the lines are named
# rather than counted as unexplained and the row says what came back.
PREVIEWS=(
	'^\[PreviewsAgentExecutorLibrary\] '
)

# Evidenced system lines: BaseBoard's task-name-port right, and AppKit's note
# that the port keeps its own session state (the port restores session.xml
# itself, so ApplePersistenceIgnoreState is set in its own domain).
SYSTEMFAM=(
	'^\[Common\] Unable to obtain a task name port right for pid [0-9]+'
	'^ApplePersistenceIgnoreState: '
)

ALL_STEPS=(console reason suite)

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

# expect <key> — the pinned value for <key> from expected.txt.
expect() { awk -v k="$1" '$1 == k { print $2 }' "$EXPECTED"; }

# report <key> <got> — one measured row, compared with expected.txt.
report() {
	local key=$1 got=$2 want
	want=$(expect "$key")
	[[ -n $want ]] || { bad "no '$key' row in expected.txt"; return; }
	if [[ $got == $want ]]; then
		say "    $key = $got"
	else
		bad "$key = $got, expected $want"
	fi
}

# report_value <key> <got> <want> — a row whose expectation is computed, not
# pinned: the AppIntents count depends on how the bundle is signed, and the
# harness follows that rather than a remembered number.
report_value() {
	local key=$1 got=$2 want=$3
	if [[ $got == $want ]]; then
		say "    $key = $got (expected $want for TeamIdentifier=$TEAMID)"
	else
		bad "$key = $got, expected $want — the expectation follows the bundle's signature (TeamIdentifier=$TEAMID), and expected.txt holds it as '$( is_signed && echo appintents-signed || echo appintents-unsigned )'"
	fi
}

# family_of <message> — which family a console message belongs to. A message in
# no family is the thing this harness exists to catch.
family_of() {
	local line=$1 p
	for p in "${OWN[@]}";        do [[ $line =~ $p ]] && { print own;        return; }; done
	for p in "${APPINTENTS[@]}"; do [[ $line =~ $p ]] && { print appintents; return; }; done
	for p in "${PREVIEWS[@]}";   do [[ $line =~ $p ]] && { print previews;   return; }; done
	for p in "${SYSTEMFAM[@]}";  do [[ $line =~ $p ]] && { print system;     return; }; done
	print unexplained
}

# classify <label> <file> — print "<own> <appintents> <previews> <system>
# <unexplained>" for a file of already-stripped messages, naming anything
# unexplained.
classify() {
	local label=$1 file=$2
	typeset -A c
	local line fam
	while IFS= read -r line; do
		fam=$(family_of "$line")
		c[$fam]=$(( ${c[$fam]:-0} + 1 ))
		[[ $fam == unexplained ]] && say "      $label: console line in no family: $line"
	done < "$file"
	print "$(( ${c[own]:-0} )) $(( ${c[appintents]:-0} )) $(( ${c[previews]:-0} )) $(( ${c[system]:-0} )) $(( ${c[unexplained]:-0} ))"
}

# messages <raw file> <out file> — keep only what the instance wrote, prefix
# stripped. The count of lines dropped for want of a prefix is reported by the
# caller: a console line that does not carry the prefix would otherwise be
# invisible to every row below, which is exactly the failure mode this phase is
# about.
#
# The carriage returns are stripped because lldb runs the instance through a
# pty, so a console line ends \r\n under a debugger and \n without one. Left in
# place, the \r sits after the last character and silently breaks every
# end-anchored pattern: the first run of this harness classified the version
# banner and `Will NOT re-try to establish the connection` as lines in no
# family, which was the harness being wrong, not the launch.
messages() {
	local raw=$1 out=$2
	grep -E "$MSG_PREFIX" "$raw" | tr -d '\r' \
		| sed -E 's/^.*Textoryx\[[0-9]+:[0-9a-f]+\] //' > "$out"
}

# ---------------------------------------------------------------------------
# the two ways to launch
# ---------------------------------------------------------------------------

# boot_plain <label> <app> — the way every harness here has always done it:
# exec the binary, read stderr. Writes $WORK/<label>.plain.
boot_plain() {
	local label=$1 app=$2
	local bin="$app/Contents/MacOS/Textoryx"
	local cfg=$WORK/cfg-$label inst=$WORK/inst-$label raw=$WORK/$label.plain.raw
	mkdir -p "$cfg" "$inst"; rm -f "$raw"
	( cd "$LAUNCH_CWD" && exec env NPP_QA_NO_DOCK=1 NPP_QA_SKIP_SELFTEST=1 \
		NPP_QA_INSTANCE_DIR="$inst" "$bin" "-settingsDir=$cfg" -nosession ) \
		< /dev/null > "$raw" 2>&1 &
	local pid=$! i
	for i in $(seq 1 30); do
		kill -0 "$pid" 2>/dev/null || break
		grep -q "NppInstance: receiver listening" "$raw" 2>/dev/null && break
		sleep 1
	done
	grep -q "NppInstance: receiver listening" "$raw" \
		|| bad "plain/$label: the instance never finished booting — nothing was measured"
	sleep 5
	kill -TERM "$pid" 2>/dev/null; sleep 2
	kill -9 "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
	no_instances "plain/$label"
}

# boot_attached <label> <app> — the way Xcode does it: a debugger attached, which
# is what makes os_log records reach the console. lldb's own chatter is filtered
# out afterwards by the message prefix. Writes $WORK/<label>.attached.raw.
#
# The instance is watched until it finishes booting and then for ATTACH_GRACE
# longer, because the refusals keep arriving after the window is up: AppIntents
# tries four times on a 0.5/1/2/4 s backoff, so the last pair of lines lands
# roughly 8 s after the first.
#
# Two things about how the launch ends, both learned the hard way:
#
#   * SIGTERM is passed through (`process handle SIGTERM --stop false`). A
#     debugger stops on a signal by default, which would park the instance at
#     the moment of the quit instead of letting it take its quit path, so the
#     same launch would say one thing with the debugger attached and another
#     without — and the whole point of the pair of rows is that the ONE
#     difference between them is the debugger. With SIGTERM passed through, the
#     debugger-launched instance quits exactly like the directly-launched one
#     and writes the same quit-path line, so the two `own` counts are
#     comparable line for line.
#   * the instance is what gets the signal, not the debugger. Killing lldb
#     leaves the termination of the traced process to chance: in one run the
#     instance still managed to run its quit path, in another it was killed
#     mid-launch, and a row that depends on that measures nothing.
boot_attached() {
	local label=$1 app=$2 extra=("${@:3}")
	local bin="$app/Contents/MacOS/Textoryx"
	local cfg=$WORK/cfg-$label inst=$WORK/inst-$label raw=$WORK/$label.attached.raw
	mkdir -p "$cfg" "$inst"; rm -f "$raw"
	( cd "$LAUNCH_CWD" && exec env NPP_QA_NO_DOCK=1 NPP_QA_SKIP_SELFTEST=1 \
		NPP_QA_INSTANCE_DIR="$inst" timeout 300 /usr/bin/lldb -b \
		-o "target create \"$bin\"" $extra \
		-o "process handle SIGTERM --stop false --pass true" \
		-o "process launch -- \"-settingsDir=$cfg\" -nosession" ) \
		< /dev/null > "$raw" 2>&1 &
	local lpid=$! i
	for i in $(seq 1 150); do
		kill -0 "$lpid" 2>/dev/null || break
		grep -q "NppInstance: receiver listening" "$raw" 2>/dev/null && break
		sleep 1
	done
	if ! grep -q "NppInstance: receiver listening" "$raw"; then
		# It did not boot. Say where it was, not just that it failed: the first
		# version of this harness reported a bare "never booted" for a launch that
		# had in fact stalled in Xcode's debug-dylib injection, and the diagnosis
		# (project.yml, ENABLE_DEBUG_DYLIB) came from looking at where it stopped.
		# `ps -o stat` says whether the process was running (S/R) or stopped (T),
		# which separates a slow launch from a stopped one.
		local tpid stat stacks
		tpid=$(pgrep -f "$PORT_PATTERN" | head -1)
		stat=$(ps -p "${tpid:-0}" -o stat= 2>/dev/null | tr -d ' ')
		bad "attached/$label: the instance never finished booting under the debugger"
		say "      target pid ${tpid:-none}, ps stat '${stat:-gone}' — R/S running, T stopped"
		say "      last line it got to: $(tail -1 "$raw" 2>/dev/null | sed -E 's/^.*\] //' | cut -c1-90)"
		say "      lldb's last word: $(grep -a 'stop reason' "$raw" 2>/dev/null | tail -1 | cut -c1-90)"
		say "      Contents/MacOS holds: $(ls "$(dirname "$bin")" | tr '\n' ' ')"
		# Where is it, actually? `sample` reads the stacks without touching the
		# debugger, so this works even when the process is stopped inside one.
		# __getcwd on the main thread is the signature of a launch waiting on a
		# privacy dialog about the folder it started in — see LAUNCH_CWD.
		if [[ -n $tpid ]]; then
			/usr/bin/sample "$tpid" 1 -mayDie > "$WORK/$label.$(( RANDOM % 999 )).sample" 2>/dev/null
			stacks=$(ls -t "$WORK"/*.sample 2>/dev/null | head -1)
			if grep -q "__getcwd" "$stacks" 2>/dev/null; then
				say "      its main thread is in __getcwd(): the launch is waiting on a"
				say "      privacy dialog about the folder it started in. Answer it, or"
				say "      start the app from outside Desktop/Documents/Downloads."
			else
				say "      main thread's hottest frame: $(grep -m1 -A4 'Call graph' "$stacks" 2>/dev/null | tail -1 | sed -E 's/^ *//' | cut -c1-90)"
			fi
		fi
	fi
	sleep "$ATTACH_GRACE"

	# end it the way a user ends an app: SIGTERM, and let the quit path run.
	# lldb's own `exited with status = 0` is the evidence, not the port's quit
	# seam marker: that line belongs to the port and may be renamed or dropped
	# someday, and a row that pins it would fail for a reason that has nothing to
	# do with the console this phase measures.
	local tpid graceful
	tpid=$(pgrep -f "$PORT_PATTERN" | head -1)
	[[ -n $tpid ]] && kill -TERM "$tpid" 2>/dev/null
	for i in $(seq 1 15); do
		kill -0 "$lpid" 2>/dev/null || break
		sleep 1
	done
	graceful=$(grep -c "exited with status = 0" "$raw")
	report "attached-quit-gracefully-$label" "$(( graceful > 0 ? 1 : 0 ))"
	kill -9 "$lpid" 2>/dev/null
	pkill -9 -P "$lpid" 2>/dev/null
	wait "$lpid" 2>/dev/null
	# anything still running is by definition not quitting; only this build
	# tree's own path is named
	pkill -9 -f "$PORT_PATTERN" 2>/dev/null
	sleep 1
	no_instances "attached/$label"
}

# ---------------------------------------------------------------------------
# step: console — what the launch prints, on both surfaces
# ---------------------------------------------------------------------------

console_of() {
	local label=$1 app=$2
	say "  $label ($(basename "$app")):"
	local o1 a1 p1 s1 u1 o2 a2 p2 s2 u2 lost unprefixed shapes

	# --- the plain launch ---------------------------------------------------
	boot_plain "$label" "$app"
	messages "$WORK/$label.plain.raw" "$WORK/$label.plain"
	unprefixed=$(grep -c "Textoryx\[" "$WORK/$label.plain.raw")
	lost=$(( unprefixed - $(wc -l < "$WORK/$label.plain") ))
	report "console-unprefixed-plain-$label" "$lost"
	read -r o1 a1 p1 s1 u1 <<< "$(classify "plain/$label" "$WORK/$label.plain")"
	report "console-own-plain-$label"         "$o1"
	report "console-appintents-plain-$label"  "$a1"
	report "console-previews-plain-$label"    "$p1"
	report "console-unexplained-plain-$label" "$u1"

	# --- the launch under a debugger, i.e. the console the user reads --------
	boot_attached "$label" "$app"
	messages "$WORK/$label.attached.raw" "$WORK/$label.attached"
	unprefixed=$(grep -c "Textoryx\[" "$WORK/$label.attached.raw")
	lost=$(( unprefixed - $(wc -l < "$WORK/$label.attached") ))
	report "console-unprefixed-attached-$label" "$lost"
	read -r o2 a2 p2 s2 u2 <<< "$(classify "attached/$label" "$WORK/$label.attached")"
	report "console-own-attached-$label"         "$o2"
	report_value "console-appintents-attached-$label" "$a2" "$(want_appintents)"
	report "console-previews-attached-$label"    "$p2"
	report "console-unexplained-attached-$label" "$u2"

	# the four shapes, not just the nine lines: a fifth shape would mean a
	# different failure wearing the same clothes.
	shapes=$(grep -E "${APPINTENTS[1]}|${APPINTENTS[2]}|${APPINTENTS[3]}|${APPINTENTS[4]}" \
		"$WORK/$label.attached" | sed -E 's/Error Domain.*//; s/, error: $//; s/: $//' \
		| sort -u | wc -l | tr -d ' ')
	report "console-appintents-shapes-attached-$label" "$shapes"

	say "    plain launch:    $o1 the port's own · $a1 AppIntents · $p1 injection · $u1 unexplained  (system: $s1)"
	say "    under debugger:  $o2 the port's own · $a2 AppIntents · $p2 injection · $u2 unexplained  (system: $s2)"
	say "    the system family is reported, not pinned: the task-name-port record came"
	say "    1 of 3 times and the persistence note depends on saved state left behind."
}

step_console() {
	say "--- console: the launch, read the way Xcode reads it"
	[[ -x "$BIN" ]] || { bad "console: no Debug build at $BIN — run xcodebuild first"; return; }
	console_of debug "$APP"
	if [[ -x "$APP_REL/Contents/MacOS/Textoryx" ]]; then
		console_of release "$APP_REL"
	else
		say "    Release bundle not built — its rows are not measured"
	fi
}

# ---------------------------------------------------------------------------
# step: reason — the explanation, re-read from the machine
# ---------------------------------------------------------------------------

want_appintents() {
	# The expectation follows the signature: a bundle with no team ID is refused
	# registration, a bundle that carries one must not be refused at all.
	if is_signed; then expect appintents-signed; else expect appintents-unsigned; fi
}

# is_signed — does the bundle under test carry a team ID? `codesign` prints
# `TeamIdentifier=not set` for an ad-hoc signature and nothing at all for an
# unsigned binary; neither can satisfy linkd's requiresValidatedBundle.
is_signed() { [[ $TEAMID != not-set && $TEAMID != unsigned ]] }

step_reason() {
	say "--- reason: why the nine lines are there, read from this launch"

	# 1. what the bundle's signature says
	report "bundle-team-id" "$TEAMID"

	# 2. the chain and the gate, from breakpoints on the way out
	if [[ ! -f "$PROBE" ]]; then
		bad "reason: $PROBE is missing — the chain and the gate cannot be measured"
		return
	fi
	local raw=$WORK/reason.attached.raw stream=$WORK/reason.stream
	rm -f "$raw" "$stream"
	( /usr/bin/log stream --style compact \
		--predicate 'eventMessage CONTAINS "Unable to get teamId" OR eventMessage CONTAINS "Rejecting invalid client"' \
		> "$stream" 2>&1 & )
	sleep 2
	boot_attached reason "$APP" \
		-o "command script import $PROBE" \
		-o "breakpoint set -S ln_isAppIntentsEnabled" \
		-o "breakpoint command add -F gate_probe.gate 1" \
		-o "breakpoint set -n xpc_connection_create_mach_service" \
		-o "breakpoint command add -F gate_probe.mach_create 2"
	pkill -f "/usr/bin/log stream"; sleep 1

	# linkd's own refusal, in the same run as the lines it explains
	local refusal
	refusal=$(grep -c "Unable to get teamId from org.textoryx.macos" "$stream")
	if (( refusal > 0 )); then
		report "linkd-refusal-seen" 1
		say "    linkd: $(grep -o 'Unable to get teamId from [A-Za-z0-9._-]*' "$stream" | head -1)"
		say "     and $(grep -c 'Rejecting invalid client' "$stream") record(s) of its refusal, in this same run"
	else
		report "linkd-refusal-seen" 0
		say "    linkd wrote no refusal for this bundle id in this run"
	fi

	# the frames that created the connection: libxpc's create, LinkServices'
	# accessor, and the two AppIntents frames — a complete path with no gap, so
	# whatever is not in it was not on it
	local frames
	frames=$(sed -n '/^CHAIN /,$p' "$raw" | grep -cE "xpc_connection_create_mach_service|ln_applicationServiceWithError|LNProcessInstanceRegistryClient")
	report "chain-frames-named" "$frames"
	sed -n '/^CHAIN /,/^$/p' "$raw" | head -8 | sed 's/^/        /'

	# The gate is set before the launch and cannot be resolved then — LinkMetadata
	# is not in the process yet — so lldb reports it live later, by itself, in the
	# line this reads. That line is the difference between "the gate was consulted
	# zero times" and "the breakpoint was never anywhere".
	local live
	live=$(sed -nE 's/^([0-9]+) locations added to breakpoint 1$/\1/p' "$raw" | head -1)
	report "ls-gate-live" "${live:-0}"
	if [[ ${live:-0} == 0 ]]; then
		say "    the gate breakpoint never resolved, so the count below describes nothing."
		say "    This is the failure mode that made an earlier version of this check"
		say "    report a zero that was really a missing symbol."
	fi

	# and the negative result, counted against those live breakpoints
	local gates
	gates=$(grep -c "^GATE consulted:" "$raw")
	report "ls-gate-consulted" "$gates"
	if (( gates > 0 )); then
		say "    the gate IS consulted now — a bundle-side opt-out may exist after all,"
		say "    so the conclusion in README.md needs re-testing, not re-pinning."
	fi
}

# ---------------------------------------------------------------------------
# step: suite — the three suites, unchanged totals
# ---------------------------------------------------------------------------

step_suite() {
	say "--- suite: the three suites, unchanged totals"
	local log=$WORK/suite.log cfg=$WORK/cfg-suite inst=$WORK/inst-suite
	rm -rf "$cfg" "$inst"; mkdir -p "$cfg" "$inst"
	rm -f "$log"
	# The suite is the ONE launch here that must start from the repository, and
	# the reason is not cosmetic: NppSelfTest.cpp opens
	# Resources/localization/english.xml through a path relative to the cwd and
	# *skips* its four english.xml checks when that open fails, so a suite run
	# from anywhere else reports 195 and calls it a pass. Phase 91 documents the
	# same contract (qa/phase91/run.sh, preflight).
	#
	# PWD is exported because the port reads its startup directory while it loads
	# (Parameters.cpp:374-378) and macOS guards that read when the directory is
	# inside ~/Desktop — see LAUNCH_CWD. Darwin's getcwd() answers from $PWD when
	# $PWD agrees with the real cwd, and only opens the directory when it has to,
	# so a correct PWD keeps the value the reference would have had and leaves the
	# privacy dialog unasked.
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
		cp "$log" "$WORK/suite-died.log" 2>/dev/null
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

	# Pinned. Phase 92 changes no code, so a total that moved would mean the
	# measurement itself disturbed something. The three p45 key-window checks can
	# fail a run in which the app never became active — that is the run's fault,
	# not the phase's; re-run rather than re-pin.
	local got_n
	# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
	# they belong to the baseline rather than to a corpus, and every harness here took
	# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
	local -a want=(199 159 3460)
	for i in 1 2 3; do
		got_n=$(grep "self-test:" "$log" | sed -n "${i}p" | sed -nE 's/.*ALL ([0-9]+) checks.*/\1/p')
		[[ $got_n == ${want[$i]} ]] \
			|| bad "suite: suite $i reported '$got_n', expected ${want[$i]} — Phase 92 changes no code"
	done
	say "    totals pinned: 199 / 159 / 3460"
	no_instances "suite"
}

# ---------------------------------------------------------------------------
# which steps to run
# ---------------------------------------------------------------------------

STEPS=("$@")
if [[ ${#STEPS[@]} == 0 ]]; then
	STEPS=("${ALL_STEPS[@]}")
elif [[ ${STEPS[1]} == "--list" ]]; then
	print -l "${ALL_STEPS[@]}"
	exit 0
fi
for s in "${STEPS[@]}"; do
	[[ " ${ALL_STEPS[*]} " == *" $s "* ]] || { say "unknown step '$s' — try: ${ALL_STEPS[*]}"; exit 2; }
done

# ---------------------------------------------------------------------------
# the witnesses, and the signing state the expectations follow
# ---------------------------------------------------------------------------

TEAMID=$(codesign -dvv "$APP" 2>&1 | sed -nE 's/^TeamIdentifier=//p' | head -1 | tr ' ' '-')
[[ -n $TEAMID ]] || TEAMID=unsigned

DOCK_BEFORE=$(dock_count)
say "Dock before: $DOCK_BEFORE of our tiles"
say "bundle under test: $(basename "$APP"), TeamIdentifier=$TEAMID → the AppIntents expectation is $(want_appintents)"

mkdir -p "$OUT" "$WORK"
snapshot_real_tree "$TREE_BEFORE"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"
say "user's config.xml: $(md5 -q "$USERDIR_REAL/config.xml" 2>/dev/null)"
say "user's session.xml: $(cat "$SESSION_BEFORE")"

for s in $STEPS; do
	case $s in
		console) step_console ;;
		reason)  step_reason ;;
		suite)   step_suite ;;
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

no_instances "the end of the run"

if (( fail == 0 )); then
	say ""
	say "Phase 92 QA: all ${#STEPS[@]} step(s) green — the console a debugger shows is"
	say "the port's own lines plus the refused-registration family, and nothing else."
else
	say ""
	say "Phase 92 QA: $fail check(s) failed"
fi
exit $(( fail > 0 ))
