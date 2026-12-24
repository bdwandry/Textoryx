#!/bin/zsh
# Phase-102 QA harness — the ghost-typing easter eggs, measured at the place
# each one can actually be seen.
#
#   The owner's report: type a name (the reference's trigger is "random", in
#   any case), highlight it, "?" ▸ "About Notepad++", and the
#   port should open a new tab and type a quote, the way Windows does. It did
#   not: the whole quote mechanism (Notepad_plus.cpp:8039-8686 — the 281-row
#   table, getQuoteIndexFrom, the player thread, the troller, the IDM_ABOUT
#   selection road, the -qn/-qt/-qf/-qSpeed boot roads) was absent, and the
#   ledger carried it as a Tier-4 "no counterpart" row (PLATFORM_MAPPING.md:60).
#
# Each road needs a different kind of proof, because each fails somewhere
# different:
#
#   lookup    the table and the lookup are pure data — the proof is the
#             reference's own facts read back out of the port: 281 rows, the
#             case-insensitive match, "random"'s range, the -2 sentinel, the
#             #103 the table skips, the one speedOfLight row, the trolling
#             constants. A seam runs them in-app (NPP_QA_PHASE102=lookup) and
#             reports one line per fact plus a failures count.
#
#   boot-*    -qn / -qt / -qf are consumed at boot (Notepad_plus_Window.cpp:
#             361-417). The proof is the document the player types into, dumped
#             by the player (NPP_QA_PHASE102_DIR) and read back byte-for-byte —
#             the quote text, the author suffix rule (typed for a named row,
#             silent for the boot roads' "Anonymous #999"), the -qSpeed mapping
#             (1/2/3 → slow/rapid/speedOfLight, and only on -qt/-qf, exactly as
#             the reference reads it), and the -l language flowing to the buffer.
#
#   about-*   the IDM_ABOUT selection road (NppCommands.cpp:3749-3789). The
#             proof is which road the command took (the dispatcher's about-path
#             marker) plus what it did: a new tab and a typed quote, the About
#             panel for an unknown name, nothing for "Get them all!!!" (the
#             reference's empty showAllQuotes), and nothing at all — no typing,
#             no dialog — when noEasterEggs.xml is present (the reference
#             returns unconditionally, :3775-3782).
#
#   cancel    the player's buffer-switch abort (:8468-8470). The quote starts,
#             the view is switched to another buffer before the first character
#             lands, and the player's own check must stop it at zero characters.
#
#   troll     the troll action (:8326-8597). NPP_QA_PHASE102_TROLL makes the
#             first qualifying character take the 1/30 draw deterministically;
#             the proof is that the troll text is typed AND deleted (all four
#             deletion methods end clean) and the dumped document comes back as
#             the bare quote.
#
# Every launch is sandboxed and hidden: its own -settingsDir, its own
# NPP_QA_INSTANCE_DIR, -nosession, NPP_QA_NO_DOCK=1, NPP_QA_SKIP_SELFTEST=1,
# cwd /private/tmp, and killed by the harness. NPP_QA_PHASE102_QUICK collapses
# the per-character delays to zero so a quote finishes in well under a second —
# the transport of the timing, never its shape (same draws, tables and order).
#
# Usage:  ./run.sh                 every step
#         ./run.sh lookup boot-qn  only these steps
#         ./run.sh --list          the step names
#
# Env:   KEEP=1  leave /private/tmp/tx102 in place (the sandboxes and the logs)

set -u
setopt pipe_fail

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
README="$PORT/qa/phase102/README.md"
WORK=/private/tmp/tx102
USER_DIR="$HOME/Library/Application Support"

ALL_STEPS=(plan lookup boot-qn boot-qt boot-qf speed about-quote about-dialog
           about-all about-suppressed cancel troll untouched)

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

refuse_if_running() {
	local step=$1
	local n=$(pgrep -f "notepad-plus-plus-macos/build/Products" | wc -l | tr -d ' ')
	[[ $n == 0 ]] || { bad "$step: $n instance(s) of the port are already running - quit them first"; return 1; }
	return 0
}

# The seam's answer for one key, from a run log. -F because marker names are
# literal and some carry a regex metacharacter (lookup-notepad++): under -E the
# `++` is a quantifier and the line never matches. sed's BRE keeps `+` literal.
marker() { grep -m1 -F "p102: $1=" "$2" 2>/dev/null | sed "s/^.*p102: $1=//"; }

