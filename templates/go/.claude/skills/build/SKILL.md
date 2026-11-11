---
name: build
description: Execute a plan from docs/plans/ wave by wave — parallel within a wave, sequential across. Use after /plan, when the plan's tasks each carry a verification command.
argument-hint: [plan number, e.g. 0001]
disable-model-invocation: true
allowed-tools: Bash(git status *) Bash(git rev-parse *) Bash(head *) Bash(echo *)
license: MIT
---

Execute the plan for **$ARGUMENTS**, one wave at a time.

```!
git status --short 2>/dev/null | head; echo "---"; git rev-parse --abbrev-ref HEAD 2>/dev/null
```

Read `docs/plans/NNNN-*.md`. Start at the first wave with unchecked tasks.

**Stop before starting if the tree is dirty.** You will be merging branches;
uncommitted work turns a clean merge into a conflict that is not the plan's
fault. Ask the user to commit or stash first.

## The loop, per wave

**1. Dispatch.** One `task-executor` agent per unchecked task in the wave, all
in a single message so they run concurrently. Each gets: the task line, its
`owns:` list, its `discharges:` field, its verification line, and the plan path.
They run in their own worktrees — that is what makes this safe.

The `discharges:` field travels with the task because the command alone does not
say what the check had to establish. Hand over the invariant's text from the
design record too, not only its ID: an agent that cannot read the requirement
writes whatever makes the command green, which is the failure the criterion
exists to catch. Its method also decides what "done" looks like — `Test` means
an exit code, and the other three mean a report, which step 2 of
`task-executor` spells out.

**Tell a `Test`-method task to run `make redgreen` before its own command.**

```
make redgreen PKG=./internal/x ARGS='-run TestName'
```

A green verification command is evidence that the command passed, not that the
criterion holds: a test that already passed against the pre-change tree is
indistinguishable, in the report, from one that caught something. `redgreen`
reverse-applies the non-test half of the diff and requires the test to fail
without it. The agent reports **both** exit codes — the red and the green — and
both go in the evidence line step 5 writes. A task whose method is not `Test`
does not run it; there is nothing to be red.

A wave with one task does not need an agent. Just do it.

**2. Collect.** Each agent reports a branch, or reports that it was blocked.

- If a task was blocked, do not paper over it. Report it, and ask whether to
  re-plan that task or proceed with the rest of the wave.
- If an agent reports it needed a file outside its `owns:` list, the plan's
  independence claim was wrong. Fix the plan before continuing.

**3. Merge.** Merge each successful branch into the working branch, one at a
time. A conflict here means two tasks in the wave were not independent after
all — stop, say which two and over what, and fix the *plan* (move one to a
later wave) rather than hand-resolving and moving on. The plan is the thing
that will be wrong again next time.

**4. Gate.** Now run the hermetic gate once for the whole wave:

```
make check
```

This is the first time it runs in this wave, deliberately. If it fails on
something no individual task's verification caught, that is the integration
bug the wave existed to find — fix it on the working branch and say what it
was.

**5. Record.** Tick the wave's boxes in the plan, append the wave's evidence,
and commit. Then move to the next wave.

A ticked box with nothing behind it is a completion claim, and completion
claims are the thing least worth trusting here — an audit of 516 of them found
no passing test run behind 65–69%. So ticking is only half of this step. Append
an `### Evidence` heading inside the wave's own `## Wave N` section, with one
line per task you just ticked:

```markdown
### Evidence

- INV-1, INV-2 (Test) · `make redgreen PKG=./internal/config ARGS='-run TestLoadFile'` · exit 0, red (build) · then `make test PKG=./internal/config ARGS='-run TestLoadFile'` · exit 0
- INV-4 (Inspection) · mechanical floor `grep -q APPNAME_ README.md` · exit 0
```

Every ID the task `discharges:`, a backticked command, and `exit <n>` — the
code the command **actually returned**, taken from the agent's report, not the
code you expected. A non-zero exit is recorded as a non-zero exit when that is
the finding; `grep -c` returning 1 on no matches is evidence, not a failure to
hide.

Three things it cannot catch, so do not lean on it: a line copied from a
sibling task, a fabricated exit code, and an `exit 0` from a command that
passed for an unrelated reason. `make redgreen` is the answer to the third.
Write the lines from the agents' reports as you collect them, not from memory
at the end of the plan.

## When the plan is done

Run `/harden` over the whole change before declaring it finished. `make check`
green means the code compiles, is formatted, is race-clean and the tests pass
— it does not mean the tests are any good. That is a different question and
`/harden` is what asks it.

## Do not

- Skip ahead to a later wave because an earlier one is blocked. Wave order is a
  dependency claim; ignoring it is how you get an afternoon of confusing
  failures.
- Add tasks that are not in the plan. If the plan is wrong, change the plan and
  say you did — the plan is the artifact that survives this session.
