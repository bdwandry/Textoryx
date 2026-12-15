#!/bin/zsh
# Phase-81 QA harness — the artifact, measured.
#
# Phase 81 turns a build product into the things a user downloads: a signed `.app`,
# a disk image, a portable zip. Phase 80's rule applies — a claim is a claim about
# the code, so check it against the code — but a package is not code, it is an
# artifact, and an artifact answers questions you can only ask it from outside.
# Every step below asks the artifact a question and takes its answer from a tool
# that is not this project's: `codesign`, `spctl`, `hdiutil`, `lipo`, `plutil`, and
# the reference's own installer scripts.
#
#   plan      the artifact set and their names, against the reference's stem
#             (`nppSetup.nsi:42-46`) and against the version in NppCore::version().
#   bundle    the built `.app`'s identity, its document types and Services verb, and
#             all 26 install-map destinations — in both directions, so an upstream
#             change to `nppSetup.nsi` or `nsisInclude/*.nsh` fails this step.
#   docs      the four generated tables in docs/PACKAGING.md agree with the data.
#   sign      the seal verifies, the hardened-runtime flag is set, and the
#             entitlements the signature grants are exactly the ones the file asks
#             for — read back out of the bundle, not out of the file.
#   seal      the other side of that same claim: a bundle with one byte of a sealed
#             resource changed, or with one new file added to Contents/Resources,
#             fails verification. This is why `asNotepad.xml` needed a second home.
#   dmg       the image mounts, is read-only, and carries the app, the
#             /Applications shortcut, the license and the two example XMLs; the app
#             inside it still verifies.
#   run       the app launches FROM the mounted read-only volume with a settings
#             directory that has never existed, and gets as far as its instance
#             receiver — the proof that it never needs to write inside itself.
#   zip       the portable zip, unpacked, still verifies: the bug plain `zip`
#             leaves behind.
#   markers   the second home of `asNotepad.xml`, measured as behaviour: with the
#             marker in the settings directory a second launch does not hand its
#             files to the first one, and without it it does.
#   plugins   the entitlement is load-bearing: the same staged bundle signed with it
#             loads the example plugin, and signed without it never reaches a window.
#   suite     the staged, hardened, entitled bundle runs the editor suite: 3460, with
#             the three test-plugin fixtures placed beside it (the suite dlopens them
#             from the app's parent directory, and a package ships no fixtures).
#   baseline  the build tree's suite, no corpus: 3460, the number every earlier
#             harness pins — the proof that packaging changed no behaviour.
#
# Nothing here needs a screenshot. The user is untouched: every launch is accessory
# (AGENTS.md hard constraint 8), owns its `-settingsDir` and `NPP_QA_INSTANCE_DIR`,
# and is ended by the harness (hard constraint 6). The Dock, the user's settings
# tree and session.xml are witnessed before and after; a run that moves any of them
# fails whatever the checks said. The image is detached and every launch killed on
# the way out. The CrossOver reference is not touched: both sides of every
# comparison here are data.
#
# Usage:  ./run.sh                 every step
#         ./run.sh plan bundle     only these steps
#         ./run.sh --list          the step names
#
# Env:   KEEP=1   leave /tmp/p81-qa and build/pkg in place
#        NPP_SIGN_IDENTITY="Developer ID Application: …"  package with a real
#        certificate. Without it the bundle is signed ad-hoc, and the steps that
#        measure the seal, the entitlements and the launch still mean what they say:
#        what an ad-hoc signature cannot show is Gatekeeper's answer, and `sign`
#        reports that as inconclusive rather than green.

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
OUT="$PORT/qa/phase81"
PACKAGE="$PORT/tools/package.py"
TOOL="$OUT/pkg.py"
ENTITLEMENTS="$PORT/Resources/Textoryx.entitlements"
WORK=/tmp/p81-qa
REL_APP="$PORT/build/Products/Release/Textoryx.app"
REL_BIN="$REL_APP/Contents/MacOS/Textoryx"
DBG_BIN="$PORT/build/Products/Debug/Textoryx.app/Contents/MacOS/Textoryx"
PLUGIN="$PORT/build/Products/Release/NppSamplePlugin.bundle"
VOL=$WORK/vol

