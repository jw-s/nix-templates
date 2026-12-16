---
name: build
description: Implement an OpenSpec change one `## N.` group of its tasks.md at a time — a fresh task-executor per group, a fresh spec-reviewer after it, then scripts/tick.sh decides whether the group ticks. Use once a change's proposal, specs and tasks are agreed.
argument-hint: <change-id> [--group <N>]
disable-model-invocation: true
allowed-tools: Bash(git status *) Bash(git rev-parse *) Bash(git diff *) Bash(git log *) Bash(git merge *) Bash(git merge-base *) Bash(grep *) Bash(mkdir -p *) Bash(make mutate *) Bash(sh scripts/tick.sh *) Bash(head *) Bash(echo *)
license: MIT
---

Build **$ARGUMENTS**, one `## N.` group at a time.

```!
git status --short 2>/dev/null | head; echo "---"; git rev-parse --abbrev-ref HEAD 2>/dev/null
```

The arguments are `<change-id> [--group <N>]`. The change lives in
`openspec/changes/<change-id>/`; the work list is that directory's `tasks.md`,
in OpenSpec's stock shape — top-level `## N. <title>` groups, each holding
`- [ ] N.M <task>` checkboxes.

**Refuse before doing anything else if:**

- `<change-id>` is empty, contains a `/`, or `openspec/changes/<change-id>/tasks.md`
  does not exist. Say which, and stop. Do not guess at a nearby change name.
- **The tree is dirty.** You will be merging branches and `scripts/tick.sh`
  refuses to tick while `tasks.md` differs from `HEAD`; uncommitted work turns
  a clean merge into a conflict that is not the change's fault. Ask the user
  to commit or stash first.
- `--group <N>` names a group that has no `## N.` heading, or whose boxes are
  all already ticked. Dispatching an agent to redo finished work is the most
  expensive way to find out.

Stock `/opsx:apply` (the `openspec-apply-change` skill, which `openspec init`
ships unmodified) is **not** used in this project — this skill replaces it.
`apply` works through every task in one long session, so context piles up and
the session that wrote the code is the one that judges it. Here each group gets
a fresh implementer, a fresh reviewer, and a script that has the final say.

## The unit: `/build <change-id> --group <N>`

One unit is one group, and the whole of the unit is these five steps, in this
order. Its outcome is exactly what `scripts/tick.sh` did: success means a
`tick: <change-id> group <N>` commit now sits at `HEAD`; anything else means
`tasks.md` is untouched.

### 1. Dispatch one fresh `task-executor`

Extract group N's text — its `## N.` heading down to, not including, the next
`## ` heading — the same way `tick.sh` matches it, so `## 1.` never picks up
`## 10.`:

```
awk -v h="## <N>." '/^## / { g = (index($0, h) == 1) } g' openspec/changes/<change-id>/tasks.md
```

This `awk` is deliberately not in `allowed-tools`: `awk` can run any command
through `system()`, so pre-approving `Bash(awk *)` would pre-approve
everything. Either let it prompt, or Read `tasks.md` and take the same lines
by hand. The rule is the same either way.

Then collect the requirements the group names: every `### Requirement: <name>`
block under `openspec/changes/<change-id>/specs/**/spec.md` whose `<name>`
appears in the group's text, each block running from its `### Requirement:`
line to the next `### ` or `## ` heading, scenarios included.

**The executor gets exactly two things: that group's text, and those
requirement blocks** — plus the change id and `N`, which it needs for its
commit messages. Never `tasks.md` itself, never its path, never another
group's text, not even as "context". A fresh agent is only fresh if it cannot
see the rest of the list: given the next group's tasks, an implementer starts
doing them, and then this group's review and tick are judging work that
belongs to a unit that has not run yet.

If the group names no requirement explicitly, pass the change's spec deltas
whole (every `spec.md` under `openspec/changes/<change-id>/specs/`).
Requirements are not tasks — they say what must hold, not what to do next — so
handing over all of them does not leak another group's work. The rule is about
tasks, and it has no exception.

Dispatch it with `subagent_type: task-executor` and `isolation: worktree`, in
the foreground — the next step needs its report. It returns plain lines:

