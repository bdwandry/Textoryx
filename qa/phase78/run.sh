#!/bin/zsh
# Phase-78 QA harness — the Windows feature surface, item by item, with no row unexplained.
#
# Phase 78 is the full-feature checklist regression. It ports nothing. What it does is ask the
# question seventy-seven phases of per-feature work never asked in one piece: not "does the
# port's File menu work" (Phase 22 proved that) but "is EVERYTHING the Windows version offers
# either offered here, or written down as a decision". The answer had to be generated rather
# than typed, because a checklist a person writes is a checklist of the things that person
# remembered.
#
# The spine is therefore the menu resource the Windows application loads —
# `IDR_M30_MENU` in PowerEditor/src/Notepad_plus.rc (Notepad_plus_Window.cpp:77), plus the tray
# popup's `IDR_SYSTRAYPOPUP_MENU` — parsed to 699 rows and 481 distinct command numbers, every
# `IDM_*` resolved through menuCmdID.h to its number. Numbers, not names: the port builds
# several menus by arithmetic (`IDM_LANG + i`, `IDM_VIEW_FOLD_1 + i`), so a name-based diff
# would invent hundreds of gaps that are not there.
#
# The port's side is not source-grepping either. NPP_QA_P78_MENU_DUMP asks the running
# application to write its own menu tree, walked through NppMenuNode — the four positional
# questions (GetMenuItemCount/GetMenuString/GetSubMenu/GetMenuItemID) that
# NppParameters::getCmdIdFromMenuEntryItemName asks a menu when it resolves contextMenu.xml —
# plus the access-key position, because Windows keeps the mnemonic inside the label and the
# port carries it out-of-band. Both sides of the join are "what the application shows".
#
#   idmap       the two id spaces are the same numbers (531 IDM_* names, plus the IDCMD block
#               the reference keeps in resource.h and the port moved into menuCmdID.h). This is
#               what licenses using the reference's resource as the port's checklist: shortcuts.
#               xml, contextMenu.xml, the toolbar and the plugin API all carry those numbers.
#   ref         the resource, parsed and resolved — and the counts pinned (90 popups, 581
#               commands, 481 distinct ids, 45 separators, 699 rows), so a reference move that
#               changes the surface is visible instead of silently re-drawing the checklist.
#   dump        one sandboxed launch, asked for its own tree; the file is the port's side of
#               every check below.
#   join        every resource row gets a verdict: parity, delta, refused, or GAP. A gap fails
#               the run. Rows the boot removes for BOTH products (the resource carries two
#               "&Language" popups and Notepad_plus.cpp:280-287 deletes one) are derived, not
#               typed; rows that differ only because a person decided so live in
#               golden/decisions.tsv, four of them, each citing the reference's own code.
#   shape       the strongest check here: the resource's row sequence and the port's are walked
#               together and must match element for element — kind, label, command, access key.
#               The only rows either side may have alone are runtime-region rows the reference
#               itself adds (Plugins Admin, plugin commands, the window list, the drop list,
#               saved macros, user commands, UDL and external languages, recent files — each
#               cited to the line that inserts it) and resource rows a decision accounts for,
#               along with a separator either of them took with it (which is exactly what
#               Notepad_plus.cpp:572-581's DeleteMenu calls do).
#   tray        the tray popup, compared as its own spine, item for item.
#   keys        the other half of the surface: Parameters.cpp's two hard-coded default
#               key tables, winKeyDefs (369 rows, the accelerator table and the Shortcut
#               Editor's Main-menu tab) and scintKeyDefs (100 rows), compared row for row
#               against the port's copies — same key, same command, same Ctrl/Alt/Shift,
#               same display name, same order. The port's suite pins the row counts and
#               the live key handling; only a comparison against the reference can show
#               that each row's contents are still the reference's, and that matters more
#               than a menu label does: shortcuts.xml stores only the rows the user
#               changed, so the shipped defaults are part of the file format. Every id in
#               them resolves to the same number in both products (the three IDC_* ones
#               from the reference's resource.h IDCMD block, which the port moved into its
#               menuCmdID.h), and the 74 VK_* tokens the tables use are Microsoft's
#               winuser.h numbers in the port's transcription. The 19 commented rows inside
#               the two tables — 13 in the menu table, and the 6 Scintilla ones being
#               Ctrl+X, Ctrl+C and Ctrl+V plus their Shift variants, which the reference
#               leaves to the system rather than intercepting — are disabled in both.
#   checklist   golden/checklist.tsv re-derived into a scratch directory and required
#               byte-identical: no row moved, appeared or vanished.
#   stale       the other half of an honest decisions table: an entry whose difference has gone
#               is a lie by omission, so it fails too.
#   report      docs/FEATURE_CHECKLIST.md regenerated elsewhere and required identical — the
#               document is generated from the data, so it cannot drift from what was measured.
#   suite       the editor suite with both corpora: 199 / 159 / 3559. This phase changed one
#               displayed label and one assertion, so the earlier family is the regression
#               proof, not a formality.
#   baseline    the suite with no corpus: 3460, the number every earlier harness pins.
#
# Every launch carries NPP_QA_NO_DOCK=1 and its own -settingsDir and NPP_QA_INSTANCE_DIR
# (AGENTS.md hard constraint 8: one launch owns exactly one Dock spot; the measured way to own
# none is the accessory policy), and the harness ends every instance it starts (hard
# constraint 6). The user's settings tree, session.xml and Dock are witnessed before and after:
# a run that moves any of them fails even if every check above passed. Nothing here touches the
# CrossOver reference — this phase needs no screenshot, because both sides of the comparison
# are data the two applications write about themselves.
#
# Usage:  ./run.sh                    every step (~30 s measured: three sandboxed launches
#                                     and the rest is pure Python — the checklist needs no
#                                     build, no corpus and no screenshot)
#         ./run.sh dump join          only these steps
#         ./run.sh --list             the step names
#
# Env:   KEEP=1  leave /tmp/p78-qa in place (the sandbox, the logs, the dump)

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
OUT="$PORT/qa/phase78"
WORK=/tmp/p78-qa
TOOL="$OUT/checklist.py"

