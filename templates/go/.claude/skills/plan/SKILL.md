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
`/design` rather than planning against it if any of these holds:

- **No Rejected alternatives section.** It is not finished.
- **Invariants that are not checkable.** "Fast", "clean", "robust" are
  adjectives, not invariants. The invariants are the input this skill depends
  on most — each one should become a test — so a vague one produces a task with
  no honest verification command, which is the failure this whole format exists
  to prevent. Say which invariant, and what it would need to say instead.
- **Invariants without an `INV-n` ID, an EARS pattern or a verification
  method.** A task cites the ID, so prose bullets leave it nothing to name and
  an invariant no task picked up becomes invisible rather than missing. Do not
  assign the IDs yourself: which invariant is which, and what settles it, is
  the record's call, and a plan that invents them creates a second numbering
  for the same decision.

Treat the record as the specification, not the conversation that produced it.
If the user tells you something here that contradicts the record, stop and ask
which is right — then get the answer into the record before planning.

## The two rules

**1. Every task names the invariant it discharges and how that is verified.**
"Add config loading" is a wish. `discharges: INV-3 (Test)` plus `make test
PKG=./internal/config ARGS='-run TestLoadPrecedence'` is a task. The command
alone says *how* someone checked and never *what* the check had to establish,
which is what makes a weak assertion and a strong one look identical at review
time. If you cannot name the invariant, the item is still design work — move
it back to the design record.

Every invariant whose method is `Test` must be discharged by at least one task.
An `Inspection`, `Analysis` or `Demonstration` invariant may be discharged too,
and need not be.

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
      discharges: INV-2 (Inspection)
      → `make test PKG=./path/to ARGS='-run TestName'`
```

`discharges:` cites IDs the record actually defines, with the method the record
declares. Copying an ID the record does not have, or promoting an `Inspection`
invariant to `Test` because a command is easier to write, breaks the only link
between the decision and the work.

`[P]` marks a task as parallel-safe within its wave (the marker spec-kit uses,
so plans read the same to anyone arriving from there). A lone task in a wave
does not need it.

**A task whose method is not `Test` still names the artifact and what must be
true of it.** `→ review by eye; no command` is not a verification method — it
is the absence of one, and it is the line this format exists to delete. Write
the artifact, then the property:

```markdown
      discharges: INV-2 (Inspection)
      → Inspection: `internal/config/load.go` — no `os.Getenv`, no `os.Exit`
      and no package-level variables anywhere in the package.
```

**Every task that will be ticked gives a command, even when the command cannot
settle the invariant.** For `Inspection`, `Analysis` and `Demonstration` that
command is the mechanical floor: a grep that cannot decide "no package-level
variables" can still prove the artifact was written at all, and it is what
stops the task being ticked on an empty diff. Give it as `Mechanical floor:`
after the artifact and the property — in practice every non-`Test` task
already wants one; it is the thing `/build`'s evidence line needs to have
something to cite.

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

## The evidence block, which you do not write

`/build` appends one per wave as it finishes it, so a plan is a checklist
before it is built and append-only history afterwards. Leave the heading out
when you write the plan — it records what happened, and nothing has happened
yet. Know the shape anyway, because it is what makes the rule above about a
command for every tickable task a mechanical one rather than a preference:

```markdown
### Evidence

- INV-1, INV-2 (Test) · `make redgreen PKG=./internal/config ARGS='-run TestLoadFile'` · exit 0, red (build) · then `make test PKG=./internal/config ARGS='-run TestLoadFile'` · exit 0
- INV-4 (Inspection) · mechanical floor `grep -q APPNAME_ README.md` · exit 0
```

One line per ticked task, inside that wave's own `## Wave N` section: every ID
the task `discharges:`, a backticked command, and `exit <n>` — the code the
command actually returned. A non-zero exit is recorded as non-zero when the
non-zero exit is the finding.

A `Test`-method task carries two commands and two exit codes, because
`task-executor` runs `make redgreen` before the task's own command: a test that
already passed against the pre-change tree is not evidence of anything, and
nothing else in the format can tell the two apart.

## Finish

Add the plan link to the record's row in `docs/design/README.md` and flip its
status to `accepted`. Then print the wave structure — task counts per wave and
which waves are parallel — and offer `/build NNNN`.

Do not write code.