# The suite's totals, exactly as every earlier harness expects them.
# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
# they belong to the baseline rather than to a corpus, and every harness here took
# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
TOTAL_WITHOUT_CORPUS=3460
TOTAL_CORE=199
TOTAL_BUFFER=159

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p81-tree-before.txt
TREE_AFTER=/tmp/p81-tree-after.txt
SESSION_BEFORE=/tmp/p81-session-before.md5
SESSION_AFTER=/tmp/p81-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. Two hazards, both measured on 2026-12-10:
#
#   * unanchored, the pattern matches any process that merely *mentions* the bundle in
#     its arguments. `pgrep -f "Contents/MacOS/Textoryx"` answered a
#     `python3 -c '...' --watch /Users/x/Textoryx.app/Contents/MacOS/Textoryx` beside
#     the real instance, so an unanchored `pkill -9` kills the user's editor, a
#     `tail -f`, or a build script that names the bundle.
#   * narrowed to the build tree, it misses a copy of this build that lives somewhere
#     else — a harness sandbox, or wherever Launch Services decides to start the
#     registered bundle. That is the one instance that must never survive: it carries no
#     `-settingsDir`, so it runs in the user's own settings tree.
#
# It still cannot reach the user's CrossOver reference: that container's processes are
# `winewrapper.exe`, `wineserver` and `Contents/MacOS/Menu Helper`, and none of their
# command lines begins with a path ending in `Contents/MacOS/Textoryx`.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

ALL_STEPS=(plan bundle docs sign seal dmg run zip markers plugins suite baseline)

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
	pkill -9 -f "$PORT_PATTERN" 2>/dev/null
	sleep 1
}

qa_end() {
	local pid=$1 i
	[[ -n $pid ]] || return 0
	kill -TERM "$pid" 2>/dev/null
	for i in $(seq 1 20); do
		kill -0 "$pid" 2>/dev/null || break
		[[ $(ps -o state= -p "$pid" 2>/dev/null | tr -d ' ') == Z* ]] && break
		sleep 0.5
	done
	kill -9 "$pid" 2>/dev/null
	wait "$pid" 2>/dev/null
	sleep 1
}

snapshot_real_tree() {
	( cd "$USERDIR_REAL" && { find plugins -type f -print
		ls config.xml session.xml shortcuts.xml contextMenu.xml langs.xml stylers.xml \
		   workspace.xml themes.xml borrowing.xml 2>/dev/null
	} | sort | xargs md5 ) > "$1" 2>/dev/null
}

# run_tool <step> <mode> [args...] — one mode of pkg.py, its output echoed, its exit
# status the step's verdict. Every mode prints its own FAIL lines already.
run_tool() {
	local step=$1 mode=$2; shift 2
	local out
	out=$(cd "$PORT" && python3 "$TOOL" "$mode" "$@" 2>&1)
	local rc=$?
	print -r -- "$out" | sed 's/^/    /' >&2
	[[ $rc == 0 ]] || bad "$step: pkg.py $mode exited $rc"
	return $rc
}

# run_package <step> <command> [args...] — one command of tools/package.py, its hdiutil
# checksum chatter filtered out (it is 30 lines of "verified CRC32" per image).
run_package() {
	local step=$1 cmd=$2; shift 2
	local out
	out=$(cd "$PORT" && python3 "$PACKAGE" "$cmd" "$@" 2>&1)
	local rc=$?
	print -r -- "$out" | grep -vE "Checksumming|verified +CRC32|^ +[A-Za-z_0-9 ()]+: *verified" \
		| sed 's/^/    /' >&2
	[[ $rc == 0 ]] || bad "$step: tools/package.py $cmd exited $rc"
	return $rc
}

mount_dmg() {
	local dmg=$1
	hdiutil detach "$VOL" -force >/dev/null 2>&1
	hdiutil attach -nobrowse -readonly -mountpoint "$VOL" "$dmg" >/dev/null 2>&1 \
		|| { bad "dmg: hdiutil could not mount $dmg"; return 1; }
	[[ -d $VOL/Textoryx.app ]] || { bad "dmg: the mounted volume has no Textoryx.app"; return 1; }
}

unmount_dmg() { hdiutil detach "$VOL" -force >/dev/null 2>&1; sleep 1; }

