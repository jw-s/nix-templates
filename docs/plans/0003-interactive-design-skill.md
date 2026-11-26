# Plan 0003. Make `/design` interactive and research-backed

Design: [0003](../design/0003-interactive-design-skill.md) — every plan links
exactly one design record.

## Context

`docs/design/0003-interactive-design-skill.md` is `proposed`. It rewrites
`.claude/skills/design/SKILL.md`'s step 2 from a fixed "ask at most three
questions" upfront batch into three ordered parts — unchanged context
gathering, then real one-at-a-time dialogue with no round cap, then an
explicit judge-then-maybe-research gate before step 3 drafts the Decision
section. It also adds an optional **Prior art** section to the record
template, present only when research ran, and grows the skill's
`allowed-tools` frontmatter to include `WebSearch`/`WebFetch`.

This plan turns that decision into tasks. The whole change lives in a
prompt, not a program: five of the six invariants are `Inspection`, the
sixth (`INV-6`) is `Demonstration` — the design record itself says no fixture
suite can exercise any of them, so `make check` never runs for this plan.
Verification is reading the skill file back, and — for `INV-6` — actually
running the rebuilt `/design` once for real.

## Independence

- **Disjoint files.** Wave 1's two tasks own `.claude/skills/design/SKILL.md`
  and `docs/design/README.md` respectively — no overlap, so both run in
  parallel, each in its own `task-executor` worktree, same as 0002's Wave 1.
- **Wave 2 is not worktree work.** Its task requires a real back-and-forth
  conversation with the user — a dispatched `task-executor` has no user to
  dialogue with — so it runs directly in the main session, after Wave 1 lands,
  the same way 0001's and 0002's final "run the full gate" tasks ran directly
  rather than through a worktree.

## Wave 1 — rebuild the skill and its documented template — done

- [x] [P] **Rewrite `.claude/skills/design/SKILL.md`'s step 2 into the
      three-part sequence 0003 specifies, and update its frontmatter.**
      Replace today's single "ask at most three questions" step with:
      - **Step 2, renamed "Hone in via real dialogue"** — one question at a
        time, the next shaped by the last answer, continuing only while a
        further answer would still change the design, no fixed upper bound
        on rounds.
      - **A new step 2.5, "Judge, then maybe research"** — before step 3
        drafts the Decision section, state in one sentence whether the
        problem is one other projects commonly face or narrow/internal-only;
        only the former runs a `WebSearch`/`WebFetch` pass; the judgment
        itself is always stated to the user, including a skip.
      - **Step 3's heading list** gains an optional **Prior art** bullet,
        placed after Decision, present only when step 2.5's research ran:
        what was found, and whether the record followed or departed from it.
      - **The frontmatter's `allowed-tools` line** grows to include
        `WebSearch` and `WebFetch` alongside the existing `Bash(...)` entries.
      owns: `.claude/skills/design/SKILL.md`
      discharges: INV-1, INV-2, INV-3, INV-4, INV-5 (Inspection)
      → Inspection: read the file back and confirm all four bullets above
      hold. Mechanical floor:
      `grep -q 'one question at a time' .claude/skills/design/SKILL.md && grep -q 'no fixed upper bound' .claude/skills/design/SKILL.md && grep -q 'Judge, then maybe research' .claude/skills/design/SKILL.md && grep -q 'Prior art' .claude/skills/design/SKILL.md && grep -E '^allowed-tools:.*WebSearch' .claude/skills/design/SKILL.md >/dev/null && grep -E '^allowed-tools:.*WebFetch' .claude/skills/design/SKILL.md >/dev/null && ! grep -q 'at most three questions' .claude/skills/design/SKILL.md`

- [x] [P] **Note in `docs/design/README.md`'s Conventions section that a
      record's Prior art section is optional, present only when research
      ran.** One line, next to the existing description of the record
      template, so `invariant-auditor` and any future tooling that
      enumerates expected headings doesn't treat it as always required —
      per 0003's Consequences.
      owns: `docs/design/README.md`
      discharges: none — documentation cross-link, not a new invariant.
      → Inspection: the Conventions section states Prior art is optional and
      conditional on research having run. Mechanical floor:
      `grep -qi 'prior art' docs/design/README.md`

### Evidence

