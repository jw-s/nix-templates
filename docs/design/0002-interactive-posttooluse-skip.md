# 0002. Skip `PostToolUse`'s `make check` for interactive sessions

Status: accepted · Date: 2026-11-21 · Plan:
[0002](../plans/0002-interactive-posttooluse-skip.md) · Relates to: 0001

## Problem

`PostToolUse` fires `make check` after *every* `Edit`/`Write`/`MultiEdit` that
touches a guarded path (`test/redgreen/`, `test/check/`,
`templates/go/scripts/redgreen.sh`, `scripts/arch-check.sh`, `Makefile`,
`docs/design/ARCHITECTURE.md`), unconditionally, regardless of who is driving
the session. A real change to these paths is routinely red for several edits
in a row before it is done — adding a fixture means writing its input before
its expected output exists yet; touching `redgreen.sh` means the reverse-apply
step is broken until both halves of the edit land. Each of those intermediate
edits trips `PostToolUse`, which exits 2 and reports the failure back into the
transcript as something to fix *right now* — so an interactive session ends up
editing, failing, editing, failing, several times over for what is really one
logical change, before the tree is actually meant to be green.

`Stop` and `SubagentStop` already solved exactly this shape of problem for
themselves (commit `8cff6cc`): they read `permission_mode` and
`$CLAUDE_CODE_ENTRYPOINT` and only let a blocking retry happen when nobody is
watching. `PostToolUse` has no such check — it treats an interactive,
human-driven session identically to an unattended background one, and it is
the one of the three hooks that fires on every single qualifying tool call
rather than once per turn or once per subagent, which is what turns a false
alarm into a loop instead of a single interruption.

## Decision

Give `PostToolUse` the same interactive/autonomous split `Stop` already has.
Read `permission_mode` and `$CLAUDE_CODE_ENTRYPOINT` from the hook payload: a
human-driven session (`permission_mode` is `default`, `plan`, or
`acceptEdits`, and the entrypoint is neither `local-agent` nor
`remote_trigger`) skips the `make check` step entirely and exits 0 — the red
tree is still caught, just at `Stop` instead of after every edit, which is
where the "before claiming done" golden-path row already expects it to be
caught. An autonomous or background session (`auto`/`bypassPermissions`
mode, or `local-agent`/`remote_trigger` entrypoint) keeps today's behaviour
unchanged: `make check` still runs on every qualifying edit, because there is
no human mid-task to notice a growing pile of red edits before `Stop` ever
fires.

`SubagentStop` is out of scope: it already fires once per subagent completion
rather than once per edit, so it is not the source of the loop the problem
describes, and this record does not touch it.

The one entry point this pins down is `.claude/settings.json`'s
`hooks.PostToolUse[0].hooks[0].command` — the mode check is added as a guard
clause at the front of that one command string, mirroring the guard
`Stop`'s command already has.

## Invariants

- **INV-1** WHEN the `PostToolUse` hook payload's `permission_mode` is
  `default`, `plan`, or `acceptEdits` and `$CLAUDE_CODE_ENTRYPOINT` is neither
  `local-agent` nor `remote_trigger`, the hook SHALL exit 0 without invoking
  `make check`, for every qualifying edit. (Test)
- **INV-2** WHEN `permission_mode` is `auto` or `bypassPermissions`, or
  `$CLAUDE_CODE_ENTRYPOINT` is `local-agent` or `remote_trigger`, the hook
  SHALL invoke `make check` on every qualifying edit exactly as it does today,
  including exiting 2 on red. (Test)
- **INV-3** WHEN one fixture run invokes the hook twice — once with
  interactive signals, once with autonomous signals, both against the same
  red guarded-path edit — it SHALL skip on the first invocation and exit 2 on
  the second, proving the mode branch discharges both INV-1 and INV-2 rather
  than one masking the other. (Test, composes INV-1 and INV-2)

## Rejected alternatives

**Debounce: wait for a quiet period before running `make check`.** Hooks are
stateless, single-shot processes with no timer and no daemon between
invocations; implementing a debounce means persisting a timestamp or lock
file across invocations, which is new mutable hook state that can itself be
left stale. `permission_mode`/`$CLAUDE_CODE_ENTRYPOINT` are already handed to
every hook invocation for free and need no such state.

**A WIP marker file** (e.g. touch `.claude/.check-paused` before a multi-edit
change, remove it when done). Rejected for the same reason `Stop`'s design
didn't go this way: it requires the agent to remember to create and clean up
invisible state, and a forgotten removal silently disables the gate forever
rather than for one change.

**Make `PostToolUse` always non-blocking (report via `systemMessage`, never
exit 2) instead of mode-dependent.** This fixes the interactive loop but
also removes the hard stop for autonomous/background sessions, which have no
human present to notice an easily-ignored informational message — it trades
the real problem (looping while a human watches) for a worse one (drifting
red while nobody watches at all).

## Consequences

- An interactive session can now leave a guarded path red across several
  edits without `PostToolUse` saying anything; the first signal of that red
  state is `Stop`, same as `templates/go/CLAUDE.md` already documents for its
  own `make dev`/`make check` split. `CLAUDE.md`'s Hooks section needs a
  one-line update once this is built, noting that `PostToolUse` now only
  fires for autonomous/background sessions.
- `test/check/` (or a new fixture location, decided in `/plan`) grows a case
  that stubs both `permission_mode` values and both entrypoint values against
  the same hook command, to prove INV-1 through INV-3 without needing a real
  Claude Code session.
- The asymmetry between `PostToolUse` (now mode-aware) and `SubagentStop`
  (still mode-blind, per this record's scope decision) is intentional, not
  an oversight — worth a one-line note in `CLAUDE.md`'s Hooks section so a
  future reader doesn't "fix" the inconsistency without reading this record
  first.
