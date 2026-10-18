---
name: plan
description: Turn a design record into a wave-grouped task list, where every task carries the command that proves it is done. Use after /design, before writing code.
argument-hint: [design record number, e.g. 0001]
license: MIT
---

Build the plan for design record **$ARGUMENTS**.

```!
ls docs/design/ docs/plans/ 2>/dev/null
```

Read the matching `docs/design/NNNN-*.md` in full. If it has no **Rejected
alternatives** section it is not finished — send it back to `/design` rather
than planning against it.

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
- A dependency change (`go get` + `make deps`) is its own task, so the vendored
  tree moves in a commit that touches nothing else.

## Finish

Add the plan link to the record's row in `docs/design/README.md` and flip its
status to `accepted`. Then print the wave structure — task counts per wave and
which waves are parallel — and offer `/build NNNN`.

Do not write code.