# The version the artifacts are named after, read from the built bundle — the same
# file the tool reads it from, and step_plan is what ties it to the source.
VERSION=$(plutil -extract CFBundleVersion raw "$REL_APP/Contents/Info.plist" 2>/dev/null)
# The UPSTREAM release this code was ported from, read out of the version block rather
# than repeated here: the launch line names both numbers, and a check that looked only
# at the bundle's own would stay green when the second half disappeared.
UPSTREAM=$(sed -nE 's/.*return[[:space:]]*\{[[:space:]]*([0-9]+)[[:space:]]*,[[:space:]]*([0-9]+)[[:space:]]*,[[:space:]]*([0-9]+)[[:space:]]*,[[:space:]]*([0-9]+)[[:space:]]*\}.*/\1.\2.\3.\4/p' \
	"$PORT/NppCore/src/NppCore.cpp" | head -1)
ARCH=$(uname -m)
# The artifact stem, asked of the tool that writes the names. The reference's scheme
# is `<stem>.<version>.<kind>.<arch>.<ext>` (installer/nppSetup.nsi:42-46,
# packageAll.bat:176-206) and the stem is the product's own name, so the harness reads
# it from `tools/package.py` instead of carrying a second copy that could only ever
# agree with itself.
STEM=$(cd "$PORT" && python3 -c 'import sys; sys.path.insert(0, "tools"); import package; print(package.ARTIFACT_STEM)')
PKGDIR="$PORT/build/pkg/$VERSION"
DMG="$PKGDIR/$STEM.$VERSION.Installer.$ARCH.dmg"
ZIP="$PKGDIR/$STEM.$VERSION.portable.$ARCH.zip"
STAGED="$PKGDIR/stage/Textoryx.app"

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

step_plan() {
	say "--- plan: the artifact set and the version, against the reference"
	run_tool plan plan
	no_instances "plan"
}

step_bundle() {
	say "--- bundle: the built .app's identity and the install map"
	run_tool bundle bundle
	no_instances "bundle"
}

step_docs() {
	say "--- docs: the four generated tables agree with the data"
	run_tool docs docs
	no_instances "docs"
}

step_sign() {
	say "--- sign: stage, sign, verify, dmg, zip, report"
	run_package sign all
	[[ -f $DMG ]] || bad "sign: no $DMG"
	[[ -f $ZIP ]] || bad "sign: no $ZIP"
	[[ -x $STAGED/Contents/MacOS/Textoryx ]] || bad "sign: nothing was staged at $STAGED"
	[[ -f $DMG && $(wc -c < "$DMG") -gt 1000000 ]] || bad "sign: the dmg is missing or under 1 MB — that is not this app"
	# The seal, checked by codesign rather than by this harness's own opinion.
	(cd "$PORT" && codesign --verify --strict --verbose=2 "$STAGED" 2>&1 | sed 's/^/    /' >&2) \
		|| bad "sign: codesign --verify --strict failed on the staged bundle"
	# The hardened runtime is a flag in the signature; `codesign -dvvv` prints the
	# signature on stderr, which is where every codesign diagnostic goes.
	local flags
	flags=$(codesign -dvvv "$STAGED" 2>&1 >/dev/null | grep -m1 -o 'flags=0x[0-9a-f]*([^)]*)')
	print -u2 -- "    $flags"
	[[ $flags == *runtime* ]] || bad "sign: the staged bundle does not carry the hardened runtime"
	[[ $flags == *adhoc* && -z ${NPP_SIGN_IDENTITY:-} ]] && say "    ad-hoc: built for this machine (set NPP_SIGN_IDENTITY for a distributable one)"
	# The entitlements the SIGNATURE grants, compared to the file. The file says what
	# was asked for; only the bundle says what was got. Note the two spellings: this
	# codesign writes a `[Key] …` text dump when `--entitlements` names a file and XML
	# only for the spelling it calls deprecated, so the comparison reads the text form
	# and the entitlements file's own XML, normalized to the same key list.
	local granted asked
	codesign -d --entitlements "$WORK/sig.plist" "$STAGED" >/dev/null 2>&1
	granted=$(grep -o '\[Key\] com[^ ]*' "$WORK/sig.plist" 2>/dev/null | awk '{print $2}' | sort)
	asked=$(grep -o '<key>com[^<]*</key>' "$ENTITLEMENTS" | sed 's/<[^>]*>//g' | sort)
	if [[ -z $granted ]]; then
		bad "sign: no entitlements could be read out of the signature of $STAGED"
	elif [[ $granted != $asked ]]; then
		bad "sign: the signature grants [${granted//$'\n'/ }] and $ENTITLEMENTS asks for [${asked//$'\n'/ }]"
	else
		say "    entitlements granted by the signature: $(print -r -- "$granted" | wc -l | tr -d ' ') keys, identical to the file"
	fi
	if [[ $(grep -A2 '\[Key\] com.apple.security.get-task-allow' "$WORK/sig.plist" 2>/dev/null | grep -c '\[Bool\] false') == 1 ]]; then
		say "    get-task-allow=false in the signature"
	else
		bad "sign: the signature does not grant get-task-allow=false — a distributable bundle must not be debuggable"
	fi
	run_package sign verify
	no_instances "sign"
}

