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
`owns:` list, its verification command, and the plan path. They run in their own
worktrees — that is what makes this safe.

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

**5. Record.** Tick the wave's boxes in the plan and commit. Then move to the
next wave.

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
