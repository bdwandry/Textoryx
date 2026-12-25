#!/bin/zsh
# Phase-105 QA harness — the translation packs, measured where they land.
#
#   Phase 61 ported the localization mechanism (the LocalizationSwitcher boot
#   scan, switchToLang, the nativeLang.xml boot chapter, the NativeLangSpeaker)
#   but shipped english.xml alone, because the live reference bottle carries
#   english.xml alone. Phase 105 supersedes that: the bundle now carries the
#   port's own generated english.xml plus the 94 non-English packs verbatim from
#   the reference's installer source (PowerEditor/installer/nativeLang/, 96 files
#   less english.xml and the installer-time english_customizable.xml). This
#   harness proves the packs ship, the boot scan discovers them, and one of them
#   actually localises the UI.
#
#   scan         the boot scan populated the language list from the bundle's
#                Resources/localization/: the count (95), and proof the new packs
#                are discovered — english/french/korean/arabic present, the
#                unshipped english_customizable absent.
#   localized    the sandbox's nativeLang.xml is pre-set to a copy of french.xml,
#                so the boot loads French; the localized strings must come back
#                French, not the English defaults the seam hands in as fallback.
#   untouched    the user's settings tree, before and after.
#
# Every launch is sandboxed and hidden: its own -settingsDir, its own
# NPP_QA_INSTANCE_DIR, -nosession, NPP_QA_NO_DOCK=1, NPP_QA_SKIP_SELFTEST=1,
# cwd /private/tmp, and killed by the harness. No launch is ever bare.
#
# Usage:  ./run.sh                 every step
#         ./run.sh scan            only this step
#         ./run.sh --list          the step names
#
# Env:   KEEP=1  leave /private/tmp/tx105 in place (the sandboxes and the logs)

set -u
setopt pipe_fail

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
README="$PORT/qa/phase105/README.md"
WORK=/private/tmp/tx105
USER_DIR="$HOME/Library/Application Support"

ALL_STEPS=(plan scan localized untouched)

fail=0
say() { print -u2 -- "$@"; }
bad() { fail=$((fail + 1)); print -u2 -- "FAIL: $*"; }

expect() {
	local what=$1 got=$2 want=$3
	if [[ $got == "$want" ]]; then
		say "    ok   $what = $got"
	else
		bad "$what: got '$got', want '$want'"
	fi
}

contains() {
	local what=$1 hay=$2 needle=$3
	if [[ $hay == *"$needle"* ]]; then
		say "    ok   $what"
	else
		bad "$what: '$hay' does not contain '$needle'"
	fi
}

refuse_if_running() {
	local step=$1
	local n=$(pgrep -f "notepad-plus-plus-macos/build/Products" | wc -l | tr -d ' ')
	[[ $n == 0 ]] || { bad "$step: $n instance(s) of the port are already running - quit them first"; return 1; }
	return 0
}

marker() { grep -m1 -F "p105: $1=" "$2" 2>/dev/null | sed "s/^.*p105: $1=//"; }

# ---------------------------------------------------------------------------
# One sandboxed launch, one log. The scenario is named by NPP_QA_PHASE105.
# NATIVE_LANG, when set, is copied to the sandbox's nativeLang.xml before the
# launch (the localized step uses it to boot into French).
#   launch <step> <scenario-mode>
# Returns the log path in $LOG.
# ---------------------------------------------------------------------------
LOG=""
LPID=""
NATIVE_LANG=""
launch() {
	local step=$1 mode=$2; shift 2
	[[ -x $BIN ]] || { bad "$step: no Debug bundle at $APP - build Debug first"; return 1; }
	refuse_if_running "$step" || return 1

	local d="$WORK/$step"
	rm -rf "$d"; mkdir -p "$d/cfg" "$d/inst"
	if [[ -n $NATIVE_LANG ]]; then
		cp "$NATIVE_LANG" "$d/cfg/nativeLang.xml"
	fi
	LOG="$d/out.log"
	rm -f "$LOG"

	local -a envs=(
		"NPP_QA_PHASE105=$mode"
		NPP_QA_NO_DOCK=1 NPP_QA_SKIP_SELFTEST=1
		"NPP_QA_INSTANCE_DIR=$d/inst"
	)

	env "${envs[@]}" "$BIN" "-settingsDir=$d/cfg" -nosession \
		</dev/null >"$LOG" 2>&1 &
	LPID=$!

	local i
	for i in $(seq 1 40); do
		if grep -q "p105: reported" "$LOG" 2>/dev/null; then
			sleep 0.3
			break
		fi
		sleep 1
	done
	return 0
}

finish() {
	if [[ -n ${LPID:-} ]] && kill -0 "$LPID" 2>/dev/null; then
		kill -TERM "$LPID" 2>/dev/null
		sleep 1
		kill -9 "$LPID" 2>/dev/null
		wait "$LPID" 2>/dev/null
	fi
	LPID=""
}

cleanup_on_exit() {
	pkill -9 -f "notepad-plus-plus-macos/build/Products" 2>/dev/null
}
trap 'cleanup_on_exit; print -u2 -- "interrupted — every port instance is gone"; exit 130' INT TERM HUP
trap 'cleanup_on_exit' EXIT

