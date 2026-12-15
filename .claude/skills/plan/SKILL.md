---
name: plan
description: Turn a design record about this repo's own tooling into a wave-grouped task list, where every task carries the command that proves it is done. Use after /design, before writing code.
argument-hint: [design record number, e.g. 0001]
allowed-tools: Bash(ls *)
license: MIT
---

Build the plan for design record **$ARGUMENTS**.

```!
ls docs/design/ docs/plans/ 2>/dev/null
```

**Scope note:** this writes into `docs/plans/` at the repo root, including
plans for what `templates/go/` ships (as 0005's was). A stamped `templates/go`
project has no `/plan`: since [0005](../../../docs/design/0005-openspec-with-owned-executor.md)
it proposes changes with stock OpenSpec (`/opsx:propose`) and implements them
with its own `/build`.

Read the matching `docs/design/NNNN-*.md` in full, and send it back to
`/design` rather than planning against it if any of these holds:

- **No Rejected alternatives section.**
- **Invariants that are not checkable** — "reliable", "clean" are adjectives.
- **Invariants without an `INV-n` ID, an EARS pattern or a verification
  method.**

## The two rules

**1. Every task names the invariant it discharges and how that is verified.**
"Fix the arch check" is a wish. `discharges: INV-2 (Test)` plus
`sh test/check/run-fixtures.sh` is a task. If you cannot name the invariant,
the item is still design work — move it back to the design record.

Every invariant whose method is `Test` must be discharged by at least one
task. An `Inspection`, `Analysis` or `Demonstration` invariant may be
discharged too, and need not be.

**2. Tasks are grouped into waves, and a wave is a parallelism claim.**
Everything in a wave runs at once, each task in its own worktree, same rule as
`templates/go`: disjoint `owns:` files and disjoint declarations. In a repo
this small, most plans end up with waves of one or two tasks — that is not a
sign the format does not fit, it is what a four-script repo's plans actually
look like.

## Write it

`docs/plans/NNNN-<same-slug>.md`, following
[0001](../../docs/plans/0001-dogfood-the-harness.md). Each task:

```markdown
- [ ] [P] **What it does**, in one line.
      owns: `path/to/file.sh`
      discharges: INV-2 (Inspection)
      → sh test/check/run-fixtures.sh
```

**There is no `make redgreen` equivalent at the root.** `templates/go`'s
reverse-apply helper depends on Go's `_test.go` convention to tell code from
test mechanically; nothing here can do that for a shell fixture. A
`Test`-method task at the root proves its test could have failed by hand
instead: before trusting the verification command, revert the task's change
(`git stash`, or comment the new case out), run the fixture, and confirm it
fails or does not even parse — then restore the change and run the real
command. Report **both** observed results, same as `templates/go`'s two exit
codes, just produced by hand rather than by a tool.

**A task whose method is not `Test` still names the artifact and what must be
true of it**, with a mechanical floor after it — a command that proves the
artifact exists even when it cannot settle the property. Watch for a floor
that is too broad: a bare `grep` for a word that also appears in a path or a
comment explaining its own absence will false-positive. Strip comments first,
or grep for the fuller invocation phrase, the way
[0001](../../docs/plans/0001-dogfood-the-harness.md)'s Wave 1 evidence had to
after the naive version matched the word `go` inside `templates/go`.

Shape the waves so that:

- Each task is one sitting's work.
- Tests land with the code they test, in the same task.
- The last wave sets the design record's status to `accepted`.
- If the record says it changes the overview, the last wave amends
  `docs/design/ARCHITECTURE.md`, verified by `→ make arch`.

## The evidence block, which you do not write

`/build` appends one per wave as it finishes it. One line per ticked task:
every ID it `discharges:`, a backticked command, and `exit <n>` — the code the
command **actually returned**.

## Finish

Add the plan link to the record's row in `docs/design/README.md` and flip its
status to `accepted`. Print the wave structure and offer `/build NNNN`.

Do not write code.