step_seal() {
	say "--- seal: a bundle whose contents moved must fail verification"
	[[ -x $STAGED/Contents/MacOS/Textoryx ]] || { bad "seal: run the sign step first"; return; }
	# The untouched control: the same copy, nothing changed, must verify. Without it
	# the two failures below could be "a copied bundle never verifies" instead.
	rm -rf "$WORK/seal-ok" "$WORK/seal-edit" "$WORK/seal-add"
	ditto "$STAGED" "$WORK/seal-ok"
	ditto "$STAGED" "$WORK/seal-edit"
	ditto "$STAGED" "$WORK/seal-add"
	if codesign --verify --strict "$WORK/seal-ok" 2>/dev/null; then
		say "    an untouched copy verifies (the control)"
	else
		bad "seal: a plain copy of the staged bundle fails verification — then the two checks below prove nothing"
	fi
	# 1. a byte appended to a sealed resource.
	print -r -- "<!-- one byte of drift -->" >> "$WORK/seal-edit/Contents/Resources/langs.model.xml"
	if codesign --verify --strict "$WORK/seal-edit" 2>/dev/null; then
		bad "seal: editing a sealed resource did NOT break the signature — the seal is not what this phase says it is"
	else
		say "    editing Contents/Resources/langs.model.xml breaks the seal"
	fi
	# 2. a NEW file added to Contents/Resources — exactly what a user would do with
	#    asNotepad.xml, and the reason that marker needed a second home.
	print -r -- '<?xml version="1.0" encoding="UTF-8" ?>' > "$WORK/seal-add/Contents/Resources/asNotepad.xml"
	if codesign --verify --strict "$WORK/seal-add" 2>/dev/null; then
		bad "seal: adding a file to Contents/Resources did NOT break the signature"
	else
		say "    adding Contents/Resources/asNotepad.xml breaks the seal — the marker cannot live in an installed bundle"
	fi
	rm -rf "$WORK/seal-ok" "$WORK/seal-edit" "$WORK/seal-add"
	no_instances "seal"
}

step_dmg() {
	say "--- dmg: the mounted volume, read-only, with what a Mac download carries"
	[[ -f $DMG ]] || { bad "dmg: run the sign step first"; return; }
	mount_dmg "$DMG" || return
	local n=$(ls -A "$VOL" | wc -l | tr -d ' ')
	[[ $n == 5 ]] || bad "dmg: the volume has $n entries, expected 5 (app, Applications, LICENSE, two examples)"
	local name
	for name in "Textoryx.app" "Applications" "LICENSE" "tabContextMenu_example.xml" "toolbarButtonsConf_example.xml"; do
		[[ -e "$VOL/$name" ]] || bad "dmg: the volume has no $name"
	done
	[[ $(readlink "$VOL/Applications") == /Applications ]] || bad "dmg: Applications is not a symlink to /Applications"
	if touch "$VOL/probe.txt" 2>/dev/null; then
		bad "dmg: the volume is WRITABLE — the run-from-the-image claim is false"
		rm -f "$VOL/probe.txt"
	else
		say "    the volume is read-only (the system's own answer, not a mount flag this harness chose)"
	fi
	codesign --verify --strict "$VOL/Textoryx.app" 2>/dev/null \
		|| bad "dmg: the app inside the image does not verify"
	local a b
	a=$(md5 -q "$VOL/LICENSE"); b=$(md5 -q "$PORT/Resources/LICENSE")
	[[ $a == $b ]] || bad "dmg: the license on the volume is not Resources/LICENSE"
	say "    LICENSE $a — the GPL text the reference installs beside its exe, where Finder shows it"
	unmount_dmg
	no_instances "dmg"
}

