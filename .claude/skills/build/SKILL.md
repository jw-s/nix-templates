---
name: build
description: Execute a plan from docs/plans/ wave by wave — for changes to this repo's own registry, scripts, or fixtures. Parallel within a wave, sequential across. Use after /plan, when the plan's tasks each carry a verification command.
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

**Stop before starting if the tree is dirty.**

## The loop, per wave

**1. Dispatch.** One `task-executor` agent per unchecked task in the wave, all
in a single message. A wave with one task does not need an agent — just do it;
most waves in this repo's own plans are exactly that size.

The `discharges:` field travels with the task, with the invariant's full text
from the design record, not only its ID.

**A `Test`-method task has no automated red/green helper to run first here.**
Tell the agent to demonstrate the red by hand instead: revert the change,
run the fixture, confirm it fails, reapply, run it for real. Report both
observed outcomes.

**2. Collect.** Each agent reports a branch, or reports that it was blocked.
If a task needed a file outside its `owns:` list, the plan's independence
claim was wrong — fix the plan.

**3. Merge.** Merge each successful branch, one at a time. A conflict means
two tasks were not independent — fix the plan, not the merge.

**4. Gate.** Run the hermetic-enough gate once for the whole wave:

```
make check
```

**5. Record.** Tick the wave's boxes, append the wave's evidence, and commit.

```markdown
### Evidence

- INV-2 (Test) · revert, ran `sh test/check/run-fixtures.sh`, confirmed the new case failed · then reapplied, same command · exit 0
- INV-4 (Inspection) · mechanical floor `jq -e '.hooks.Stop' .claude/settings.json >/dev/null` · exit 0
```

Write the lines from the agents' reports as you collect them, not from memory
at the end of the plan. A mechanical floor that is a naive substring `grep`
is a known failure mode here — check it does not match a comment or a path
before trusting its exit code; see [0001](../../docs/plans/0001-dogfood-the-harness.md)'s
Wave 1 for the case it actually happened in.

## When the plan is done

Run `/harden` over the whole change before declaring it finished.

## Do not

- Skip ahead to a later wave because an earlier one is blocked.
- Add tasks that are not in the plan. If the plan is wrong, change the plan
  and say you did.
