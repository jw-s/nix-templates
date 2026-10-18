---
name: plan
description: Turn a design record into a wave-grouped task list, where every task carries the command that proves it is done. Use after /design, before writing code.
argument-hint: [design record number, e.g. 0001]
allowed-tools: Bash(ls *)
license: MIT
---

Build the plan for design record **$ARGUMENTS**.

```!
ls docs/design/ docs/plans/ 2>/dev/null
```

Read the matching `docs/design/NNNN-*.md` in full, and send it back to
`/design` rather than planning against it if either holds:

- **No Rejected alternatives section.** It is not finished.
- **Invariants that are not checkable.** "Fast", "clean", "robust" are
  adjectives, not invariants. The invariants are the input this skill depends
  on most — each one should become a test — so a vague one produces a task with
  no honest verification command, which is the failure this whole format exists
  to prevent. Say which invariant, and what it would need to say instead.

Treat the record as the specification, not the conversation that produced it.
If the user tells you something here that contradicts the record, stop and ask
which is right — then get the answer into the record before planning.

## The two rules

**1. Every task carries the command that proves it is done.** "Add config
loading" is a wish. `make test PKG=./internal/config ARGS='-run
TestLoadPrecedence'` is a task. If you cannot name the command, the item is
still design work — move it back to the design record.

**2. Tasks are grouped into waves, and a wave is a parallelism claim.**
Everything in a wave runs at once, each task in its own worktree. Two tasks may
share a wave only if **both** hold:

- **Disjoint files.** The `owns:` list is the contract. Two tasks writing the
  same file are sequential, full stop.
- **Disjoint declarations.** Two tasks adding fields to the same struct, cases
  to the same switch, or methods to the same type are *not* independent even in
  separate files — they conflict when the worktrees merge, which is the most
  expensive place to find out. Same package is fine; same declaration is not.

When in doubt, sequence it. A wrongly-parallel wave costs a merge conflict and
a re-run; a wrongly-sequential one costs a few minutes.

## Write it

`docs/plans/NNNN-<same-slug>.md`, following
`docs/plans/0000-example-configuration-loading.md`. Each task:

```markdown
- [ ] [P] **What it does**, in one line.
      owns: `path/to/file.go`, `path/to/file_test.go`
      → `make test PKG=./path/to ARGS='-run TestName'`
```

`[P]` marks a task as parallel-safe within its wave (the marker spec-kit uses,
so plans read the same to anyone arriving from there). A lone task in a wave
does not need it.

Shape the waves so that:

- Each task is one sitting's work. A task spanning three packages is two tasks.
- Tests land with the code they test, in the same task — not batched into a
  "write the tests" wave at the end, which is how you get tests written to pass
  rather than to catch.
- The last wave includes `→ make mutate` over the packages you touched, and
  sets the design record's status to `accepted`.
- **If the record says it changes the overview**, the last wave has a task to
  amend `docs/design/ARCHITECTURE.md`, verified by `→ make arch`. It goes last
  on purpose: the overview should describe what was built, not what was
  intended. Omit the task when the record says the overview is unaffected.
- A dependency change (`go get` + `make deps`) is its own task, so the vendored
  tree moves in a commit that touches nothing else.

## Finish

Add the plan link to the record's row in `docs/design/README.md` and flip its
status to `accepted`. Then print the wave structure — task counts per wave and
which waves are parallel — and offer `/build NNNN`.

Do not write code.