step_run() {
	say "--- run: launched from the mounted read-only image, with a settings dir that never existed"
	[[ -f $DMG ]] || { bad "run: run the sign step first"; return; }
	mount_dmg "$DMG" || return
	local cfg=$WORK/run-cfg inst=$WORK/run-inst log=$WORK/run.log file=$WORK/run.txt
	rm -rf "$cfg" "$inst" "$log" "$file"; mkdir -p "$cfg" "$inst"
	print -r -- "launched from a read-only volume" > "$file"
	NPP_QA_NO_DOCK=1 NPP_QA_INSTANCE_DIR="$inst" "$VOL/Textoryx.app/Contents/MacOS/Textoryx" \
		"-settingsDir=$cfg" "$file" -nosession < /dev/null > "$log" 2>&1 &
	local pid=$! i
	for i in $(seq 1 90); do
		kill -0 "$pid" 2>/dev/null || break
		grep -q "receiver listening" "$log" 2>/dev/null && break
		sleep 1
	done
	if ! grep -q "receiver listening" "$log"; then
		bad "run: the launch from the image never reached its instance receiver"
		tail -6 "$log" 2>/dev/null | sed 's/^/        /' >&2
	else
		say "    reached the instance receiver in ${i}s: $(grep -m1 'receiver listening' "$log" | sed 's/^.*Textoryx\[[0-9]*:[0-9]*\] //')"
		[[ -S $inst/nppInstance.sock ]] || bad "run: no socket at $inst/nppInstance.sock"
	fi
	# The launch line is the port's identity in one sentence: the release of THIS
	# project the person installed, then the upstream release that code was ported
	# from. Both are required — the bundle's version agreeing with the first half is
	# the disagreement a user finds in Finder, and a missing second half would leave
	# a reader comparing the dialog with a plugin's compatibility answer and finding
	# no number in common.
	[[ -n $UPSTREAM ]] || bad "run: the version block in NppCore/src/NppCore.cpp is not readable, so the launch line cannot be checked"
	grep -qF "Textoryx v$VERSION (port of Notepad++ $UPSTREAM) — NppCore linked" "$log" \
		|| bad "run: the launch does not report the port's $VERSION ported from $UPSTREAM — the bundle's version, the version block and the app's own line disagree"
	local n=$(grep -c "FAIL:" "$log")
	[[ ${n:-0} == 0 ]] || bad "run: $n FAIL line(s) in the launch from the image"
	# The user's own settings tree must be untouched by a launch that was told where
	# to write, and the bundle inside the image must not have gained a file.
	local n_written=$(find "$cfg" -type f | wc -l | tr -d ' ')
	[[ $n_written != 0 ]] || bad "run: the launch wrote nothing into $cfg — where did its settings go?"
	say "    the settings directory holds $n_written file(s), including $(find "$cfg" -type f | head -1 | xargs -I{} basename {})"
	[[ -e "$VOL/probe.txt" ]] && bad "run: the app wrote into the volume"
	qa_end "$pid"
	unmount_dmg
	no_instances "run"
}

step_zip() {
	say "--- zip: the portable package, unpacked and verified"
	[[ -f $ZIP ]] || { bad "zip: run the sign step first"; return; }
	rm -rf "$WORK/unz"; mkdir -p "$WORK/unz"
	ditto -x -k "$ZIP" "$WORK/unz" || bad "zip: ditto could not unpack $ZIP"
	local got="$WORK/unz/Textoryx.app"
	[[ -x $got/Contents/MacOS/Textoryx ]] || { bad "zip: the archive has no Textoryx.app"; return; }
	if codesign --verify --strict "$got" 2>/dev/null; then
		say "    the unpacked bundle verifies — ditto preserved the permissions and symlinks the signature covers"
	else
		bad "zip: the unpacked bundle FAILS verification — the archive lost something the signature covers"
		codesign --verify --strict --verbose=2 "$got" 2>&1 | tail -3 | sed 's/^/        /' >&2
	fi
	local a b
	a=$(codesign -dvvv "$got" 2>&1 >/dev/null | grep -m1 "^CDHash=")
	b=$(codesign -dvvv "$STAGED" 2>&1 >/dev/null | grep -m1 "^CDHash=")
	[[ -n $a && $a == $b ]] || bad "zip: the unpacked bundle's CDHash ($a) is not the staged one's ($b)"
	[[ $(plutil -extract CFBundleVersion raw "$got/Contents/Info.plist") == $VERSION ]] \
		|| bad "zip: the unpacked bundle's version is not $VERSION"
	rm -rf "$WORK/unz"
	no_instances "zip"
}

