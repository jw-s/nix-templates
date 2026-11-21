---
name: architecture
description: Write or revise docs/design/ARCHITECTURE.md — the single entry point describing what this repo's own tooling is for, its constraints, and how concerns cut across the registry, the scripts, and the fixtures. Use at repo start, or when a decision changes the shape of the system.
argument-hint: [the idea, or what changed]
allowed-tools: Bash(ls *) Bash(echo *)
license: MIT
---

Shape the system: **$ARGUMENTS**

```!
ls docs/design/ 2>/dev/null; echo "--- templates ---"; ls -d templates/*/ 2>/dev/null; echo "--- test suites ---"; ls -d test/*/ 2>/dev/null
```

This is **rare**. Once at the start, then amended when a decision changes the
shape. It is not a per-feature step — an overview rewritten every change is
one nobody trusts, and `/design` already handles per-decision amendments.

**Scope note:** this skill is for `docs/design/ARCHITECTURE.md` at the repo
root — this repo's own development. A change inside `templates/go/` uses that
template's own `/architecture`, scoped to `templates/go/`, which describes a
*stamped project*, not the registry.

## Which mode are you in

**No `ARCHITECTURE.md` yet — greenfield.** There is no tree to read yet in the
sense that matters, so this is a conversation. Ask about purpose, what the
registry talks to, and the two or three qualities that override convenience.
Keep asking until you could write the Purpose paragraph without listing
templates; if you cannot, the scope is not settled and that is the finding.

**It exists — amendment.** Read it, read the design records added since, and
change only what the new decision actually changed. Resist rewriting prose
that is still true.

## Write it

`docs/design/ARCHITECTURE.md`, keeping the headings already in the shipped
document.

**The rule that keeps this document alive:** it holds what the tree cannot
say — purpose, context, quality goals, cross-cutting concepts, known debt. It
must **not** hold a directory listing or a copy of `flake.nix`'s
`templates` attribute set. `ls templates/` and the tree itself already hold
that accurately, and a prose copy is wrong within a month. Group things into
layers and explain the rule each layer obeys; do not enumerate every file.

Specifically:

- **Quality goals: at most five, ordered, each falsifiable.** "Reliable" is
  not a goal. "`nix flake init -t` never fetches nixpkgs" is.
- **Cross-cutting concepts is the section that earns the most.** It is where
  "how does template rendering work everywhere?" or "how is provenance
  tracked?" gets answered once instead of per decision. Keep it to the
  architectural subset — `CLAUDE.md` holds the full set of standing rules.
- **Risks and known debt should rarely be empty.**
- Cite design records next to the part of the system they explain. Do not
  build a second decision log — `docs/design/README.md` is the authority.
- There is no `depguard`-equivalent enforcement tool here (no import graph to
  police). A rule about which script may call which stays prose, checked by
  `invariant-auditor`, not a lint rule — see `docs/design/README.md`'s note on
  this.

## Verify

```
make arch
```

This checks the document against the real tree: a `templates/*` path it names
that does not exist, a top-level `templates/*` directory it never mentions,
and dangling record links. It no-ops when `ARCHITECTURE.md` is absent.

If a template is deliberately too minor to describe, add it under
**Deliberately not described** rather than weakening the check.

## Then stop

Say what you wrote or changed. If this was greenfield, offer `/design` for the
first real decision.