# The resource's own counts, pinned. If Notepad++ upstream adds a menu item, `ref` still parses
# it — and this line is where the phase notices the surface it is checking changed shape.
REF_POPUPS=90
REF_ITEMS=581
REF_IDS=481
REF_SEPS=45
REF_ROWS=699
# What the port's own launch reports, and the arithmetic that reconciles the two:
#   716 resource rows − 101 (the &Language popup the boot removes) − 1 (the ▼ placeholder
#   child) − 2 (the updater rows Notepad_plus.cpp:572-581 deletes) + 1 (Plugins Admin,
#   PluginsManager.cpp:626-632) + 8 (the tray popup, its own resource) = 621.
# That was the pin Phase 78 set on 2026-12-15, when no helper shipped and _buildHelpMenu
# deleted the updater's rows. Phase 103 ships the helper, so the trio comes back live —
# the two rows (Update Textoryx, Set Updater Proxy...) and the separator they leave
# behind, the same three p71's menu9=9 / menu12=12 counts — and the pin moves by exactly
# that three. Measured 2026-12-25: 487 items + 88 popups + 46 separators + 3 menu-bar
# glyphs = 624, the Help popup carrying twelve rows.
DUMP_ROWS=624
# The suite's totals, exactly as every earlier harness expects them — 31 higher than the
# numbers this phase first pinned, because Phase 79's accessibility block runs on every
# launch and so belongs to the baseline rather than to a corpus.
# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
# they belong to the baseline rather than to a corpus, and every harness here took
# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
TOTAL_WITH_BOTH=3559
TOTAL_WITHOUT_CORPUS=3460
TOTAL_CORE=199
TOTAL_BUFFER=159
# The verdicts, pinned too: 567 rows match item for item, 5 are decided, 0 are unexplained.
# 566/6 was the rebrand's pin: the Textoryx rename moved the two rows whose label names
# the application itself ("Read-Only in Notepad++" and "About Notepad++") from parity to
# decided — the Windows resource still spells them with the upstream's name, so the
# difference is real and it is written down (golden/decisions.tsv). 567/5 is Phase 103's:
# the shipped helper makes "Set Updater Proxy..." visible again under the reference's own
# label, so it is parity now and its decisions entry is retired; "Update Notepad++" stays
# decided — its label names the application, and the rebrand renamed it.
EXPECT_PARITY=567
EXPECT_DELTA=5
EXPECT_GAPS=0
# The two default-key tables, as the reference states them. 369/119 is also what the
# port's own p45 suite pins from inside the port; the two agreeing is the check.
KEYS_WIN=369
KEYS_WIN_KEYED=119
KEYS_SCI=100
KEYS_SCI_KEYED=70
KEYS_VK=74

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p78-tree-before.txt
TREE_AFTER=/tmp/p78-tree-after.txt
SESSION_BEFORE=/tmp/p78-session-before.md5
SESSION_AFTER=/tmp/p78-session-after.md5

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