- INV-1, INV-2, INV-3, INV-4, INV-5 (Inspection) · rewrote `.claude/skills/design/SKILL.md`'s step 2 into "Hone in via real dialogue" (one question at a time, no fixed upper bound), added step 2.5 "Judge, then maybe research" (always-stated one-sentence judgment, research only when the problem is one other projects commonly face), added the optional Prior-art bullet to step 3's heading list, and grew `allowed-tools` with `WebSearch`/`WebFetch` · mechanical floor `grep -q 'one question at a time' ... && ! grep -q 'at most three questions' ...` · exit 0
- documentation cross-link (no invariant) · added a Conventions-section line to `docs/design/README.md` stating Prior art is optional, present only when `/design`'s research step ran · mechanical floor `grep -qi 'prior art' docs/design/README.md` · exit 0
- Wave gate · both branches fast-forward/clean-merged with no conflicts (confirming the plan's independence claim) · `make check` · exit 0

## Wave 2 — close out, demonstrated live — done

- [x] **Run the rebuilt `/design` for real against a genuine pending
      decision — giving `make lint`'s `shellcheck` a hermetic home without
      a `nixpkgs` input, the second item in `ARCHITECTURE.md`'s Risks and
      known debt section — and confirm the result carries evidence of the
      whole flow on one page.** Performed directly in the main session, not
      a dispatched worktree, since it needs a real user to answer real
      questions. The resulting record is left at status `proposed`; accepting
      and implementing it is a future decision, out of scope here, the same
      way 0001 kept "add a second template" out of scope for itself.
      owns: none (produces a new `docs/design/NNNN-*.md` record as a
      byproduct, not a plan artifact)
      discharges: INV-6 (Demonstration, composes INV-1, INV-2, INV-4, INV-5)
      → Demonstration: run `/design` on the lint-hermeticity question; by eye,
      confirm the resulting record's Problem/Decision show a later question
      shaped by an earlier answer, the one-sentence research-or-skip judgment
      is stated, and — only if that judgment triggered research — a Prior art
      section names what was found and whether the record followed or
      departed from it. Mechanical floor, run after the record exists:
      `grep -q '^## Prior art' docs/design/NNNN-*.md` when research ran;
      when it did not, confirm its absence matches a stated skip rather than
      a silently dropped step.

- [x] **Run `make check` once, to confirm this plan's two file edits broke
      nothing mechanical.** Not a `discharges` target — no invariant in 0003
      is `Test`-method — just the standing rule that nothing gets left red.
      owns: none
      discharges: none
      → `make check`

### Evidence

- INV-6 (Demonstration, composes INV-1, INV-2, INV-4, INV-5) · ran `/design` live against "Giving make lint's shellcheck a hermetic home without a nixpkgs input" · asked one question at a time, each shaped by the last answer (non-Nix vs Nix → fetch vs vendor → join make check? → pinned vs system shellcheck → failure-mode split), no fixed round cap; stated the one-sentence research-or-skip judgment ("this is a problem other projects commonly face... so I'll run a short research pass"), ran `WebSearch`, and wrote the resulting `docs/design/0004-hermetic-shellcheck-without-nixpkgs.md` with a Prior art section naming the pinned-checksum-download pattern found and where this record follows vs. departs from it · mechanical floor `grep -q '^## Prior art' docs/design/0004-hermetic-shellcheck-without-nixpkgs.md` · exit 0
- standing rule (no invariant) · confirmed no breakage from this plan's edits · `make check` · exit 0
- correction (post-hoc, found by `/harden`'s `invariant-auditor`) · the judgment sentence above was stated to the user live but never landed *in* `0004-hermetic-shellcheck-without-nixpkgs.md`, so INV-6 as written in 0003's record ("the finished file SHALL show evidence of ... a stated judgment per INV-4") was only two-thirds met — Problem/Decision and Prior art were there, the persisted judgment was not. Fixed by adding an instruction to `SKILL.md` step 3 to persist the judgment into the record (Prior art's opening line when research ran, Decision's opening line when skipped), then back-filling that line into `0004.md`'s Prior art section · `make check` · exit 0

_(filled in by `/build` as each task lands)_

## Notes

- No invariant in 0003 has method `Test`, so nothing here needs the
  revert-and-show-red proof `/plan`'s own instructions call for on `Test`
  tasks — there is no fixture to revert.
- This plan does not amend `docs/design/ARCHITECTURE.md`. 0003 changes a
  skill's prompt, not the registry's shape, and its Consequences section
  does not claim an overview change.
- `templates/go/.claude/skills/design/SKILL.md` is untouched — a separate,
  independent file per `CLAUDE.md`'s scope note. The same improvement there,
  if wanted, is its own decision inside `templates/go`.
