# qa/phase103 — the automatic update, headlessly

Phase 103 shipped the auto-update (helper at `Contents/Resources/updater/gup`,
the GitHub-releases feed, the recreated Yes / Yes (Silent) / No / Never dialog,
the in-place bundle swap with backup-and-restore). This harness proves the
parts that can be proven without a screen:

| step | what it proves |
|---|---|
| `never` | the app's request watcher applies `update-never.request` — the mode goes off and `config.xml` records `autoUpdateMode="0"` (NPPM_DISABLEAUTOUPDATE in file form) |
| `quit` | the watcher applies `update-quit.request` — the session ends gracefully and the exit-time updater is skipped for the handoff (`exit-road skipped`) |
| `feed` | the helper fetches the feed and compares on the no-update path — a stub reporting an older tag yields "nothing newer", silent, logged to `winup.log` |

Every launch is sandboxed (`-settingsDir` + `NPP_QA_INSTANCE_DIR`) and killed on
every exit path; nothing touches the owner's real settings tree. The dialog's
appearance and the swap's on-disk effect are visual / on-disk concerns covered
by the live updates recorded in `docs/PHASE_LOG.md` (v1.0.4 → v1.0.9), not by
this harness.