ALL_STEPS=(idmap ref dump join shape tray keys checklist stale report suite baseline)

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
	bad "$what: $n instance(s) of this build tree still running — the step must leave none"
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

# run_tool <step> <mode> [args...] — one mode of checklist.py, its output echoed, its exit
# status the step's verdict. Every mode already prints its own FAIL lines, so there is nothing
# to re-parse except "did it say OK".
run_tool() {
	local step=$1 mode=$2; shift 2
	local out
	out=$(cd "$PORT" && NPP_QA_P78_DUMP="$WORK/menu-tree.tsv" python3 "$TOOL" "$mode" "$@" 2>&1)
	local rc=$?
	print -u2 -- "$out" | sed 's/^/    /'
	[[ $rc == 0 ]] || bad "$step: checklist.py $mode exited $rc"
	return $rc
}

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

step_idmap() {
	say "--- idmap: are the two products speaking the same command numbers?"
	run_tool idmap idmap
	no_instances "idmap"
}

step_ref() {
	say "--- ref: the Windows feature surface, parsed out of the resource"
	local out
	out=$(cd "$PORT" && python3 "$TOOL" ref 2>&1)
	[[ $? == 0 ]] || { print -u2 -- "$out" | sed 's/^/    /'; bad "ref: the resource did not parse"; return; }
	print -u2 -- "$out" | sed -n '1,4p' | sed 's/^/    /'
	local got
	got=$(print -r -- "$out" | grep -o "[0-9]* POPUP," | cut -d' ' -f1)
	[[ $got == $REF_POPUPS ]] || bad "ref: $got POPUPs, expected $REF_POPUPS — the surface changed"
	got=$(print -r -- "$out" | grep -o "[0-9]* MENUITEM," | cut -d' ' -f1)
	[[ $got == $REF_ITEMS ]] || bad "ref: $got MENUITEMs, expected $REF_ITEMS — the surface changed"
	got=$(print -r -- "$out" | grep -o "[0-9]* SEPARATOR" | cut -d' ' -f1)
	[[ $got == $REF_SEPS ]] || bad "ref: $got SEPARATORs, expected $REF_SEPS — the surface changed"
	got=$(print -r -- "$out" | grep -o "[0-9]* distinct command ids" | cut -d' ' -f1)
	[[ $got == $REF_IDS ]] || bad "ref: $got distinct ids, expected $REF_IDS — the surface changed"
	got=$(print -r -- "$out" | grep -o "[0-9]* rows below the menu bar" | cut -d' ' -f1)
	[[ $got == $REF_ROWS ]] || bad "ref: $got rows, expected $REF_ROWS — the surface changed"
	say "    counts pinned: $REF_POPUPS popups, $REF_ITEMS commands, $REF_IDS distinct ids, $REF_SEPS separators, $REF_ROWS rows"
	no_instances "ref"
}