# ---------------------------------------------------------------------------
# One sandboxed launch, one log. The scenario is named by NPP_QA_PHASE102; the
# player's dumps land in NPP_QA_PHASE102_DIR. Returns the log path in $LOG.
#   launch <step> <scenario-mode> [extra env KEY=VAL ...] -- [app args ...]
# ---------------------------------------------------------------------------
LOG=""
LPID=""
launch() {
	local step=$1 mode=$2; shift 2
	[[ -x $BIN ]] || { bad "$step: no Debug bundle at $APP - build Debug first"; return 1; }
	refuse_if_running "$step" || return 1

	local d="$WORK/$step"
	rm -rf "$d"; mkdir -p "$d/cfg" "$d/inst" "$d/files"
	LOG="$d/out.log"
	rm -f "$LOG"

	local -a envs=(
		"NPP_QA_PHASE102=$mode"
		"NPP_QA_PHASE102_QUICK=1"
		"NPP_QA_PHASE102_DIR=$d/files"
		NPP_QA_NO_DOCK=1 NPP_QA_SKIP_SELFTEST=1
		"NPP_QA_INSTANCE_DIR=$d/inst"
	)
	# extra env pairs up to a bare "--"
	local -a appargs=()
	local seen_sep=0
	for a in "$@"; do
		if [[ $a == "--" ]]; then seen_sep=1; continue; fi
		if (( seen_sep == 0 )); then envs+=("$a"); else appargs+=("$a"); fi
	done

	env "${envs[@]}" "$BIN" "-settingsDir=$d/cfg" -nosession "${appargs[@]}" \
		</dev/null >"$LOG" 2>&1 &
	LPID=$!

	# Wait for the scenario to finish: the in-app scenarios end at "reported",
	# the boot quotes at the player's done/abort. Either ends the wait.
	local i
	for i in $(seq 1 40); do
		if grep -q "p102: reported\|p102: quote-done\|p102: quote-aborted" "$LOG" 2>/dev/null; then
			sleep 0.4   # let the trailing async markers (about-tabs) land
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

# The document the player dumped for this launch ("" when there is none).
dumped_doc() {
	local d="$WORK/$1/files"
	local f
	for f in "$d"/*-done.txt; do
		[[ -f $f ]] && { cat "$f"; return; }
	done
	for f in "$d"/*-aborted-at-*.txt; do
		[[ -f $f ]] && { cat "$f"; return; }
	done
	echo ""
}

# ---------------------------------------------------------------------------
# plan — run.sh's steps and README.md's table are the same list.
# ---------------------------------------------------------------------------
step_plan() {
	say "--- plan: the steps this harness runs, and the ones README.md documents"
	local -a documented
	documented=(${(f)"$(awk -F'|' '/^\| `[a-z-]+` \|/ {gsub(/[` |]/, "", $2); if ($2 != "") print $2}' \
		"$README" 2>/dev/null)"})
	if [[ ${#documented[@]} == 0 ]]; then
		bad "plan: README.md documents no steps in the \`| step |\` table this step reads"
		return
	fi
	local -a missing extra
	for s in "${ALL_STEPS[@]}"; do
		[[ -n ${documented[(r)$s]} ]] || missing="$missing $s"
	done
	for s in "${documented[@]}"; do
		[[ " ${ALL_STEPS[*]} " == *" $s "* ]] || extra="$extra $s"
	done
	[[ -n $missing ]] && bad "plan: run.sh runs step(s)$missing that README.md does not document"
	[[ -n $extra ]] && bad "plan: README.md documents step(s)$extra that run.sh does not run"
	[[ -z $missing && -z $extra ]] && say "    ${#ALL_STEPS[@]} steps, every one documented in README.md"
}

# ---------------------------------------------------------------------------
# lookup — the table and the lookup, against the reference's own facts.
# ---------------------------------------------------------------------------
step_lookup() {
	say "--- lookup: 281 rows, the case-insensitive match, the sentinels, the constants"
	launch lookup lookup || { finish; return; }
	local L=$LOG
	expect "failures" "$(marker lookup-failures $L)" "0"
	expect "count" "$(marker lookup-count $L)" "281"
	expect "notepad++" "$(marker lookup-notepad++ $L)" "0"
	expect "notepad++-lower" "$(marker lookup-notepad++-lower $L)" "0"
	expect "notepad++-upper" "$(marker lookup-notepad++-upper $L)" "0"
	expect "get-them-all" "$(marker lookup-get-them-all $L)" "-2"
	expect "notaquote" "$(marker lookup-notaquote $L)" "-1"
	expect "anonymous-103" "$(marker lookup-anonymous-103 $L)" "-1"
	expect "null" "$(marker lookup-null $L)" "-1"
	expect "row0-quoter" "$(marker lookup-row0-quoter $L)" "Notepad++"
	expect "last-quoter" "$(marker lookup-last-quoter $L)" "#JeSuisCharlie"
	expect "speedoflight-count" "$(marker lookup-speedoflight-count $L)" "1"
	expect "speedoflight-quoter" "$(marker lookup-speedoflight-quoter $L)" "Space Invaders"
	expect "trolltext-count" "$(marker lookup-trolltext-count $L)" "5"
	expect "trolling-slots" "$(marker lookup-trolling-slots $L)" "1"
	expect "rows-bad-encoding" "$(marker lookup-rows-bad-encoding $L)" "0"
	expect "rows-bad-lang" "$(marker lookup-rows-bad-lang $L)" "0"
	finish
}

# ---------------------------------------------------------------------------
# boot-qn — a named row types with its author suffix.
# ---------------------------------------------------------------------------
step_boot_qn() {
	say "--- boot-qn: -qn=Notepad++ types the row and the '- Notepad++' suffix"
	launch boot-qn 1 -- "-qn=Notepad++" || { finish; return; }
	local L=$LOG
	expect "quote-start" "$(grep -c 'p102: quote-start' $L | tr -d ' ')" "1"
	expect "speed" "$(marker quote-speed $L)" "1"
	expect "trolling" "$(marker quote-trolling $L)" "1"
	expect "done" "$(grep -c 'p102: quote-done' $L | tr -d ' ')" "1"
	expect "doc" "$(dumped_doc boot-qn)" "The creation of Notepad++ is due to my need for a decent editor to edit the source code of Notepad++
- Notepad++"
	finish
}

# ---------------------------------------------------------------------------
# boot-qt — a command-line quote types with no author suffix.
# ---------------------------------------------------------------------------
step_boot_qt() {
	say "--- boot-qt: -qt types the text, the 'Anonymous #999' author stays silent"
	launch boot-qt 1 -- "-qt=Hello from the command line" || { finish; return; }
	local L=$LOG
	expect "done" "$(grep -c 'p102: quote-done' $L | tr -d ' ')" "1"
	expect "trolling" "$(marker quote-trolling $L)" "0"
	expect "doc" "$(dumped_doc boot-qt)" "Hello from the command line"
	finish
}

# ---------------------------------------------------------------------------
# boot-qf — a file's content types.
# ---------------------------------------------------------------------------
step_boot_qf() {
	say "--- boot-qf: -qf types the file's content"
	printf 'Quote from a file.\nSecond line.' > "$WORK/qf_content.txt" 2>/dev/null || {
		mkdir -p "$WORK"; printf 'Quote from a file.\nSecond line.' > "$WORK/qf_content.txt"; }
	launch boot-qf 1 -- "-qf=$WORK/qf_content.txt" || { finish; return; }
	expect "done" "$(grep -c 'p102: quote-done' $LOG | tr -d ' ')" "1"
	expect "doc" "$(dumped_doc boot-qf)" "Quote from a file.
Second line."
	finish
}

# ---------------------------------------------------------------------------
# speed — -qSpeed 1/2/3 map to slow/rapid/speedOfLight, on -qt only.
# ---------------------------------------------------------------------------
step_speed() {
	say "--- speed: -qSpeed1/2/3 → 0/1/2, and -qn keeps the row's own speed"
	launch speed1 1 -- "-qt=hello" "-qSpeed1" || { finish; return; }
	expect "qSpeed1" "$(marker quote-speed $LOG)" "0"
	finish
	launch speed2 1 -- "-qt=hello" "-qSpeed2" || { finish; return; }
	expect "qSpeed2" "$(marker quote-speed $LOG)" "1"
	finish
	launch speed3 1 -- "-qt=hello" "-qSpeed3" || { finish; return; }
	expect "qSpeed3" "$(marker quote-speed $LOG)" "2"
	finish
	# -qn ignores -qSpeed: the row's speed (rapid) wins, as the reference reads it.
	launch speedqn 1 -- "-qn=Notepad++" "-qSpeed3" || { finish; return; }
	expect "qn-ignores-qSpeed" "$(marker quote-speed $LOG)" "1"
	finish
}

# ---------------------------------------------------------------------------
# about-quote — a selection naming a quote opens a new tab and types it.
# ---------------------------------------------------------------------------
step_about_quote() {
	say "--- about-quote: select 'Notepad++', About, and a new tab types the quote"
	launch about-quote about-quote || { finish; return; }
	local L=$LOG
	expect "path" "$(marker about-path $L)" "quote"
	expect "index" "$(marker about-index $L)" "0"
	expect "tabs" "$(marker about-tabs $L)" "1->2"
	expect "done" "$(grep -c 'p102: quote-done' $L | tr -d ' ')" "1"
	expect "doc" "$(dumped_doc about-quote)" "The creation of Notepad++ is due to my need for a decent editor to edit the source code of Notepad++
- Notepad++"
	finish
}

# ---------------------------------------------------------------------------
# about-dialog — an unknown selection opens the About panel, types nothing.
# ---------------------------------------------------------------------------
step_about_dialog() {
	say "--- about-dialog: select 'NotAQuote', About, and the panel is the answer"
	launch about-dialog about-dialog || { finish; return; }
	local L=$LOG
	expect "path" "$(marker about-path $L)" "dialog"
	expect "no-quote" "$(grep -c 'p102: quote-start' $L | tr -d ' ')" "0"
	finish
}

# ---------------------------------------------------------------------------
# about-all — "Get them all!!!" is the reference's empty showAllQuotes.
# ---------------------------------------------------------------------------
step_about_all() {
	say "--- about-all: 'Get them all!!!' does nothing visible, as the reference's empty body"
	launch about-all about-all || { finish; return; }
	local L=$LOG
	expect "path" "$(marker about-path $L)" "all"
	expect "no-quote" "$(grep -c 'p102: quote-start' $L | tr -d ' ')" "0"
	expect "tabs" "$(marker about-tabs $L)" "1->1"
	finish
}

# ---------------------------------------------------------------------------
# about-suppressed — noEasterEggs.xml suppresses the typing but not the return.
# ---------------------------------------------------------------------------
step_about_suppressed() {
	say "--- about-suppressed: noEasterEggs.xml present, a known name does nothing at all"
	# The marker must exist before the launch reads it, and launch() wipes its
	# sandbox, so this step builds its own sandbox and plants the marker first.
	[[ -x $BIN ]] || { bad "about-suppressed: no Debug bundle at $APP - build Debug first"; return; }
	refuse_if_running about-suppressed || return 1
	local d="$WORK/about-suppressed"
	rm -rf "$d"; mkdir -p "$d/cfg" "$d/inst" "$d/files"
	printf '<?xml version="1.0"?>\n<NoEasterEggs/>\n' > "$d/cfg/noEasterEggs.xml"
	env NPP_QA_PHASE102=about-suppressed NPP_QA_PHASE102_QUICK=1 \
		NPP_QA_PHASE102_DIR="$d/files" NPP_QA_NO_DOCK=1 NPP_QA_SKIP_SELFTEST=1 \
		NPP_QA_INSTANCE_DIR="$d/inst" \
		"$BIN" "-settingsDir=$d/cfg" -nosession </dev/null >"$d/out.log" 2>&1 &
	LPID=$!
	local i
	for i in $(seq 1 40); do
		grep -q "p102: about-tabs=" "$d/out.log" 2>/dev/null && { sleep 0.4; break; }
		sleep 1
	done
	local L="$d/out.log"
	# The lookup still succeeded (the road was the quote road), but the marker
	# stopped the typing AND the reference's unconditional return stopped the
	# dialog too: no quote-start, no new tab.
	expect "path" "$(marker about-path $L)" "quote"
	expect "no-typing" "$(grep -c 'p102: quote-start' $L | tr -d ' ')" "0"
	expect "tabs" "$(marker about-tabs $L)" "1->1"
	finish
}

# ---------------------------------------------------------------------------
# cancel — the buffer-switch abort stops the player at zero characters.
# ---------------------------------------------------------------------------
step_cancel() {
	say "--- cancel: the view switches away before the first character; the player stops"
	launch cancel cancel || { finish; return; }
	local L=$LOG
	expect "aborted" "$(grep -c 'p102: quote-aborted' $L | tr -d ' ')" "1"
	# at=0 is the proof: the player's own buffer check (:8468-8470) fired
	# before it appended the quote's first character, so the typed-into
	# document holds nothing. (The dump this launch writes is the document the
	# view was switched TO, not the abandoned quote document — the marker, not
	# the dump, is the cancel road's evidence.)
	expect "at" "$(marker quote-aborted-at $L)" "0"
	finish
}

# ---------------------------------------------------------------------------
# troll — the troll action types and deletes; the document comes back clean.
# ---------------------------------------------------------------------------
step_troll() {
	say "--- troll: the forced troll action types a troll text, deletes it, leaves the bare quote"
	rm -rf "$WORK/troll"; mkdir -p "$WORK/troll/cfg" "$WORK/troll/inst" "$WORK/troll/files"
	env NPP_QA_PHASE102=troll NPP_QA_PHASE102_TROLL=1 NPP_QA_PHASE102_QUICK=1 \
		NPP_QA_PHASE102_DIR="$WORK/troll/files" NPP_QA_NO_DOCK=1 NPP_QA_SKIP_SELFTEST=1 \
		NPP_QA_INSTANCE_DIR="$WORK/troll/inst" \
		"$BIN" "-settingsDir=$WORK/troll/cfg" -nosession </dev/null >"$WORK/troll/out.log" 2>&1 &
	LPID=$!
	local i
	for i in $(seq 1 40); do
		grep -q "p102: quote-done\|p102: quote-aborted" "$WORK/troll/out.log" 2>/dev/null && { sleep 0.4; break; }
		sleep 1
	done
	local L="$WORK/troll/out.log"
	expect "fired" "$(grep -c 'p102: troll-fired' $L | tr -d ' ')" "1"
	expect "delete" "$(grep -c 'p102: troll-delete' $L | tr -d ' ')" "1"
	expect "done" "$(grep -c 'p102: quote-done' $L | tr -d ' ')" "1"
	# the document is the bare quote + suffix — no troll text survives any of the
	# four deletion methods.
	expect "doc" "$(cat "$WORK/troll/files"/*-done.txt 2>/dev/null)" "The creation of Notepad++ is due to my need for a decent editor to edit the source code of Notepad++
- Notepad++"
	finish
}

# ---------------------------------------------------------------------------
# untouched — the owner's machine, byte-for-byte the same as it was found.
# ---------------------------------------------------------------------------
WITNESS_BEFORE=""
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
if [[ ${steps[1]:-} == --list ]]; then
	print -r -- "${ALL_STEPS[@]}"
	exit 0
fi
[[ ${steps[1]:-} == --* ]] && { bad "no such option: ${steps[1]} (try --list)"; exit 1; }
(( ${#steps[@]} > 0 )) || steps=("${ALL_STEPS[@]}")

WITNESS_BEFORE=$(witness)
mkdir -p "$WORK"
cd /private/tmp || { bad "cannot cd to /private/tmp"; exit 1; }

for s in "${steps[@]}"; do
	case $s in
		plan)             step_plan ;;
		lookup)           step_lookup ;;
		boot-qn)          step_boot_qn ;;
		boot-qt)          step_boot_qt ;;
		boot-qf)          step_boot_qf ;;
		speed)            step_speed ;;
		about-quote)      step_about_quote ;;
		about-dialog)     step_about_dialog ;;
		about-all)        step_about_all ;;
		about-suppressed) step_about_suppressed ;;
		cancel)           step_cancel ;;
		troll)            step_troll ;;
		untouched)        step_untouched ;;
		*)                bad "no such step: $s  (try: ${ALL_STEPS[*]})" ;;
	esac
	# No instance may outlive a step, whichever one returned early.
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
	say "Phase 102: $fail failure(s)"
	exit 1
fi
say ""
say "Phase 102: OK - ${#steps[@]} step(s) green; the 281-row table and the case-insensitive lookup read back fact for fact, -qn/-qt/-qf type the document the reference would (suffix for a named row, silence for Anonymous #999, -qSpeed on the user-quote roads only), the About selection road opens a new tab and types for a known name and the panel for an unknown one, noEasterEggs.xml suppresses both, the buffer-switch abort stops the player, and the forced troll types and deletes clean"
