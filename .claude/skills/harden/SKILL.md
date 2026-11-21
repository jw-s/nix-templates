---
name: harden
description: Run the quality agents over a change to this repo's own registry, scripts, or fixtures — invariant audit and the downstream-facing contract. Use after make check is green, when the change works but you do not yet trust it.
argument-hint: [optional path to scope to]
disable-model-invocation: true
allowed-tools: Bash(make check *) Bash(git diff *) Bash(tail *) Bash(echo *)
license: MIT
---

Harden the current change$ARGUMENTS.

```!
make check >/dev/null 2>&1 && echo "GATE: green" || echo "GATE: red"; echo "---"; git diff --stat HEAD 2>/dev/null | tail -5
```

## Green is the entry condition, not the exit

If the gate is red, stop and fix it first. `make check` passing means the
fixture suites pass and `ARCHITECTURE.md` still matches the tree. It does
**not** mean the fixtures are any good, or that the change matches its design
record. Two different questions, and the two agents below each own one.

## One pass, two agents

| agent | question | signal |
| --- | --- | --- |
| `invariant-auditor` | does the change match its design record? | the record |
| `template-reviewer` | is this still an interface downstream projects should want? | `bootstrap`/`rebase` behaviour, `welcomeText`, `.template.json` |

Dispatch both in a single message.

**There is no `test-strengthener` or `race-prover` here, and there never will
be — this is not a per-change skip, it is permanent.** `templates/go`'s
`test-strengthener` is anchored to `make mutate`, which needs a mutation tool
that exists for Go and not for shell; its `race-prover` is anchored to
`make stress` and the race detector, and nothing in this repo starts two
goroutines against each other. An agent with no tool-grounded signal behind
it is an opinion wearing a verdict's clothes, which is the exact failure the
Go template's agent split exists to avoid — see
`templates/go/.claude/agents/*.md`'s doc comments on `model: inherit` for the
same reasoning applied the other direction.

There is also no idiom/formatting agent here, same reasoning as
`templates/go`: `shellcheck` (`make lint`, best-effort) already does
mechanically what it can, and there is no `modernize`-equivalent for POSIX
`sh` worth building an agent around.

**Skip `invariant-auditor`** if there is no design record and the change is
small enough not to need one — if it needed one, that is itself the finding.

**One pass.** Do not loop.

## Then

The two agents are read-only; they report findings, they do not edit. Present
them grouped by agent, ordered so the things that need a human decision come
first. Specifically call out:

- **Invariant drift**, and which side is wrong — the code or the record.
- **A downstream-facing behaviour change** `template-reviewer` flags —
  anything a project that already stamped from this template would notice on
  its next `make rebase`.

End with one honest line on whether this change is now trustworthy, and name
what is still unverified.