step_dump() {
	say "--- dump: one sandboxed launch, asked to describe its own menus"
	local cfg=$WORK/cfg inst=$WORK/inst log=$WORK/dump.log
	rm -rf "$cfg" "$inst" "$log" "$WORK/menu-tree.tsv"; mkdir -p "$cfg" "$inst"
	NPP_QA_P78_MENU_DUMP="$WORK/menu-tree.tsv" NPP_QA_NO_DOCK=1 NPP_QA_INSTANCE_DIR="$inst" \
		"$BIN" "-settingsDir=$cfg" -nosession < /dev/null > "$log" 2>&1 &
	local pid=$! i
	for i in $(seq 1 60); do
		[[ -s $WORK/menu-tree.tsv ]] && break
		kill -0 "$pid" 2>/dev/null || break
		sleep 0.5
	done
	qa_end "$pid"
	if [[ ! -s $WORK/menu-tree.tsv ]]; then
		bad "dump: the launch wrote no tree — the seam is dead"
		tail -6 "$log" 2>/dev/null | sed 's/^/        /' >&2
		return
	fi
	local rows=$(grep -vc '^#' "$WORK/menu-tree.tsv")
	local n_item=$(grep -c $'\titem\t' "$WORK/menu-tree.tsv")
	local n_pop=$(grep -c $'\tpopup\t' "$WORK/menu-tree.tsv")
	local n_sep=$(grep -c $'\tsep\t' "$WORK/menu-tree.tsv")
	local n_glyph=$(grep -c $'\tglyph\t' "$WORK/menu-tree.tsv")
	say "    $rows rows: $n_item items, $n_pop popups, $n_sep separators, $n_glyph menu-bar glyphs"
	# Pinned, because the join's arithmetic has to close: the resource's 716 rows minus the
	# 101 of the &Language popup the boot removes, minus the ▼ placeholder child and the two
	# updater rows a reference rule deletes, plus Plugins Admin and the tray popup's 8, is
	# exactly this number. If any of those moves, this line says so before the join does.
	[[ $rows == $DUMP_ROWS ]] || bad "dump: $rows rows, expected $DUMP_ROWS — the port's surface changed shape"
	[[ $n_glyph == 3 ]] || bad "dump: $n_glyph glyphs, expected 3 (the resource's ＋ ▼ ✕ after \"&?\")"
	# The header is the port stating the two boot decisions the resource cannot answer
	# statically. They are pinned because the whole join keys off them.
	grep -q $'^# langMenuCompact\tyes$' "$WORK/menu-tree.tsv" \
		|| bad "dump: langMenuCompact is not the reference's default (Parameters.h:812 true) — $(grep langMenuCompact "$WORK/menu-tree.tsv")"
	grep -q $'^# excludedLanguages\t0$' "$WORK/menu-tree.tsv" \
		|| bad "dump: a fresh settings dir should exclude no language — $(grep excludedLanguages "$WORK/menu-tree.tsv")"
	grep -q "p78-dump: wrote" "$log" || bad "dump: no p78-dump line in the log"
	no_instances "dump"
}

step_join() {
	say "--- join: every resource row, with its verdict"
	local out
	out=$(cd "$PORT" && NPP_QA_P78_DUMP="$WORK/menu-tree.tsv" python3 "$TOOL" join 2>&1)
	local rc=$?
	print -u2 -- "$out" | sed 's/^/    /'
	local got
	got=$(print -r -- "$out" | grep -o "parity=[0-9]*" | cut -d= -f2)
	[[ $got == $EXPECT_PARITY ]] || bad "join: parity=$got, expected $EXPECT_PARITY"
	got=$(print -r -- "$out" | grep -o "delta=[0-9]*" | cut -d= -f2)
	[[ $got == $EXPECT_DELTA ]] || bad "join: delta=$got, expected $EXPECT_DELTA"
	got=$(print -r -- "$out" | grep -o "gap=[0-9]*" | cut -d= -f2)
	[[ $got == $EXPECT_GAPS ]] || bad "join: gap=$got — an unexplained row is the whole failure this phase exists to catch"
	[[ $rc == 0 ]] || bad "join: checklist.py join exited $rc"
	no_instances "join"
}

step_shape() {
	say "--- shape: is each menu the resource's menu, in order?"
	run_tool shape shape
	no_instances "shape"
}

step_tray() {
	say "--- tray: the tray popup's own spine"
	run_tool tray tray
	no_instances "tray"
}

step_keys() {
	say "--- keys: the shipped default keys, row for row"
	local out
	out=$(cd "$PORT" && python3 "$TOOL" keys 2>&1)
	local rc=$?
	print -u2 -- "$out" | sed 's/^/    /'
	[[ $rc == 0 ]] || bad "keys: the two products' key tables differ"
	# The counts, pinned. 369 rows / 119 keyed is the number the port's own p45 suite
	# pins from inside the port; here it is the reference's number read out of the
	# reference, and the two agreeing is the point. 100 rows and 70 keyed is the
	# Scintilla table's half of the same claim.
	local line got
	line=$(print -r -- "$out" | grep "menu rows carry a default key")
	[[ $line == *"$KEYS_WIN_KEYED of $KEYS_WIN menu rows carry a default key; \
$KEYS_SCI_KEYED of $KEYS_SCI Scintilla rows"* ]] \
		|| bad "keys: the keyed-row counts moved: '$line'"
	got=$(print -r -- "$out" | grep -o "[0-9]* distinct VK_\* tokens" | cut -d' ' -f1)
	[[ $got == $KEYS_VK ]] || bad "keys: $got VK_* tokens, expected $KEYS_VK"
	no_instances "keys"
}

