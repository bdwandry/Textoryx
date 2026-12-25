# Phase 58 — the pixel parity of five Preferences pages, and its 2026-12-25 revival

What this harness proves: the port's Searching, Multi-Instance & Date,
Performance, Cloud & Link and MISC pages draw the reference's own templates —
the GROUPBOX border lines at the rc's coordinates, every checkbox and radio in
the state the reference's capture shows, the enabled/disabled ink pairs, and
(the MISC page's updater row, re-verified post-Phase-103) the caption the
reference's resource holds at the same dialog-unit rect. `parity.py` is the
comparison; its four numbered checks and the geometry convention (the
reference's 1.5 pt/DLU horizontal and 1.621 vertical at 150 % against the
port's 1.5/1.5, every Y measured from the page's own topmost border) are
documented in its own header, which is the authority here.

## The revival, and why it was needed

The sweep rerun of 2026-12-25 (Phase 107) found this harness could not run at
all. Its captures — five reference pages and ten port pages — lived only in
`/var/folders/.../T/opencode/p58/`, and the machine's cleanup between
2026-12-15 and 2026-12-24 ate them; one port capture (`09-misc.png`, the
post-103 re-capture) survived by luck. Nothing was ever archived into the
repository, so the evidence stopped being evidence: a parity claim whose
captures are gone is folklore with a script attached.

The old tools could not simply be re-run either:

* `shootref.sh` **clicked the reference** — press-and-drag through its
  in-window menu bar, then row clicks at measured coordinates. The
  photograph-only rule (the agent never raises, moves or clicks the user's
  running application; `AGENTS.md` constraint 3 admits the container for
  reference screenshots) forbids that, and it is right to: a blind coordinate
  click on a live window is a click on whatever is under it. Both `shootref.sh`
  and its click engine `wclick58.py` were deleted with the revival — a tool
  that violates the rule should not sit in the tree waiting to be run.
* `shoot.sh` launched the port **bare** — no settings dir, no instance dir —
  the exact phase-70 hazard (a bare launch writes the user's real tree), and
  it captured the *frontmost* window through System Events, an activation the
  Dock rule forbids.

## The protocol now

Both sides are captured by **window id** — the window server's own bits, an
occluded window exactly as it draws — and both live in the repository under
`captures/`, carried by the `.gitignore` keep-list the way the Phase-82
reference archive is.

* **Port side** — `./shoot.sh <idx> <mode> <name>`: a sandboxed launch
  (`-settingsDir`, `NPP_QA_INSTANCE_DIR`, `NPP_QA_NO_DOCK`,
  `NPP_QA_SKIP_SELFTEST`, cwd `/private/tmp`), the `NPP_QA_PHASE58` hook's own
  log line as the readiness marker, the dialog photographed by id, the instance
  ended by the script. The ten modes are the hook's: searching, searchfill,
  multiinst, multiinstfmt, cloud, linkoff, perf, perfoff, misc, miscmru.
* **Reference side** — `./capture_ref.sh <idx> <name>`: **the owner navigates,
  the script only photographs.** The owner opens Settings ▸ Preferences on the
  CrossOver reference, puts a page on screen, and says which one; the script
  takes that page's shot by window id and touches nothing else. The five:
  1 searching · 2 multiinst · 3 perf · 4 cloud · 5 misc.
* **The comparison** — `python3 parity.py`, against `captures/ref/` and
  `captures/port/` as they sit in the repository.

Re-shooting the port side is anyone's work. Re-shooting the reference side
needs its Preferences dialog navigated, and the photograph-only rule places
that navigation with the owner — or with the agent under the owner's explicit
delegation for a named session, which is how the 2026-12-25 re-shoot ran: the
owner said *"You can do what you need to do"*, the session's driver lived in
the temp folder rather than the repository, and the click engine it used
(`wclick58.py`) is retired with this revival so the rule keeps its default
shape. Either way the captures are committed rather than regenerable-on-demand
— the reference side cannot be re-photographed anywhere else.
