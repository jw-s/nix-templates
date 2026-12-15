---
name: harden
description: Run the quality agents over the current OpenSpec change — mutation testing, concurrency proof, API review, requirement and scenario audit. Use once /build has ticked every group and make check is green, before /opsx:archive — when the code works but you do not yet trust it.
argument-hint: [change-id] [optional package or path to scope to]
disable-model-invocation: true
allowed-tools: Bash(make check *) Bash(git diff *) Bash(tail *) Bash(echo *) Bash(ls *)
license: MIT
---

Harden the current change: **$ARGUMENTS**

```!
make check >/dev/null 2>&1 && echo "GATE: green" || echo "GATE: red"; echo "--- changes ---"; ls openspec/changes/ 2>/dev/null; echo "---"; git diff --stat HEAD 2>/dev/null | tail -5
```

The change is `openspec/changes/<change-id>/`: its `proposal.md`, `design.md`,
`tasks.md`, and the spec deltas under `specs/**/spec.md`, whose
`### Requirement:` blocks and `#### Scenario:` cases say what must now hold.
If the arguments name no change and there is exactly one directory under
`openspec/changes/` besides `archive/`, that is the one. If there are several,
ask which.

This runs after `/build <change-id>` has ticked every `## N.` group, and
before `/opsx:archive` folds the deltas into `openspec/specs/` — so a finding
here can still revise the change (`/opsx:update`) rather than a spec that
already claims to be the current truth.

## Green is the entry condition, not the exit

If the gate is red, stop and fix it first. `make check` passing means the code
compiles, is formatted, is race-clean, is modern Go, the specs validate and
the tests pass. It does **not** mean the tests are any good, that the
concurrency is actually exercised, that the API is one you want to keep, or
that the code does what the change's requirements and scenarios say. Those are
four different questions, and each agent below owns exactly one of them.

## One pass, four agents

Dispatch all four in a single message so they run concurrently, each told the
change id:

| agent | question | signal |
| --- | --- | --- |
| `test-strengthener` | do the tests assert anything? | `make mutate` survivors |
| `race-prover` | do the concurrency tests create contention? | `make stress`, `-race` |
| `api-reviewer` | is this an API we want to keep? | `go doc`, judgement |
| `invariant-auditor` | does the code match the change's requirements and scenarios? | `openspec/changes/<change-id>/specs/`, `openspec/specs/` |

Skip `race-prover` if the diff touches no goroutines, channels, mutexes or
atomics. Skip `invariant-auditor` if there is no OpenSpec change *and* the
diff is small enough not to need one — if it needed one, that is itself the
finding.

`spec-reviewer` is deliberately not in this set: it belongs to `/build`'s
per-group loop, and asks only whether each scenario one group names has a
covering test. `invariant-auditor` reads the whole change against the whole
tree, SHALL text included, once the last group is in.

There is no idiom or formatting agent on purpose: `make check` already fails on
`modernize`, `gofmt`, `go vet` and `golangci-lint` findings, and `make
modernize` fixes them mechanically. An agent for work a tool already does
deterministically is pure cost.

**One pass.** Do not loop. Published work on self-refinement finds gains land
in the first one or two critique passes and flatten after; an uncapped critic
stack burns tokens to restate itself. If a finding genuinely needs another
round, that is a new task in the change's `tasks.md` (via `/opsx:update`), not
another lap here.

## Then

The two read-only agents report findings. The two test agents commit on their
own worktree branches — merge each one, then run `make check` once over the
merged result.

Present findings grouped by agent, each with its evidence, and ordered so the
things that need a human decision come first. Specifically call out:

- **Races found.** Not for you to fix quietly — a race may deserve its own
  OpenSpec change.
- **NOT COVERED lines** from mutation testing. These are planning gaps, not
  weak assertions: they belong in the change as new tasks — or as new
  scenarios, if no requirement says how that code should behave.
- **Requirement or scenario drift**, and which side is wrong — the code or the
  spec.

End with one honest line on whether this change is now trustworthy, and name
what is still unverified. "Everything looks good" after a hardening pass is
almost always a sign the pass did not look. If it is trustworthy, the next
step is `/opsx:archive`.
