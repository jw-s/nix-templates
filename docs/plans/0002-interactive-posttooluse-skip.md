# Plan 0002. Skip PostToolUse's make check for interactive sessions

Design: [0002](../design/0002-interactive-posttooluse-skip.md) — every plan
links exactly one design record.

## Independence

- **Disjoint files.** Task A owns `.claude/settings.json` and
  `test/check/run-fixtures.sh` (the hook edit and its fixture land together,
  per the skill's "tests land with the code they test" rule). Task B owns
  `CLAUDE.md` only. No overlap, so both can run in the same wave.

## Wave 1 — the hook fix and its proof

- [x] [P] **Add the interactive/autonomous guard to `PostToolUse`'s command,
      and prove it with fixtures.** Mirror `Stop`'s existing guard shape:
      read `permission_mode` from the hook's stdin JSON and
      `$CLAUDE_CODE_ENTRYPOINT` from the environment; when
      `permission_mode` is `default`/`plan`/`acceptEdits` and the entrypoint
      is neither `local-agent` nor `remote_trigger`, exit 0 without running
      `make check`; otherwise behave exactly as today. Add fixture cases to
      `test/check/run-fixtures.sh` that extract the live `PostToolUse`
      command via `jq`, stub `make` on `PATH` with a marker script, and run
      the command with crafted stdin JSON for both an interactive payload
      and an autonomous payload against the same guarded-path edit, in one
      script execution.
      owns: `.claude/settings.json`, `test/check/run-fixtures.sh`
      discharges: INV-1, INV-2, INV-3 (Test)
      → `sh test/check/run-fixtures.sh`

- [x] [P] **Note the new PostToolUse/SubagentStop asymmetry in `CLAUDE.md`'s
      Hooks section.** One line: `PostToolUse` now skips for interactive
      sessions (default/plan/acceptEdits, non-background entrypoint);
      `SubagentStop` stays mode-blind on purpose because it already fires
      once per subagent rather than once per edit, so it was never the
      source of the loop this record fixes.
      owns: `CLAUDE.md`
      discharges: none — documentation cross-link, not a new invariant.
      → Inspection: `CLAUDE.md`'s Hooks section mentions that `PostToolUse`
      now checks `permission_mode`/entrypoint before running `make check`.
      Mechanical floor: `grep -A3 'PostToolUse' CLAUDE.md | grep -qi 'permission_mode\|interactive'`

### Evidence

- INV-1, INV-2 (Test) · reverted `.claude/settings.json` via `git stash push -- .claude/settings.json` (fixture additions kept), ran `sh test/check/run-fixtures.sh` · failed as expected: `FAIL PostToolUse interactive (default mode): skips, no make check: expected exit 0, got 2`, 1 of 10 fixtures failed, exit 1 · reapplied (`git stash pop`), ran again · `ok PostToolUse interactive (default mode): skips, no make check`, `ok PostToolUse autonomous (bypassPermissions mode): runs, exit 2`, `ok PostToolUse autonomous (local-agent entrypoint): runs, exit 2`, 10 fixtures pass, exit 0
- INV-3 (Test, composes INV-1 and INV-2) · same `sh test/check/run-fixtures.sh` run above · the interactive case (skip) and both autonomous cases (run, exit 2 via the stubbed `make`) execute back-to-back against the same kind of red guarded-path edit within one script invocation, accumulating into the same `ran`/`failed` counters — neither masks the other
- `jq empty .claude/settings.json` · exit 0, `VALID`
- none (Inspection) · `grep -A3 'PostToolUse' CLAUDE.md | grep -qi 'permission_mode\|interactive'` · exit 0; `CLAUDE.md`'s Hooks section read back by eye, confirmed it describes the `PostToolUse` change accurately and does not claim `SubagentStop` changed

## Wave 2 — close out

- [x] **Run the full gate once over everything this plan touched.**
      owns: none
      discharges: INV-1, INV-2, INV-3 (Test, re-confirmed)
      → `make check`

### Evidence

- INV-1, INV-2, INV-3 (Test, re-confirmed) · `make check` · exit 0 (11 `test/redgreen` fixtures pass, 10 `test/check` fixtures pass including the three new `PostToolUse` cases, `scripts/arch-check.sh` clean)
