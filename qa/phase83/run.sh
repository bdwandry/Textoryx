#!/bin/zsh
# Phase-83 QA harness — the release, and the documents that describe it.
#
# Eighty-two phases produced a program, a package and about five thousand lines of
# prose. This phase's question is the one nobody can answer by running the app: **is
# what the documents claim still what the artifacts are?** A release note that says
# "signed" about an ad-hoc signature, a handover that says "planned" about work
# finished in Phase 6, an audit that counts a message as answered because a comment
# mentions it — every one of those is green in every other harness, because no other
# harness reads the documents as data.
#
#   plan         the contract: the artifacts exist, the version is one fact in five
#                notations (the reference's header, the bundle, the two file names, the
#                running app), and this script's step list is the list its README
#                documents. A step added here and not there is a step nobody knows to
#                run.
#   audit        the two ledgers, re-measured against their golden tables: the
#                plugin-facing `NPPM_*` surface (served / recognised / deprecated / no
#                counterpart / still to do, message by message) and the Win32-mechanism
#                ledger, which must hold no `🔜 planned` row, no unmarked row, and no
#                `⏳`/`🚫` row that does not say where its gap is written down.
#   manifest     the artifacts of record, hashed, and the hashes compared with the
#                manifest — an artifact that changed after the manifest was written is
#                not the artifact the release notes describe.
#   provenance   the two artifacts carry the same program: the zip's file list against
#                the DMG's, the same Mach-O digest in both, both verifying under
#                `--strict`, the entitlements present, the version in the file names
#                equal to the version in the bundle.
#   docs         the generated blocks in `docs/HANDOVER.md` and `docs/RELEASE_NOTES.md`
#                agree with the data, and the six `qa/phase80` document gates pass over
#                the whole corpus — which now includes these two documents.
#   suite        the suite runs in the *packaged* Debug bundle (staged and signed by
#                the same tool and flags as the artifact), because the suite is
#                `#if DEBUG` and the Release artifact cannot run it at all. 199 / 159 /
#                3460, written to `golden/suite.tsv` — and the two documents, which
#                quote those totals, are regenerated from them so a green run cannot
#                end with the handover a timestamp behind.
#   artifact     the thing a user actually runs: launched from the mounted read-only
#                image with a settings directory that did not exist, reporting the
#                version its file name claims, with no Dock tile, and ended.
#   regression   the accepted sweep's numbers, still the numbers: `qa/phase82`'s
#                pinned totals, its two report generators, and its evidence set. No
#                re-sweep here — Phase 82 owns that measurement, it takes 25 minutes,
#                and re-running it is not evidence about this phase's claims.
#   handover     the documents a stranger is handed: both exist, both carry every
#                generated block the generator promises, and the phase log says 83 of
#                84 complete with a row and an entry to match.
#   evidence     the golden set is complete and every log is non-empty.
#   clean        the user is untouched: the Dock holds what it held when the run
#                started (a delta, not a fixed number — their Dock is theirs), their
#                settings tree and `session.xml` are byte-identical, and no instance
#                of the port is left running.
#
# The user is untouched, in the way every harness here leaves them: every launch is
# accessory (AGENTS.md hard constraint 8), owns its `-settingsDir` and
# `NPP_QA_INSTANCE_DIR`, and is ended by the harness (hard constraint 6). The Dock, the
# user's settings tree and `session.xml` are witnessed before and after; a run that
# moves any of them fails whatever the checks said. The CrossOver reference is never
# activated and never sent a keystroke — nothing here needs it, which is the point.
#
# `suite` is the long step (a Debug build and a signing pass, about four minutes); the
# rest take under two.
#
# Usage:  ./run.sh                 every step
#         ./run.sh audit docs      only these steps
#         ./run.sh --list          the step names
#
# Env:   KEEP=1   leave /tmp/p83-qa in place

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
OUT="$PORT/qa/phase83"
AUDIT="$OUT/audit.py"
RELEASE="$OUT/release.py"
PACKAGE="$PORT/tools/package.py"
DOCS80="$PORT/qa/phase80/docs.py"
WORK=/tmp/p83-qa
PKGDIR="$PORT/build/pkg"
DBG_BIN="$PORT/build/Products/Debug/Textoryx.app/Contents/MacOS/Textoryx"

