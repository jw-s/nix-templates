---
name: architecture
description: Write or revise docs/design/ARCHITECTURE.md — the single entry point describing what the system is for, its constraints, and how concerns cut across packages. Use at project start, or when a decision changes the shape of the system.
argument-hint: [the idea, or what changed]
allowed-tools: Bash(ls *) Bash(echo *) Bash(go list *)
license: MIT
---

Shape the system: **$ARGUMENTS**

```!
ls docs/design/ 2>/dev/null; echo "--- specs ---"; ls openspec/specs/ 2>/dev/null; echo "--- packages ---"; go list ./... 2>/dev/null || ls -d internal/*/ cmd/*/ 2>/dev/null
```

This is **rare**. Once at the start, then amended when a decision changes the
shape. It is not a per-feature step — an overview rewritten every sprint is one
nobody trusts. Per-feature decisions are OpenSpec changes, proposed with
`/opsx:propose` into `openspec/changes/<change-id>/` and folded into
`openspec/specs/` by `/opsx:archive`. This document is the one thing OpenSpec
does not have: the whole-system view those specs sit inside.

## Which mode are you in

**No `ARCHITECTURE.md` yet — greenfield.** There is no code to read, so this is
a conversation. Ask about purpose, what the system talks to, and the two or
three qualities that will override convenience. Keep asking until you could
write the Purpose paragraph without listing features; if you cannot, the scope
is not settled and that is the finding.

**It exists — amendment.** Read it, read the OpenSpec changes archived since
(`openspec/changes/archive/`) and the `openspec/specs/` capabilities they
touched, and change only what the new decision actually changed. Resist rewriting prose that
is still true; a diff a reviewer can read is the point.

## Write it

`docs/design/ARCHITECTURE.md`, keeping the headings in the shipped example.

**The rule that keeps this document alive:** it holds what the code cannot
say — purpose, context, quality goals, cross-cutting concepts, known debt. It
must **not** hold a package list, type definitions, or a dependency graph.
`go list ./...`, `go doc ./...` and the compiler already hold those accurately,
and a second copy is wrong within a month. Group packages into layers and
explain the rule each layer obeys; do not enumerate them.

Specifically:

- **Quality goals: at most five, ordered, each falsifiable.** "Fast" is not a
  goal. "Startup under 50ms" is. If everything is a goal then nothing is, and
  the section stops constraining anything.
- **Cross-cutting concepts is the section that earns the most.** It is where
  "how do we do errors / config / concurrency here?" gets answered once instead
  of per feature. Keep it to the architectural subset — `CLAUDE.md` holds the
  full set of standing rules and duplicating it buys nothing.
- **Risks and known debt should rarely be empty.** An empty section there is
  usually dishonest rather than accurate.
- Cite the `openspec/specs/<capability>/` next to the part of the system it
  specifies. Do not restate its requirements here, and do not build a second
  decision log — `openspec/specs/` is the current truth, each archived change
  under `openspec/changes/archive/` carries its own `proposal.md` and
  `design.md`, and a copy here drifts from both.
- Dependency rules that are genuinely enforced belong in `.golangci.yml` as
  `depguard` rules, not here. A rule stated only in prose is already decaying.

## Verify

```
make arch
```

This checks the document against the real tree: packages it names that do not
exist, top-level `internal/` packages it never mentions, and links to
documents under `docs/design/` that are not there. It is also a `nix flake
check` check, so drift is a failing build.

If a package is deliberately too minor to describe, add it under **Deliberately
not described** rather than weakening the check — one line, so the omission is
a decision on the record.

## Then stop

Say what you wrote or changed. If this was greenfield, offer `/opsx:propose`
for the first real change — the overview says what the system is, not how any
part of it works, and the first OpenSpec change is where that starts.