```
branch: <its worktree branch>
red_commit: <sha of its `red: <change-id> group <N>` commit>
red_kind: assertion | build
redgreen: <command> · exit <n>
mutate: <command> · exit <n>   (or `-` when red_kind is assertion)
files: <paths it changed>
```

If it reports itself blocked, or the report is missing a line, the unit fails
here. Say what it reported; do not fill in the gap.

### 2. Merge its branch

First check that the branch does not touch `tasks.md` —
`git diff --quiet HEAD...<branch> -- openspec/changes/<change-id>/tasks.md`
must exit 0. An executor that edited the checklist has ticked by hand, and the
unit fails without merging.

Then `git merge --no-ff <branch>` into the current branch. A conflict means
the unit fails: `git merge --abort`, say which files conflicted, and stop.
Do not hand-resolve it — the conflict is a finding about the change, not an
obstacle to the tick.

### 3. Verify the report instead of trusting it

- `git log -1 --format=%s <red_commit>` must print exactly
  `red: <change-id> group <N>`, and `git merge-base --is-ancestor <red_commit> HEAD`
  must exit 0. That commit — compiling stub plus failing test, before any
  implementation — is the evidence that the group's test was red for the
  right reason. No such commit, no unit.
- **Re-run `make redgreen` yourself** and use your red kind, not the
  reported one. The reported `red_kind` decides whether `tick.sh` looks at
  mutation results at all, so an executor that reports `assertion` for a red
  that was really `build` would skip the mutation check outright. Rebuild the
  executor's state in a throwaway worktree — `HEAD` at the `red:` commit, the
  implementation as the uncommitted (staged) diff on top — and run the same
  command it reported:

  ```
  tmp=$(mktemp -d)
  git worktree add --detach "$tmp" <red_commit>
  git -C "$tmp" diff --binary <red_commit> <branch> | git -C "$tmp" apply --index
  (cd "$tmp" && make redgreen PKG=<pkg> ARGS='<args>')   # from the reported redgreen line
  git worktree remove --force "$tmp"
  ```

  `--index` stages new files, so `redgreen`'s untracked-file refusal does not
  fire. Its last verdict line is `red (assertion)` or `red (build)`; that is
  the red kind from here on. Anything else — green, a refusal, an
  unclassified failure, a non-zero exit — fails the unit. If your red kind
  differs from the reported one, say so: it is a finding about the executor.
- If **your** red kind is `build`, **re-run the mutation check yourself** and use
  your exit code, not the reported one:

  ```
  make mutate SINCE=<red_commit>^ PKG=<the package from the reported mutate command>
  ```

  `red (build)` means the stub step was skipped or incomplete, so the red only
  proves the test references the new code, not that it asserts on it. A
  surviving mutant says it does not. A non-zero exit here is not something to
  work around; it is what step 5 passes to `tick.sh`, which will refuse.

A reported exit code is a claim. The one you ran is evidence.

### 4. Dispatch one fresh `spec-reviewer`

Dispatch it with `subagent_type: spec-reviewer`, in the foreground, after the
merge and the checks above — it reviews what is now on this branch. It is
read-only, and new for this unit — never the executor's context, never a
reviewer reused from an earlier group. Give it:

- the group's text (the same extract as step 1);
- the scenarios the group names: the `#### Scenario:` blocks under the
  requirements collected in step 1 — or every scenario in the change's spec
  deltas, when the group named no requirement;
- the commit range `<red_commit>^..HEAD`.

It answers in the verdict format `tick.sh` parses, one field per line:

```
coverage: <scenario name> => <TestFunc in path/to/x_test.go | none>
weakened_or_deleted: <none | which pre-existing test, in which file, and what changed>
out_of_scope: <none | paths the diff touched that the group's tasks do not call for>
```

Write its output **verbatim** to the verdict file, creating the directory
first:

```
"$(git rev-parse --git-dir)/opsx-build/<change-id>-<N>.verdict"
```

(`git rev-parse --absolute-git-dir` gives the same directory as an absolute
path, which the Write tool needs.) It lives inside the git directory on
purpose: `make check` refuses to run while any untracked file exists, and
`tick.sh` runs `make check`, so a verdict file in the working tree would turn
every tick red.