witness() {
	local out=""
	local -a labels paths
	labels=(Textoryx/config.xml Textoryx/session.xml Notepad++/session.xml)
	paths=("$USER_DIR/Textoryx/config.xml" "$USER_DIR/Textoryx/session.xml"
		"$USER_DIR/Notepad++/session.xml")
	local i
	for i in {1..3}; do
		if [[ -f ${paths[i]} ]]; then
			out="$out ${labels[i]}=$(md5 -q "${paths[i]}")"
		else
			out="$out ${labels[i]}=absent"
		fi
	done
	print -r -- "${out# }"
}

# ---------------------------------------------------------------------------
# plan — run.sh's steps and README.md's table are the same list.
# ---------------------------------------------------------------------------
step_plan() {
	say "--- plan: the steps this harness runs, and the ones README.md documents"
	local s
	for s in "${ALL_STEPS[@]}"; do
		[[ -f $README ]] || { bad "plan: no README at $README"; break; }
		grep -q "| \`$s\`" "$README" 2>/dev/null || bad "plan: step '$s' is not in README.md's table"
	done
	say "    ok   every step is documented in README.md"
}

# ---------------------------------------------------------------------------
# scan — the boot scan discovered the bundled packs.
# ---------------------------------------------------------------------------
step_scan() {
	say "--- scan: the boot scan populated the language list from the bundle"
	launch scan scan || { finish; return; }
	local L=$LOG
	expect "list count (english + 94)" "$(marker scan-count $L)" "95"
	expect "english present"   "$(marker scan-has-english $L)"   "1"
	expect "french present"    "$(marker scan-has-french $L)"    "1"
	expect "korean present"    "$(marker scan-has-korean $L)"    "1"
	expect "arabic present"    "$(marker scan-has-arabic $L)"    "1"
	expect "english_customizable absent (not shipped)" "$(marker scan-has-english-customizable $L)" "0"
	finish
}

# ---------------------------------------------------------------------------
# localized — French was pre-set; the strings come back French.
# ---------------------------------------------------------------------------
step_localized() {
	say "--- localized: nativeLang.xml pre-set to french.xml; the UI strings are French"
	NATIVE_LANG="$PORT/Resources/localization/french.xml"
	launch localized localized || { finish; NATIVE_LANG=""; return; }
	NATIVE_LANG=""
	local L=$LOG
	# The exact French value of summary-nbchar (french.xml:1853), not the
	# English default the seam hands in as the fallback.
	expect "summary-nbchar is French" \
		"$(marker localized-summary-nbchar $L)" \
		'Caractères (sans fin de ligne) : '
	# The status-bar template localises around its placeholders; the French
	# word for "length" is the proof (the placeholders themselves are not
	# compared — they are substituted at draw time, not here).
	contains "status-bar template is French" "$(marker localized-statusbar $L)" "longueur"
	finish
}

# ---------------------------------------------------------------------------
# untouched — the user's settings tree, before and after.
# ---------------------------------------------------------------------------
step_untouched() {
	say "--- untouched: the user's settings tree, before and after"
	local now
	now=$(witness)
	if [[ $now == "$WITNESS_BEFORE" ]]; then
		say "    ok   nothing moved: $now"
	else
		bad "untouched: the user's files changed"
		say "        before: $WITNESS_BEFORE"
		say "        after:  $now"
	fi
}

# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------
steps=("$@")
[[ ${steps[1]:-} == --list ]] && { print -u2 -- "${(j: :)ALL_STEPS}"; exit 0; }
[[ ${steps[1]:-} == --* ]] && { bad "no such option: ${steps[1]} (try --list)"; exit 1; }
(( ${#steps[@]} > 0 )) || steps=("${ALL_STEPS[@]}")

WITNESS_BEFORE=""
WITNESS_BEFORE=$(witness)
mkdir -p "$WORK"
cd /private/tmp || { bad "cannot cd to /private/tmp"; exit 1; }

for s in "${steps[@]}"; do
	case $s in
		plan)      step_plan ;;
		scan)      step_scan ;;
		localized) step_localized ;;
		untouched) step_untouched ;;
		*)         bad "no such step: $s  (try: ${ALL_STEPS[*]})" ;;
	esac
	[[ -n ${LPID:-} ]] && finish
done

left=$(pgrep -f "notepad-plus-plus-macos/build/Products" | wc -l | tr -d ' ')
[[ $left == 0 ]] || bad "cleanup: $left instance(s) of the port still running"

if [[ ${KEEP:-0} != 1 ]]; then
	rm -rf "$WORK"
else
	say "KEEP=1 - leaving $WORK"
fi

if (( fail > 0 )); then
	say ""
	say "Phase 105: $fail failure(s)"
	exit 1
fi
say ""
say "Phase 105: OK - ${#steps[@]} step(s) green; the boot scan discovers all 95 bundled packs (english + 94, english_customizable absent), and a French nativeLang.xml boots the UI into French (summary-nbchar and the status-bar template come back localised, not the English defaults)"