# launch <log> <cfg> <inst> [file...] — one accessory launch, its pid echoed.
launch() {
	local log=$1 cfg=$2 inst=$3 bin=$4; shift 4
	mkdir -p "$cfg" "$inst"
	NPP_QA_NO_DOCK=1 NPP_QA_INSTANCE_DIR="$inst" "$bin" "-settingsDir=$cfg" -nosession \
		"$@" < /dev/null > "$log" 2>&1 &
	print -r -- $!
}

step_markers() {
	say "--- markers: asNotepad.xml in the settings directory, measured as behaviour"
	# The reference reads the marker from its install directory, which Windows lets a
	# user write into. A signed bundle cannot be written into (see `seal`), so the port
	# also reads it from the settings directory. The outside-visible consequence is the
	# one winmain.cpp:854-858 gives it: asNotepad style is always its own instance, so
	# a second launch never hands its files to the first. Everything else about the two
	# arms is the same launch, including the shared instance directory.
	local bin=$REL_BIN
	local -a arms=(no-marker with-marker)
	local arm i
	local handed alive
	for arm in "${arms[@]}"; do
		local d=$WORK/marker-$arm
		local cfg=$d/cfg inst=$d/inst a=$d/a.log b=$d/b.log file=$d/one.txt
		rm -rf "$d"; mkdir -p "$cfg" "$inst" "$d"
		print -r -- "a file for the handoff" > "$file"
		[[ $arm == with-marker ]] && print -r -- '<?xml version="1.0" encoding="UTF-8" ?>' > "$cfg/asNotepad.xml"
		local pa=$(launch "$a" "$cfg" "$inst" "$bin")
		for i in $(seq 1 60); do
			grep -q "receiver listening" "$a" 2>/dev/null && break
			sleep 1
		done
		grep -q "receiver listening" "$a" || bad "markers/$arm: the first launch never came up"
		local pb=$(launch "$b" "$cfg" "$inst" "$bin" "$file")
		for i in $(seq 1 40); do
			kill -0 "$pb" 2>/dev/null || break
			grep -q "handed .* to the first instance" "$b" 2>/dev/null && break
			sleep 1
		done
		# "Did it hand off and exit" and "is it still its own window" are the same
		# observation from two sides, and both are outside evidence: the port's own
		# trace line for the handoff (main.mm:366, the port's counterpart of
		# winmain.cpp:903-940), and whether the process is still there.
		handed=no alive=no
		grep -q "handed .* to the first instance" "$b" 2>/dev/null && handed=yes
		kill -0 "$pb" 2>/dev/null && alive=yes
		qa_end "$pb"; qa_end "$pa"
		if [[ $arm == no-marker ]]; then
			[[ $handed == yes ]] || bad "markers/no-marker: the second launch did not hand off — this arm cannot show what the marker changes"
			[[ $alive == no ]] || bad "markers/no-marker: the second launch stayed alive after handing off"
			say "    no marker: the second launch handed its file to the first instance and exited"
		else
			[[ $handed == no ]] || bad "markers/with-marker: asNotepad.xml in the settings directory changed nothing — the second home is not being read"
			[[ $alive == yes ]] || bad "markers/with-marker: the second launch did not become its own instance"
			say "    with the marker in the settings directory: the second launch is its own instance, as winmain.cpp:854-858 asks"
		fi
	done
	no_instances "markers"
}