Do not edit the verdict, do not trim a `none` out of it, and do not re-run the
reviewer hoping for a different answer. A verdict you disagree with is a
finding to report.

### 5. Run `tick.sh`

```
sh scripts/tick.sh <change-id> <N> <red_kind> <mutate-exit | -> <verdict-file>
```

`<red_kind>` is the red kind **you** got from `make redgreen` in step 3, never
the executor's reported one. `<mutate-exit>` is your exit code from step 3
when that red kind is `build`, and `-` when it is `assertion`. **`tick.sh` is the only thing that ever ticks a
box in `tasks.md`.** It checks the red kind, the mutation result and the
verdict, checks `tasks.md` is committed and clean, runs `make check` itself,
and only then ticks group N and commits `tick: <change-id> group <N>`. Its
exit code is the unit's exit code.

If it refuses, it prints one line starting `tick:` on stderr. Report that line
and stop. **Never edit a checkbox any other way** — not by hand, not with
`sed`, not "just this once because the reason looks spurious". A box ticked
around the script is a completion claim with nothing behind it, which is the
failure this whole unit exists to prevent.

A failed unit leaves its merged commits on the branch and `tasks.md`
untouched. Do not reset them away and do not retry silently; say what failed
and let the user decide whether the group needs another pass or the change
needs revising (`/opsx:update`).

## Without `--group`: the loop

`/build <change-id>` runs the unit above over every group that still has a
`- [ ]` box, in `tasks.md` order.

**Sequentially, by default.** One group's unit runs to its tick before the
next group's executor is dispatched. A later group usually builds on an
earlier one, and the order of `tasks.md` is the only dependency claim the
change makes.

**In parallel — at most 4 at once — only when it is provably safe:** every
task in every group of the batch names the files it touches, and for every
pair of groups in the batch those file sets are disjoint. A group whose
touched files cannot be read off its own text runs alone. Unknown overlap
counts as overlap: two executors that both edit the same file conflict at
merge at best, and at worst merge cleanly into something neither reviewer saw
whole. Stock OpenSpec tasks rarely name files, so expect sequential to be the
normal case, and do not infer a file list from what a task "probably" touches.

Even in a parallel batch, only step 1 runs concurrently — dispatch the batch's
executors in a single message. Steps 2–5 then run **one group at a time**, in
`tasks.md` order: `tick.sh` requires `tasks.md` clean at `HEAD`, and each tick
is a commit the next one builds on.

**Stop at the first failing unit.** Do not merge the remaining branches of the
batch and do not skip ahead to a later group; report their branches so the
work is not lost. A later group that "would pass" on top of a failed one is a
result nobody should trust.

For a long change, `scripts/ralph.sh <change-id>` is the unattended version
of this loop: it runs exactly this unit, one `claude -p "/build <change-id> --group <N>"`
call per group, each with a fresh context, and stops on the first failure, a
red `make check`, or its iteration cap.

## Reporting

Under `claude -p`, the final message is what the caller reads. State, in one
line per group, either that group N was ticked (the `tick:` commit's SHA), or
exactly why the unit stopped: the `tick:` line `tick.sh` printed, the merge
conflict and its files, the failed report check, or the executor's blocker.
No summary of what probably happened — the git log is the record, and your
message should be checkable against it.

## When the change is done

When every group is ticked, run `/harden` over the change before declaring it
finished. `make check` green means the code compiles, is formatted, is
race-clean and the tests pass — and `tick.sh` has seen every group's reviewer
find a covering test — but neither says the API is one you want to keep or
that concurrency is actually exercised. Then `/opsx:archive` folds the
change's deltas into `openspec/specs/`.

## Do not

- Tick a box, or edit `tasks.md` at all. `tick.sh` ticks; the change's
  authors write the list.
- Hand an executor another group's tasks, or `tasks.md`, "for context".
- Run two groups concurrently without proof their files are disjoint.
- Add work that is not in `tasks.md`. If the list is wrong, revise the change
  (`/opsx:update`), commit that, and say you did — the change is the artifact
  that survives this session.