step_checklist() {
	say "--- checklist: golden/checklist.tsv re-derived and compared"
	run_tool checklist checklist "$WORK/checklist-derived.tsv"
	no_instances "checklist"
}

step_stale() {
	say "--- stale: does every decision still explain a real difference?"
	run_tool stale stale
	no_instances "stale"
}

step_report() {
	say "--- report: docs/FEATURE_CHECKLIST.md regenerated and compared"
	local out
	out=$(cd "$PORT" && NPP_QA_P78_DUMP="$WORK/menu-tree.tsv" NPP_QA_P78_OUT="$WORK/doc" \
		python3 "$TOOL" report 2>&1)
	local rc=$?
	print -u2 -- "$out" | sed 's/^/    /'
	[[ $rc == 0 ]] || bad "report: the committed document differs from the data, or the generator failed"
	diff -q "$WORK/doc/FEATURE_CHECKLIST.md" "$PORT/docs/FEATURE_CHECKLIST.md" >/dev/null 2>&1 \
		|| bad "report: the regenerated document differs from docs/FEATURE_CHECKLIST.md"
	no_instances "report"
}

# run_suite <tag> <corpus> — one sandboxed launch of the suite. Phase 78 adds no checks of its
# own (its checks are the join above, which needs a normal launch, not a suite launch), so
# these two steps are the regression proof: the phase changed one displayed menu label and one
# assertion about it, and the family must still report the numbers each harness was written
# against.
run_suite() {
	local tag=$1 which=$2 want=$3
	local cfg=$WORK/$tag-cfg inst=$WORK/$tag-inst log=$WORK/$tag.log
	rm -rf "$cfg" "$inst" "$log"; mkdir -p "$cfg" "$inst"
	local -a envv=(NPP_QA_SELFTEST=1 NPP_QA_NO_DOCK=1 NPP_QA_INSTANCE_DIR="$inst")
	[[ $which == both ]] && envv+=(NPP_QA_P77_GOLDEN="$PORT/qa/phase77/golden" \
		NPP_QA_P76_GOLDEN="$PORT/qa/phase76/golden" NPP_QA_P76_OUT="$WORK/rewrite")
	# The cwd is part of the suite's contract — see qa/phase92's step_suite: the four
	# english.xml checks are skipped when the relative open fails, so a suite run
	# elsewhere reports 195 against the pinned 199.
	( cd "$PORT" && exec env PWD="$PORT" "${envv[@]}" "$BIN" "-settingsDir=$cfg" -nosession ) \
		< /dev/null > "$log" 2>&1 &
	local pid=$! i
	for i in $(seq 1 400); do
		kill -0 "$pid" 2>/dev/null || break
		grep -q "NppEditorView self-test:" "$log" 2>/dev/null && break
		sleep 1
	done
	# How the process ended, settled before anything is said about it. `qa_end` is what
	# normally ends it, and the exit status is what separates the two failures this
	# branch can mean: a process that was killed by a signal, and one that quit on its
	# own in the middle of the suite. Without the status the message can only guess —
	# measured on 2026-12-10, three harnesses said "the process was gone" about a launch
	# that had in fact run eight seconds of the EditorView self-test and then stopped,
	# and the tail they printed was nothing but AppKit's `NSEventModifierFlagFunction`
	# noise, because that noise is what a menu rebuild emits and it fills any tail.
	local how
	if kill -0 "$pid" 2>/dev/null; then
		how="was still running when the wait ended and this harness ended it"
	else
		wait "$pid" 2>/dev/null
		local w=$?
		if (( w > 128 )); then
			how="died with signal $(kill -l $(( w - 128 )) 2>/dev/null || echo "$(( w - 128 ))")"
		else
			how="exited by itself with status $w"
		fi
	fi
	qa_end "$pid"
	if ! grep -q "NppEditorView self-test:" "$log"; then
		bad "$tag: the suite never finished — the process $how, before the third "
			"summary"
		cp "$log" "$OUT/$tag-died.log" 2>/dev/null
		# The last lines that are NOT the key-equivalent noise, which is what a tail of
		# this log otherwise shows, and how many instances are alive right now.
		grep -v "NSEventModifierFlagFunction" "$log" | tail -6 | sed 's/^/        /' >&2
		say "    (the whole log is kept at $OUT/$tag-died.log: $(wc -l < "$log" | tr -d ' ') line(s), $(pgrep -f "$PORT_PATTERN" | wc -l | tr -d ' ') instance(s) of this build alive)"
		return
	fi
	local line got
	# Pinned numbers, not "did it say ALL": NppSelfTest reads english.xml through a path
	# relative to the working directory, so a launch from anywhere but the port root used to
	# report a green run that had silently lost four checks.
	for line in "NppCore self-test|$TOTAL_CORE" "NppBuffer self-test|$TOTAL_BUFFER" \
	           "NppEditorView self-test|$want"; do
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
	say "--- suite: both corpora (the family this phase must not have broken)"
	run_suite suite both $TOTAL_WITH_BOTH
	no_instances "suite"
}

