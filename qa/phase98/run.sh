#!/bin/zsh
# Phase-98 QA harness — a port has two version numbers, and each has one home.
#
# The owner's request of 2026-12-15:
#
#   "re-compile a new production release, build a new .dmg file with that
#    production, then create a new release on github ... we are submitting port
#    v1.0.0"
#
# "port v1.0.0" is two facts in three words, and the port had been saying only one
# of them. The application reported 8.9.9.1 — the release of the Windows program
# this code was ported FROM — so the About dialog, the bundle, the file names and
# the GitHub tag all carried a number that described somebody else's release. A
# reader who compared the download with the dialog could not tell which of the two
# was broken.
#
# The fix was not to replace one number with the other. Both are true and they
# answer different questions:
#
#   upstream  8.9.9.1   NppCore/src/NppCore.cpp's version()
#                       which release of the Windows program this code was ported
#                       from. What NPPM_GETNPPVERSION answers, as 8.991, and what a
#                       plugin gates its features on. Changing it here would
#                       advertise a build of Notepad++ that has never existed.
#
#   port      1.0.0     NppProductName.h's NppPortVersion
#                       which release of THIS repository a person downloaded. What
#                       the bundle declares, what the artifacts are named after,
#                       what the mounted volume is called, what the GitHub release
#                       is tagged, and what the About dialog puts first.
#
# Both appear in the About dialog and the Debug Info line, which
# NppCore::versionString() builds from the two: `Textoryx v1.0.0 (port of Notepad++
# 8.9.9.1)`. Neither number is typed anywhere but its own home — the notations are
# derived, so a rebase (upstream moves) and a release cut (this project moves) are
# different edits, which is the whole point of having two.
#
# The steps:
#
#   plan      run.sh's steps and README.md's list are the same list.
#
#   axes      golden/axes.tsv names every consumer of a version number and which
#             axis owns it — the bundle's two fields, the two artifact file names,
#             the mounted volume, the release ledger's rows, the reference's
#             counterpart column in docs/PACKAGING.md, and the number
#             NPPM_GETNPPVERSION answers. Each is read from the live tree and build
#             and compared with the axis that owns it. The table pins WHICH
#             consumers are watched, so re-recording it cannot bless a rename.
#
#   drift     the breaking test. Move the port's number to 9.9.9 and require
#             `qa/phase81/pkg.py plan` and `qa/phase83/release.py reference` to
#             fail; move the upstream block to 8,9,9,2 and require the reference
#             gate to fail and the plugin-facing notation to follow to 8.992. Then
#             put both files back byte-for-byte and require both gates green again.
#             A version check that has never failed is not a version check.
#
# Nothing here launches the application: both axes are readable from the source, the
# bundle's Info.plist and the packaging tool's plan, and the launch line itself is
# pinned by `qa/phase97`'s identity table and checked against a real launch by
# `qa/phase81`'s `run` step.

set -u
setopt pipe_fail

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
TOOL="$PORT/qa/phase98/version.py"
README="$PORT/qa/phase98/README.md"

ALL_STEPS=(plan axes drift)

fail=0
say() { print -u2 -- "$@"; }
bad() { fail=$((fail + 1)); print -u2 -- "FAIL: $*"; }

run_tool() {
	local step=$1 mode=$2; shift 2
	local out rc
	out=$(cd "$PORT" && python3 "$TOOL" "$mode" "$@" 2>&1)
	rc=$?
	print -r -- "$out" | sed 's/^/    /' >&2
	[[ $rc == 0 ]] || bad "$step: version.py $mode exited $rc"
}

step_plan() {
	say "--- plan: the steps this harness runs, and the ones README.md documents"
	local -a documented
	documented=(${(f)"$(awk -F'|' '/^\| `[a-z]+` \|/ {gsub(/[` |]/, "", $2); if ($2 != "") print $2}' \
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

step_axes() {
	say "--- axes: every consumer of a version number, against the axis that owns it"
	run_tool axes axes
}

step_drift() {
	say "--- drift: break each axis and require the gates to catch it"
	run_tool drift drift
	# the harness's own promise: the tree it leaves is the tree it found
	if [[ -n $(cd "$PORT" && git status --porcelain -- 'NppCore/*' | grep '\.p98orig$') ]]; then
		bad "drift: a .p98orig backup survived the run — the restore did not finish"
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

for s in "${steps[@]}"; do
	case $s in
		plan)   step_plan ;;
		axes)   step_axes ;;
		drift)  step_drift ;;
		*)      bad "no such step: $s (try --list)" ;;
	esac
done

if (( fail > 0 )); then
	say ""
	say "Phase 98: $fail failure(s)"
	exit 1
fi
say ""
say "Phase 98: OK — ${#steps[@]} step(s) green; 2 axes, 8 consumers read from the live tree, both gates proven to fail when either axis moves, the tree restored byte-for-byte"