step_plugins() {
	say "--- plugins: the same bundle signed with the entitlement and without it"
	# The one entitlement with a behaviour behind it. The hardened runtime's library
	# validation refuses any image not signed by the host's team; the port ships no
	# plugins of its own, so with validation on the plugin subsystem loads nothing.
	# Measured by signing one staged bundle twice and launching both.
	local dbg=$WORK/ctl
	rm -rf "$WORK/ent" "$dbg"
	run_package plugins sign --out "$WORK/ent"
	run_package plugins sign --out "$dbg"
	# The control arm: the same staging directory, resigned with no entitlements at
	# all. `--resign-without-entitlements` is the tool's only option that exists for
	# this comparison, and it is what makes "the entitlement is load-bearing" a
	# measurement instead of a comment.
	run_package plugins sign --out "$dbg" --resign-without-entitlements
	local ctl_flags
	codesign -d --entitlements "$WORK/ctl.plist" "$dbg/stage/Textoryx.app" >/dev/null 2>&1
	ctl_flags=$(codesign -dvvv "$dbg/stage/Textoryx.app" 2>&1 >/dev/null | grep -m1 -o 'flags=0x[0-9a-f]*([^)]*)')
	if grep -q "disable-library-validation" "$WORK/ctl.plist" 2>/dev/null; then
		bad "plugins: the control arm still carries the entitlement — the comparison would be meaningless"
	else
		say "    control arm: $ctl_flags with no entitlements"
	fi
	local arm i loaded ready lines
	for arm in ent ctl; do
		local app=$WORK/$arm/stage/Textoryx.app
		local cfg=$WORK/$arm-cfg inst=$WORK/$arm-inst log=$WORK/$arm.log
		rm -rf "$cfg" "$inst" "$log"; mkdir -p "$cfg" "$inst" "$cfg/plugins"
		ditto "$PLUGIN" "$cfg/plugins/NppSamplePlugin.bundle"
		local pid=$(launch "$log" "$cfg" "$inst" "$app/Contents/MacOS/Textoryx")
		for i in $(seq 1 40); do
			kill -0 "$pid" 2>/dev/null || break
			[[ $arm == ent ]] && grep -q "plugin(s) loaded" "$log" 2>/dev/null && break
			[[ $arm == ctl ]] && grep -q "receiver listening" "$log" 2>/dev/null && break
			sleep 1
		done
		loaded=no ready=no lines=$(wc -l < "$log" | tr -d ' ')
		grep -q "plugin(s) loaded" "$log" 2>/dev/null && loaded=yes
		grep -q "receiver listening" "$log" 2>/dev/null && ready=yes
		if [[ $arm == ent ]]; then
			[[ $loaded == yes ]] || bad "plugins: with the entitlement the plugin did NOT load"
			[[ $ready == yes ]] || bad "plugins: with the entitlement the launch did not complete"
			say "    entitled: $lines lines, $(grep -m1 'plugin(s) loaded' "$log" | sed 's/^.*NppPluginsManager: //')"
		else
			[[ $loaded == no ]] || bad "plugins: WITHOUT the entitlement the plugin loaded — the entitlement is not what this phase says it is"
			[[ $ready == no ]] || bad "plugins: WITHOUT the entitlement the launch completed — library validation is not in force"
			say "    without it: $lines lines, no window, no receiver, no plugin"
			grep -m1 "sandbox_extension_issue_file_to_process" "$log" | sed 's/^/        the system says: /' >&2
		fi
		qa_end "$pid"
		rm -f "$inst"/*.sock(N)
	done
	no_instances "plugins"
}

# run_suite <tag> <binary> — the editor suite with no corpus, against the pinned total.
run_suite() {
	local tag=$1 bin=$2
	local cfg=$WORK/$tag-cfg inst=$WORK/$tag-inst log=$WORK/$tag.log
	rm -rf "$cfg" "$inst" "$log"; mkdir -p "$cfg" "$inst"
	# The cwd is part of the suite's contract: NppSelfTest.cpp opens
	# Resources/localization/english.xml relative to the cwd and skips its four
	# english.xml checks when that open fails, so a suite run from anywhere else
	# reports 195 and calls it a pass — which is what this step reported when it
	# was launched from qa/phase81 rather than from the port root. PWD is exported
	# to match, so the port's startup-directory read answers from it instead of
	# opening the directory, the read macOS guards inside ~/Desktop (qa/phase92).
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
	if ! grep -q "NppEditorView self-test:" "$log"; then
		bad "$tag: the suite never finished — the process was gone before the third summary"
		cp "$log" "$OUT/$tag-died.log" 2>/dev/null
		tail -6 "$log" 2>/dev/null | sed 's/^/        /' >&2
		return
	fi
	local line got
	for line in "NppCore self-test|$TOTAL_CORE" "NppBuffer self-test|$TOTAL_BUFFER" \
	           "NppEditorView self-test|$TOTAL_WITHOUT_CORPUS"; do
		got=$(grep "${line%%|*}:" "$log" | tail -1 | sed 's/^.*Textoryx\[[0-9]*:[0-9]*\] //')
		[[ -n $got ]] || { bad "$tag: no '${line%%|*}:' line in $log"; continue; }
		[[ $got == *"ALL ${line##*|} checks"* ]] \
			|| bad "$tag: ${line%%|*} answered '$got', not the pinned ${line##*|}"
		say "    $got"
	done
	local n=$(grep -c "FAIL:" "$log")
	[[ ${n:-0} == 0 ]] || { bad "$tag: $n FAIL line(s)"; grep "FAIL:" "$log" | head -4 | sed 's/^/        /' >&2; }
}

step_suite() {
	say "--- suite: the packaged bundle — staged, hardened, entitled"
	# The Debug bundle carries the suite (it is compiled out of Release, for the reason
	# AGENTS.md's Dock constraint gives), and it is staged and signed by the same tool
	# and the same flags as the artifact: the question is whether the hardened signature
	# and the entitlements let a sealed bundle do everything the build tree's does.
	run_package suite sign --config Debug --out "$WORK/dbg"
	# The suite's own fixtures. Three of its checks dlopen the test plugin bundles that
	# Xcode builds *beside* the app, in the products directory (`AppDelegate.mm:30232`
	# reads the app's parent), and a package does not ship test fixtures — the reference
	# does not ship them either, they are the counterpart of the build tree's bin\ folder.
	# So they are placed beside the staged bundle for this run, outside the bundle, where
	# they cannot touch the seal (`seal` checks that separately).
	local fixture
	for fixture in NppSamplePlugin NppTestPlugin NppWinStylePlugin; do
		ditto "$PORT/build/Products/Debug/$fixture.bundle" \
			"$WORK/dbg/stage/$fixture.bundle" \
			|| bad "suite: the $fixture fixture is not built"
	done
	run_suite suite "$WORK/dbg/stage/Textoryx.app/Contents/MacOS/Textoryx"
	no_instances "suite"
}

step_baseline() {
	say "--- baseline: the build tree's suite, no corpus"
	run_suite baseline "$DBG_BIN"
	no_instances "baseline"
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

[[ -x $REL_BIN ]] || { bad "the Release bundle is not built: $REL_BIN"; exit 1; }
[[ -x $DBG_BIN ]] || { bad "the Debug bundle is not built: $DBG_BIN"; exit 1; }
[[ -x $PLUGIN/Contents/MacOS/NppSamplePlugin ]] || { bad "the example plugin is not built: $PLUGIN"; exit 1; }
[[ -f $ENTITLEMENTS ]] || { bad "the entitlements file is missing: $ENTITLEMENTS"; exit 1; }

# Measuring next to a running instance proves nothing, and this harness's own cleanup
# would kill it — so refuse to start instead.
if [[ $(count_instances) != 0 ]]; then
	bad "an instance of the port is already running — end it first"
	exit 1
fi

rm -rf "$WORK"; mkdir -p "$WORK"
DOCK_BEFORE=$(dock_count)
snapshot_real_tree "$TREE_BEFORE"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null
say "witnesses: Dock $DOCK_BEFORE of our tiles · the user's settings tree snapshotted · session.xml $(cat "$SESSION_BEFORE")"
say "version $VERSION · architecture $ARCH"

for s in "${steps[@]}"; do
	function_name="step_$s"
	if (( ! $+functions[$function_name] )); then
		bad "no such step: $s  (try: ${ALL_STEPS[*]})"
		continue
	fi
	$function_name
done

unmount_dmg
SESS_BEFORE=$(cat "$SESSION_BEFORE")
DOCK_AFTER=$(dock_count)
snapshot_real_tree "$TREE_AFTER"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_AFTER" 2>/dev/null
say ""
if diff -q "$TREE_BEFORE" "$TREE_AFTER" >/dev/null 2>&1; then
	say "user's settings tree: identical to before"
else
	bad "the user's settings tree changed:"
	diff "$TREE_BEFORE" "$TREE_AFTER" | head -12 | sed 's/^/        /' >&2
fi
if [[ $(cat "$SESSION_BEFORE") == $(cat "$SESSION_AFTER") ]]; then
	say "user's session.xml: untouched ($(cat "$SESSION_AFTER"))"
else
	bad "the user's session.xml changed ($SESS_BEFORE) -> ($(cat "$SESSION_AFTER"))"
fi
if [[ $DOCK_AFTER == $DOCK_BEFORE ]]; then
	say "Dock: $DOCK_AFTER of our tiles, exactly the $DOCK_BEFORE it started with"
else
	bad "the Dock went from $DOCK_BEFORE of our tiles to $DOCK_AFTER"
fi
no_instances "the end of the run"

(( ${KEEP:-0} == 1 )) || rm -rf "$WORK"

say ""
if (( fail == 0 )); then
	say "Phase 81: OK — ${#steps[@]} step(s) green; $VERSION signed with the hardened runtime, the seal proven by breaking it, the entitlement proven by its absence, $TOTAL_WITHOUT_CORPUS checks in the packaged bundle"
else
	say "Phase 81: $fail failure(s)"
fi
exit $(( fail > 0 ))