step_baseline() {
	say "--- baseline: the same suite with no corpus at all"
	run_suite baseline none $TOTAL_WITHOUT_CORPUS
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

if [[ -x $BIN ]]; then :; else
	bad "the Debug bundle is not built: $BIN"
	exit 1
fi

# Measuring next to a running instance proves nothing, and this harness's own cleanup would
# kill it — so refuse to start instead.
if [[ $(count_instances) != 0 ]]; then
	bad "an instance of this build tree is already running — end it first"
	exit 1
fi

rm -rf "$WORK"; mkdir -p "$WORK"
DOCK_BEFORE=$(dock_count)
snapshot_real_tree "$TREE_BEFORE"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null
say "witnesses: Dock $DOCK_BEFORE of our tiles · the user's settings tree snapshotted · session.xml $(cat "$SESSION_BEFORE")"

for s in "${steps[@]}"; do
	function_name="step_$s"
	if (( ! $+functions[$function_name] )); then
		bad "no such step: $s  (try: ${ALL_STEPS[*]})"
		continue
	fi
	$function_name
done

# The witnesses, again. A run that moved any of them is a failing run whatever the checks said.
DOCK_AFTER=$(dock_count)
snapshot_real_tree "$TREE_AFTER"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_AFTER" 2>/dev/null
# Both digests are read only AFTER the after-snapshot is written. They were read before it
# once, which made the line below compare this run's before-digest against a file the
# PREVIOUS run had left behind — a check that could not see a change this run made, and
# still printed "untouched" with a digest that was simply stale. Found on 2026-12-13 by
# qa/phase94's run of this gate: the digest it printed was not the tree's current one.
SESS_BEFORE=$(cat "$SESSION_BEFORE")
SESS_AFTER=$(cat "$SESSION_AFTER")
say ""
if diff -q "$TREE_BEFORE" "$TREE_AFTER" >/dev/null 2>&1; then
	say "user's settings tree: identical to before"
else
	bad "the user's settings tree changed:"
	diff "$TREE_BEFORE" "$TREE_AFTER" | head -12 | sed 's/^/        /' >&2
fi
if [[ $(cat "$SESSION_BEFORE") == $(cat "$SESSION_AFTER") ]]; then
	say "user's session.xml: untouched ($SESS_AFTER)"
else
	bad "the user's session.xml changed ($SESS_BEFORE) -> ($SESS_AFTER)"
fi
if [[ $DOCK_AFTER == $DOCK_BEFORE ]]; then
	say "Dock: $DOCK_AFTER of our tiles, exactly the $DOCK_BEFORE it started with"
else
	bad "the Dock went from $DOCK_BEFORE of our tiles to $DOCK_AFTER"
fi
no_instances "the end of the run"

say ""
if (( fail == 0 )); then
	say "Phase 78: OK — ${#steps[@]} step(s) green; $EXPECT_PARITY rows in parity, $EXPECT_DELTA decided, $EXPECT_GAPS unexplained"
else
	say "Phase 78: $fail failure(s)"
fi
exit $(( fail > 0 ))