# The suite's totals, exactly as every earlier harness expects them.
TOTAL_CORE=199
TOTAL_BUFFER=159
# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
# they belong to the baseline rather than to a corpus, and every harness here took
# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
TOTAL_WITHOUT_CORPUS=3460

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p83-tree-before.txt
TREE_AFTER=/tmp/p83-tree-after.txt
SESSION_BEFORE=/tmp/p83-session-before.md5
SESSION_AFTER=/tmp/p83-session-after.md5
# What the user's Dock held when this phase's run was accepted (2026-12-10). A
# witness for the log line, NOT an assertion: see step_clean for why the gate is a
# delta and not a number.
DOCK_BASELINE=23

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. Unanchored it matches any process that merely *mentions* the
# bundle in its arguments — measured on 2026-12-10, when `pgrep -f
# "Contents/MacOS/Textoryx"` answered a monitoring script that had the bundle path in
# its own command line. It still cannot reach the user's CrossOver reference, whose
# processes are `winewrapper.exe`, `wineserver` and `Contents/MacOS/Menu Helper`.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

ALL_STEPS=(plan audit manifest provenance docs suite artifact regression handover evidence clean)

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

no_instances() {
	local what=$1 n
	n=$(count_instances)
	[[ $n == 0 ]] && return 0
	bad "$what: $n instance(s) of the port still running — the step must leave none"
	ps -Ao pid=,comm= | awk -v pat="${PORT_PATTERN#\^}" 'index($2, pat)' | sed 's/^/      /' >&2
	pkill -9 -f "$PORT_PATTERN" 2>/dev/null
	sleep 1
}

snapshot_real_tree() {
	( cd "$USERDIR_REAL" && { find plugins -type f -print
		ls config.xml session.xml shortcuts.xml contextMenu.xml langs.xml stylers.xml \
		   workspace.xml themes.xml borrowing.xml 2>/dev/null
	} | sort | xargs md5 ) > "$1" 2>/dev/null
}

session_md5() { md5 -q "$USERDIR_REAL/session.xml" 2>/dev/null; }

# run_tool <step> <script> <mode> [args...] — one mode of one tool, its output echoed,
# its exit status the step's verdict. The tools print their own FAIL lines already.
run_tool() {
	local step=$1 script=$2 mode=$3; shift 3
	local out
	out=$(cd "$PORT" && python3 "$script" "$mode" "$@" 2>&1)
	local rc=$?
	print -r -- "$out" | sed 's/^/    /' >&2
	# Keep it. A green gate whose output was thrown away is a green word on a
	# screen that has already scrolled: the point of `evidence` is that someone
	# next month can read what the gate actually said.
	mkdir -p "$OUT/logs"
	print -r -- "# $step: $(basename "$script") $mode $*
# rc=$rc  $(date '+%Y-%m-%d %H:%M')
$out" > "$OUT/logs/$step-$(basename "$script" .py)-$mode.log"
	[[ $rc == 0 ]] || bad "$step: $(basename "$script") $mode exited $rc"
	return $rc
}

# run_zsh <step> <script> [args...] — another phase's harness, run as it is run by
# hand. Only used for a step of Phase 82's, whose definition of its own evidence set
# is that script rather than anything this phase could re-state honestly.
run_zsh() {
	local step=$1 script=$2; shift 2
	local out
	out=$(cd "$PORT" && zsh "$script" "$@" 2>&1)
	local rc=$?
	print -r -- "$out" | sed 's/^/    /' >&2
	mkdir -p "$OUT/logs"
	print -r -- "# $step: zsh $(basename "$script") $*
# rc=$rc  $(date '+%Y-%m-%d %H:%M')
$out" > "$OUT/logs/$step-$(basename "$script" .sh)-$*.log"
	[[ $rc == 0 ]] || bad "$step: $(basename "$script") $* exited $rc"
	return $rc
}

qa_end() {
	local pid=$1 i
	[[ -n $pid ]] || return 0
	kill "$pid" 2>/dev/null
	for i in $(seq 1 20); do kill -0 "$pid" 2>/dev/null || return 0; sleep 0.5; done
	kill -9 "$pid" 2>/dev/null
}

# version — the version the artifacts are named after, read from the bundle.
# The artifact stem, from the tool that names the files — see the note in
# `qa/phase81`'s header. The release gate and the packager must not each hold their
# own copy of the product's name: the day they disagree is the day the gate passes on
# files the release notes do not describe.
pkg_stem=$(cd "$PORT" && python3 -c 'import sys; sys.path.insert(0, "tools"); import package; print(package.ARTIFACT_STEM)')

pkg_version() {
	local d
	for d in $(ls -d "$PKGDIR"/*(N) | sort); do
		[[ -d $d/dmg/Textoryx.app ]] || continue
		/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" \
			"$d/dmg/Textoryx.app/Contents/Info.plist" 2>/dev/null
		return
	done
	return 1
}

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

step_plan() {
	say "--- plan: the contract this harness keeps"
	local v stem
	v=$(pkg_version)
	if [[ -z $v ]]; then
		bad "plan: no artifact under build/pkg/ — run \`python3 tools/package.py all\`"
		return
	fi
	say "    the artifacts of record are version $v"

	# The version is one fact in several notations. Phase 81 proved the bundle, the
	# file names and the running app agree; what belongs in a release gate is the
	# notation outside this tree — the reference's `VERSION_PRODUCT_VALUE`, which is
	# what its installer and About dialog are built from, and the number the release
	# notes print. If the reference moves on and nobody notices, the release quietly
	# describes a different program.
	run_tool plan "$RELEASE" reference

	# Both artifacts, or there is no release to hand over.
	for stem in "$pkg_stem.$v.Installer.arm64.dmg" "$pkg_stem.$v.portable.arm64.zip"; do
		[[ -s $PKGDIR/$v/$stem ]] || bad "plan: $stem is missing or empty"
	done

	# The step list here and the step list in the README are one list. A step added
	# here and not written up is a step nobody knows to run, and a documented step that
	# no longer exists is worse than an undocumented one.
	local -a documented
	documented=(${(f)"$(awk -F'|' '/^\| `[a-z]+` \|/ {gsub(/[` |]/, "", $2); if ($2 != "") print $2}' \
		"$OUT/README.md" | sort -u)"})
	local s missing="" extra=""
	for s in "${ALL_STEPS[@]}"; do
		[[ -n ${documented[(r)$s]} ]] || missing="$missing $s"
	done
	[[ -n $missing ]] && bad "plan: run.sh runs step(s)$missing that README.md does not document"
	for s in "${documented[@]}"; do
		[[ " ${ALL_STEPS[*]} " == *" $s "* ]] || extra="$extra $s"
	done
	[[ -n $extra ]] && bad "plan: README.md documents step(s)$extra that run.sh does not run"
	[[ -z $missing && -z $extra ]] && say "    ${#ALL_STEPS[@]} steps, every one documented in README.md"
}

step_audit() {
	say "--- audit: the two ledgers, against their goldens"
	run_tool audit "$AUDIT" messages
	run_tool audit "$AUDIT" mapping
	no_instances "audit"
}

step_manifest() {
	say "--- manifest: the artifacts of record, hashed"
	run_tool manifest "$RELEASE" manifest
	run_tool manifest "$RELEASE" check
}

step_provenance() {
	say "--- provenance: do the two artifacts carry the same program?"
	local v dmg zip
	v=$(pkg_version)
	[[ -n $v ]] || { bad "provenance: no artifact under build/pkg/"; return; }
	dmg="$PKGDIR/$v/$pkg_stem.$v.Installer.arm64.dmg"
	zip="$PKGDIR/$v/$pkg_stem.$v.portable.arm64.zip"

	local app="$WORK/prov-dmg" vol="$WORK/vol"
	rm -rf "$app" "$vol"; mkdir -p "$app" "$WORK"
	hdiutil detach "$vol" -force >/dev/null 2>&1
	if ! hdiutil attach -nobrowse -readonly -mountpoint "$vol" "$dmg" >/dev/null 2>&1; then
		bad "provenance: hdiutil could not mount $dmg"
		return
	fi
	codesign --verify --strict --verbose=1 "$vol/Textoryx.app" >/dev/null 2>&1 \
		|| bad "provenance: the bundle inside the DMG does not verify under --strict"
	ditto "$vol/Textoryx.app" "$app/Textoryx.app"
	hdiutil detach "$vol" -force >/dev/null 2>&1

	local unz="$WORK/prov-zip"
	rm -rf "$unz"; mkdir -p "$unz"
	unzip -q "$zip" -d "$unz" || bad "provenance: the zip does not extract"
	codesign --verify --strict --verbose=1 "$unz/Textoryx.app" >/dev/null 2>&1 \
		|| bad "provenance: the bundle inside the zip does not verify under --strict"

	# The same file list, not the same number of files: a missing resource is one
	# difference and the counts still match if something else arrived to replace it.
	local list_a list_b
	list_a=$(cd "$app" && find Textoryx.app -type f | sort)
	list_b=$(cd "$unz" && find Textoryx.app -type f | sort)
	if [[ "$list_a" == "$list_b" ]]; then
		say "    $(print -r -- "$list_a" | wc -l | tr -d ' ') files, the same list in both artifacts"
	else
		bad "provenance: the DMG and the zip do not carry the same files"
		diff <(print -r -- "$list_a") <(print -r -- "$list_b") | head -12 | sed 's/^/      /' >&2
	fi

	# And the same bytes in the one file that is the program.
	local bin_a bin_b
	bin_a=$(md5 -q "$app/Textoryx.app/Contents/MacOS/Textoryx" 2>/dev/null)
	bin_b=$(md5 -q "$unz/Textoryx.app/Contents/MacOS/Textoryx" 2>/dev/null)
	if [[ -n $bin_a && $bin_a == $bin_b ]]; then
		say "    the executable is the same in both (md5 $bin_a)"
	else
		bad "provenance: the executable differs between the DMG ($bin_a) and the zip ($bin_b)"
	fi

	# The entitlements are part of the artifact: without library validation the app
	# does not start at all (PACKAGING.md), so an artifact that lost them is not a
	# smaller version of this one, it is a broken one.
	local ents
	ents=$(codesign -d --entitlements - --xml "$app/Textoryx.app" 2>/dev/null \
		| plutil -p - 2>/dev/null | grep -c "com.apple.security")
	[[ $ents == 2 ]] || bad "provenance: the bundle carries $ents entitlement(s), expected 2"

	# The file names carry the version; the bundle carries it too. Both were read
	# above, and the release notes print the file name.
	[[ $v == $(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" \
		"$app/Textoryx.app/Contents/Info.plist" 2>/dev/null) ]] \
		|| bad "provenance: the bundle's CFBundleVersion is not the version in the file names"
	rm -rf "$app" "$unz"
}

step_docs() {
	say "--- docs: the generated blocks, then the corpus gates"
	run_tool docs "$RELEASE" docs
	local mode
	for mode in log links cites guide plugin coverage; do
		run_tool "docs $mode" "$DOCS80" "$mode"
	done
}

step_suite() {
	say "--- suite: the packaged Debug bundle, signed with the artifact's flags"
	[[ -x $DBG_BIN ]] || { bad "suite: the Debug bundle is not built: $DBG_BIN"; return; }
	local out="$WORK/dbg" log="$WORK/suite.log" cfg="$WORK/suite-cfg" inst="$WORK/suite-inst"
	rm -rf "$out" "$cfg" "$inst" "$log"; mkdir -p "$cfg" "$inst"
	run_tool suite "$PACKAGE" sign --config Debug --out "$out" || return
	local bin="$out/stage/Textoryx.app/Contents/MacOS/Textoryx"
	[[ -x $bin ]] || { bad "suite: the staged Debug bundle has no executable at $bin"; return; }
	# Three of the suite's checks dlopen the test plugin bundles that Xcode builds
	# *beside* the app, and a package ships no test fixtures — the reference ships none
	# either, they are the build tree's `bin\` folder. They go beside the staged bundle,
	# outside the seal, exactly as Phase 81 places them: without them three checks
	# quietly do nothing, and a suite that skips is not a suite that passed.
	local fixture
	for fixture in NppSamplePlugin NppTestPlugin NppWinStylePlugin; do
		ditto "$PORT/build/Products/Debug/$fixture.bundle" \
			"$out/stage/$fixture.bundle" \
			|| bad "suite: the $fixture fixture is not built"
	done
	# The staged Debug bundle is the artifact's own shape — same tool, same flags,
	# hardened, entitled — which is the only way to ask "does the package we ship run
	# the suite" when the thing we ship is Release and cannot.
	# The cwd is part of the suite's contract: NppSelfTest.cpp opens
	# Resources/localization/english.xml relative to the cwd and skips its four
	# english.xml checks when that open fails, so a suite run from anywhere else
	# reports 195 and calls it a pass — which is what this step did when Phase 92
	# ran the gate from qa/phase83. PWD matches, so the port's startup-directory
	# read answers from it instead of opening the directory (qa/phase92).
	( cd "$PORT" && exec env PWD="$PORT" NPP_QA_SELFTEST=1 NPP_QA_NO_DOCK=1 \
		NPP_QA_INSTANCE_DIR="$inst" "$bin" "-settingsDir=$cfg" -nosession ) \
		< /dev/null > "$log" 2>&1 &
	local pid=$! i
	for i in $(seq 1 600); do
		kill -0 "$pid" 2>/dev/null || break
		grep -q "NppEditorView self-test:" "$log" 2>/dev/null && break
		sleep 1
	done
	qa_end "$pid"
	rm -f "$inst"/*.sock(N)
	if ! grep -q "NppEditorView self-test:" "$log"; then
		bad "suite: the suite never finished in the packaged bundle"
		tail -8 "$log" 2>/dev/null | sed 's/^/      /' >&2
		no_instances "suite"
		return
	fi
	local line got
	for line in "NppCore self-test|$TOTAL_CORE" "NppBuffer self-test|$TOTAL_BUFFER" \
	           "NppEditorView self-test|$TOTAL_WITHOUT_CORPUS"; do
		got=$(grep "${line%%|*}:" "$log" | tail -1 | sed 's/^.*Textoryx\[[0-9]*:[0-9]*\] //')
		[[ -n $got ]] || { bad "suite: no '${line%%|*}:' line in the log"; continue; }
		[[ $got == *"ALL ${line##*|} checks"* ]] \
			|| bad "suite: ${line%%|*} answered '$got', not the pinned ${line##*|}"
		say "    $got"
	done
	local nfail=$(grep -c "FAIL:" "$log")
	[[ ${nfail:-0} == 0 ]] || { bad "suite: $nfail FAIL line(s) in the packaged run"
		grep "FAIL:" "$log" | head -4 | sed 's/^/      /' >&2; }
	# The totals the handover's state table quotes, recorded with the binary that
	# reported them: the difference between a number and a measurement.
	cp "$log" "$OUT/logs/suite-packaged.log"
	run_tool suite "$RELEASE" suite --binary "$bin" \
		--core "$TOTAL_CORE" --buffer "$TOTAL_BUFFER" --view "$TOTAL_WITHOUT_CORPUS"
	# The documents quote this measurement, so they have to be rewritten by it. The
	# `docs` step ran before this one and compared the documents with the totals that
	# were on disk then; leaving it there means every green full run ends with the
	# handover a timestamp behind and the next run's `docs` step failing on its
	# predecessor's bookkeeping. A gate that goes red because a run succeeded is a
	# gate people learn to ignore.
	run_tool suite "$RELEASE" docs --write
	no_instances "suite"
}

step_artifact() {
	say "--- artifact: the thing a user actually runs"
	local v vol="$WORK/vol" cfg="$WORK/art-cfg" inst="$WORK/art-inst" log="$WORK/art.log"
	v=$(pkg_version)
	[[ -n $v ]] || { bad "artifact: no artifact under build/pkg/"; return; }
	rm -rf "$cfg" "$inst" "$log"; mkdir -p "$cfg" "$inst"
	hdiutil detach "$vol" -force >/dev/null 2>&1
	if ! hdiutil attach -nobrowse -readonly -mountpoint "$vol" \
		"$PKGDIR/$v/$pkg_stem.$v.Installer.arm64.dmg" >/dev/null 2>&1; then
		bad "artifact: hdiutil could not mount the installer image"
		return
	fi
	NPP_QA_NO_DOCK=1 NPP_QA_INSTANCE_DIR="$inst" \
		"$vol/Textoryx.app/Contents/MacOS/Textoryx" "-settingsDir=$cfg" -nosession \
		< /dev/null > "$log" 2>&1 &
	local pid=$! i
	for i in $(seq 1 90); do
		kill -0 "$pid" 2>/dev/null || break
		grep -q "receiver listening" "$log" 2>/dev/null && break
		sleep 1
	done
	if grep -q "receiver listening" "$log"; then
		say "    launched from the read-only image and reached its instance receiver in ${i}s"
	else
		bad "artifact: the launch from the image never reached its instance receiver"
		tail -6 "$log" 2>/dev/null | sed 's/^/      /' >&2
	fi
	# The version the file name prints, from the process that the file name started.
	if grep -q "Textoryx v$v" "$log"; then
		say "    and it reports v$v, the version the file name claims"
	else
		bad "artifact: the running app does not report v$v — the release notes print a number the app does not"
		grep -m1 "Textoryx v" "$log" 2>/dev/null | sed 's/^/      /' >&2
	fi
	local nfail=$(grep -c "FAIL:" "$log")
	[[ ${nfail:-0} == 0 ]] || bad "artifact: $nfail FAIL line(s) in the launch"
	qa_end "$pid"
	rm -f "$inst"/*.sock(N)
	hdiutil detach "$vol" -force >/dev/null 2>&1
	no_instances "artifact"
}

step_regression() {
	say "--- regression: the accepted sweep's numbers, still the numbers"
	run_tool regression "$PORT/qa/phase82/sweep.py" show
	run_tool regression "$PORT/qa/phase82/shots.py" report
	# `report` only proves the generated table matches its own golden. The caption
	# join's *gate* is `check`, and Phase 97's product rename is the reason both are
	# run here: four captions tell the reader to restart the application, and a rename
	# that had been wrong — a Help row renamed, or a caption left naming the Windows
	# program — would have moved the golden and then been rendered into the document as
	# though it were the truth. A release gate that renders and never checks is how a
	# wrong number gets a nice table.
	run_tool regression "$PORT/qa/phase82/labels.py" check
	run_tool regression "$PORT/qa/phase82/labels.py" report
	# Phase 82's own `evidence` step, not a reimplementation of it: it is the only
	# statement of what that phase's evidence set is, and a second copy of a list is a
	# list that drifts.
	run_zsh regression "$PORT/qa/phase82/run.sh" evidence
	no_instances "regression"
}

step_handover() {
	say "--- handover: the documents a stranger is handed"
	local doc
	for doc in "$PORT/docs/HANDOVER.md" "$PORT/docs/RELEASE_NOTES.md"; do
		[[ -s $doc ]] || bad "handover: $(basename "$doc") is missing or empty"
	done
	# Every block the generator promises must be in the file it promises it in, and
	# every BEGIN must have its END. A half-written block is the failure mode of a
	# generator that was interrupted, and the reader sees a table that is simply gone.
	run_tool handover "$RELEASE" blocks

	# The phase log must say what the gate computes it says, and Phase 83 must still
	# have its row and its entry. The progress numbers are deliberately NOT written
	# here: this line used to read `84 of 84`, hardcoded, and it then had to be edited
	# by hand the day four phases were added — which is all a second copy of a derived
	# number ever does. `docs.py log` computes them from the table rows, so the harness
	# asks it what they are and checks the document against that.
	local log="$PORT/docs/PHASE_LOG.md" handover="$PORT/docs/HANDOVER.md"
	local hdr next
	hdr=$(cd "$PORT" && python3 qa/phase80/docs.py log 2>/dev/null \
		| sed -n 's/.*header progress \([0-9][0-9]* of [0-9][0-9]*\).*/\1/p' | head -1)
	[[ -n $hdr ]] || bad "handover: the log gate printed no progress count to compare against"
	grep -q "Overall progress: $hdr phases complete" "$log" \
		|| bad "handover: the phase log's progress line does not say '$hdr', which is what its own tables give"
	grep -q "^| 83 |" "$log" \
		|| bad "handover: the phase log has no row for Phase 83"
	grep -q "^## Phase 83 —" "$log" \
		|| bad "handover: the phase log has no Phase 83 entry"
	# The two documents must describe the same pipeline state. The rot this whole phase
	# exists to catch is a handover that promises completion the log denies — and, since
	# 2026-12-11, the mirror image: a log that reopens while the handover still says
	# there is nothing left to do.
	next=$(sed -n 's/.*[Tt]he next phase is \([0-9][0-9]*\).*/\1/p' "$log" | head -1)
	if [[ -n $next ]]; then
		grep -q "Phase $next" "$handover" \
			|| bad "handover: the log says the next phase is $next, and the handover never names it"
	else
		grep -q 'there is no "next phase"' "$handover" \
			|| bad "handover: the log closes the pipeline, and the handover does not say so"
	fi
}

step_evidence() {
	say "--- evidence: the set is complete"
	local f
	for f in plugin-api.tsv mapping.tsv release.tsv suite.tsv; do
		[[ -s $OUT/golden/$f ]] || bad "evidence: golden/$f is missing or empty"
	done
	mkdir -p "$OUT/logs"
	local n=0
	for f in "$OUT"/logs/*.log(N); do
		[[ -s $f ]] || bad "evidence: $(basename "$f") is empty"
		n=$((n + 1))
	done
	[[ $n == 0 ]] && bad "evidence: no logs in qa/phase83/logs/ — the gates ran but nothing was kept"
	(( fail == 0 )) && say "    4 golden tables · $n log(s)"
}

step_clean() {
	say "--- clean: the user is untouched"
	no_instances "clean"
	local n=$(dock_count)
	# The Dock is a witness, not a constant. What it holds is a property of which of
	# the *user's* applications happen to be open, and nothing about the port: 23 was
	# the count on 2026-12-10 at the accepted run. Measured that same night at 23:43 —
	# the user opened Xcode, the Dock went to 24, and this step failed a run that had
	# touched nothing of theirs. A gate that goes red because a human opened an
	# application is a gate that gets ignored, so the invariant is the one the port
	# actually owns and the one every other harness here already measures (phase73,
	# 77, 78, 81, 82): the count is the same at the end of the run as at its start,
	# because a launch that stays accessory never buys a tile and a tile left behind
	# by a launch that did not is exactly a delta. The absolute number is printed for
	# the record, and the only thing it can fail on is a read that returned nothing.
	#
	# The floor used to be `n < 5`, which was sound while `dock_count` answered with
	# the Dock's SIZE (23 on the night this was written) and is nonsense now that it
	# answers with the tiles a run here can be blamed for — a clean run on a clean Dock
	# legitimately reads 0, and this step then failed a run that had touched nothing,
	# which is the exact mistake the paragraph above is about. "No answer" is a
	# failure; "zero of ours" is the best possible result.
	if [[ -z $n ]]; then
		bad "clean: the Dock could not be read — this step did not check anything"
	elif [[ $n != $DOCK_BEFORE ]]; then
		bad "clean: the Dock holds $n of our tiles, $DOCK_BEFORE when the run started — a launch left a tile behind"
		osascript -e 'tell application "System Events" to tell process "Dock" to get name of every UI element of list 1' \
			2>/dev/null | tr ',' '\n' | sed 's/^/      /' >&2
	else
		say "    Dock: $n of our tiles, unchanged since the run started (the tree was accepted at $DOCK_BASELINE)"
	fi
	# Snapshot now, then compare. The first draft diffed $TREE_BEFORE against
	# $TREE_AFTER and left $TREE_AFTER to be written after the step loop — so the
	# step compared the tree with the state the *previous run* had recorded. That is
	# a lagging witness: it blames a run for damage its predecessor did, and can
	# forgive damage its predecessor also did. Every other harness here snapshots
	# inside the step (phase74:476, phase78:477, phase81:595, phase82:290); this one
	# now does the same. Measured on 2026-12-10: a run reported "the user's settings
	# tree changed" for damage done before it started, by a hand-run probe of mine
	# that pointed -settingsDir at a directory that did not exist.
	snapshot_real_tree "$TREE_AFTER"
	diff "$TREE_BEFORE" "$TREE_AFTER" > /tmp/p83-tree.diff 2>/dev/null \
		|| bad "clean: the user's settings tree changed — see /tmp/p83-tree.diff"
	[[ $(session_md5) == "$(< $SESSION_BEFORE)" ]] \
		|| bad "clean: the user's session.xml changed"
}

# ---------------------------------------------------------------------------
# the run
# ---------------------------------------------------------------------------

steps=("$@")
if (( ${#steps[@]} == 1 )) && [[ ${steps[1]} == "--list" ]]; then
	print -r -- "${ALL_STEPS[@]}"
	exit 0
fi
(( ${#steps[@]} > 0 )) || steps=("${ALL_STEPS[@]}")

[[ -x $DBG_BIN ]] || { bad "the Debug bundle is not built: $DBG_BIN"; exit 1; }
mkdir -p "$WORK" "$OUT/logs"

# Measuring next to a running instance proves nothing, and this harness's own cleanup
# would kill it — so refuse to start instead.
if [[ $(count_instances) != 0 ]]; then
	bad "an instance of the port is already running — end it first"
	exit 1
fi

snapshot_real_tree "$TREE_BEFORE"
session_md5 > "$SESSION_BEFORE"
DOCK_BEFORE=$(dock_count)

for step in "${steps[@]}"; do
	case $step in
		plan) step_plan ;;
		audit) step_audit ;;
		manifest) step_manifest ;;
		provenance) step_provenance ;;
		docs) step_docs ;;
		suite) step_suite ;;
		artifact) step_artifact ;;
		regression) step_regression ;;
		handover) step_handover ;;
		evidence) step_evidence ;;
		clean) step_clean ;;
		*) bad "no such step: $step (try --list)" ;;
	esac
done

no_instances "the end of the run"
snapshot_real_tree "$TREE_AFTER"
DOCK_AFTER=$(dock_count)

if [[ $DOCK_AFTER != $DOCK_BEFORE ]]; then
	bad "the Dock changed during the run: $DOCK_BEFORE of our tiles before, $DOCK_AFTER after"
fi
if ! diff -q "$TREE_BEFORE" "$TREE_AFTER" > /dev/null 2>&1; then
	bad "the user's settings tree changed during the run — see /tmp/p83-tree.diff"
fi
if [[ $(session_md5) != "$(< $SESSION_BEFORE)" ]]; then
	bad "the user's session.xml changed during the run"
fi

if (( fail == 0 )); then
	say "Phase 83: all ${#steps[@]} step(s) passed, the user's tree, session and Dock are untouched"
else
	say "Phase 83 QA: $fail failure(s) across ${#steps[@]} step(s)"
fi
(( fail == 0 )) || exit 1
[[ ${KEEP:-0} == 1 ]] || rm -rf "$WORK"
exit 0
