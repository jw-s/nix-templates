# 0004. Give `make lint`'s `shellcheck` a hermetic, pinned home without a `nixpkgs` input

Status: proposed · Date: 2026-11-22 · Plan: — · Relates to: 0001

## Problem

`ARCHITECTURE.md`'s Risks and known debt section names it directly: `make
lint`'s `shellcheck` is not pinned or vendored anywhere in this repo. The
`Makefile`'s `lint` target shells out to whatever `shellcheck` happens to be
on a contributor's `PATH`, or skips with a message if none is installed.
Two contributors — or the same contributor across two machines — can get
different lint findings from the same tree, and `lint` can never join
`make check` as long as "present and some unknown version" is the best
guarantee available. The obvious fix, a Nix `devShell` or `checks` output
pinning `nixpkgs#shellcheck`, was already rejected once in
[0001](0001-dogfood-the-harness.md): it would add a `nixpkgs` input to the
root `flake.nix`, which every `nix flake init -t` against this repo would
then pay for, whether or not anyone ever runs `make lint`. That rejection
still holds; it just leaves the actual problem — version drift — unsolved.

## Decision

Pin `shellcheck` by downloading a specific, checksum-verified release binary
with a plain POSIX `sh` script — no Nix involved at all, so the root
`flake.nix` stays input-free. The one entry point that pins this down:

```
sh scripts/lint-install.sh
```

Contract:
- On a host OS/arch with a pinned release: fetches it into a local cache,
  verifies its SHA-256 against a value pinned in the script itself, prints
  the verified binary's absolute path on stdout, and exits 0.
- On a host OS/arch with no pinned release: prints nothing to stdout, exits
  0 — the same "not installed, skipping" posture `make lint` already has
  today, just reached by a different gap.
- On a checksum mismatch: prints nothing to stdout, exits non-zero. This one
  case does **not** degrade to a silent skip — executing a binary that
  doesn't match its pinned hash is a different kind of failure than "the
  tool isn't here," and failing loudly is the deliberate choice (see
  Rejected alternatives).

`make lint` always calls this script and always invokes whatever path it
prints — never a `$PATH`-found `shellcheck` — so every contributor who can
reach the network once gets byte-identical lint behavior forever after,
which is the whole point of pinning. `lint` stays its own `Makefile` target,
separate from `check`, because unlike `test/redgreen/` and `test/check/`'s
fixtures, a first-ever `make lint` on a fresh machine still needs network
access to populate the cache — `make check`'s no-network guarantee
(`ARCHITECTURE.md` quality goal 1, [0001](0001-dogfood-the-harness.md)'s
INV-3) is not up for renegotiation just because the tool is now pinned.

## Prior art

Pinning a tool version via a checksum-verified download is a problem other
projects commonly face — not narrow or internal-only to this repo — so a
research pass ran before writing this section.

Downloading a pinned release tarball and verifying its SHA-256 before using
it is the standard shape other projects use to get a reproducible
`shellcheck` without a package manager — CI workflows across several
unrelated repos do exactly this: fetch the official release, `sha256sum -c`
against a pinned digest, extract, and invoke, often keyed by a per-platform
digest table (Linux/macOS, amd64/arm64) rather than one hash. This record
follows that shape. It departs from the common CI variant in one way: most
of those examples check for an already-installed `shellcheck` first and only
fetch as a fallback. This record rejects that fallback (see below) — the
goal here is identical behavior across every contributor's machine, not
minimizing one CI run's network use.

## Invariants

- **INV-1** WHEN `scripts/lint-install.sh` is fed a local fixture release
  whose SHA-256 matches the value pinned for it, the script SHALL print that
  fixture's path on stdout and exit 0. (Test)
- **INV-2** WHEN `scripts/lint-install.sh` is fed a local fixture release
  whose SHA-256 does not match the pinned value, the script SHALL print
  nothing to stdout and SHALL exit non-zero. (Test)
- **INV-3** WHEN the host OS/arch has no entry in `scripts/lint-install.sh`'s
  pinned digest table, the script SHALL print nothing to stdout and SHALL
  exit 0. (Inspection)
- **INV-4** `make lint` SHALL invoke only the path `scripts/lint-install.sh`
  prints on stdout, and SHALL NOT fall back to a `shellcheck` found via
  `command -v` or `$PATH`. (Inspection)
- **INV-5** `make check` and `make test` SHALL NOT invoke
  `scripts/lint-install.sh`, and SHALL NOT require network access — this
  refines [0001](0001-dogfood-the-harness.md)'s INV-3 to say explicitly that
  pinning the tool does not fold `lint` back into the gate. (Inspection)
- **INV-6** WHEN a single run of `test/lint-install/run-fixtures.sh`
  exercises both INV-1's matching-checksum case and INV-2's
  mismatching-checksum case, the suite SHALL report both outcomes and SHALL
  exit non-zero if either expectation was violated, independent of whether
  the other case passed — the same never-let-one-mask-the-other shape as
  [0001](0001-dogfood-the-harness.md)'s INV-5, applied to this smaller
  fixture suite instead of the top-level gate. (Test, composes INV-1 and
  INV-2)

## Rejected alternatives

**A separate, non-root flake with its own pinned `nixpkgs`**, used only by
`make lint`, never touched by `nix flake init -t`. Rejected because it still
requires a contributor to have Nix at all just to lint shell scripts, and
doubles the Nix surface area in this repo for one best-effort target — a
~30-line POSIX script does the same job without demanding a tool most
contributors reach for `make lint` without ever needing otherwise.

**Vendor a release binary per OS/arch into the repo**, checked into git.
Fully offline forever, but multiplies binary blobs in git history — one set
per pinned version bump, forever — against a repo that is otherwise entirely
text and shell.

**Prefer a `$PATH`-found `shellcheck`, fetch only as a fallback.** This is
the most common shape in the CI examples surveyed above, but it reintroduces
exactly the version-drift problem this record exists to close: two
contributors with different pre-installed versions would still see
different findings.

**Treat an unsupported platform and a checksum mismatch identically** (both
soft-skip, exit 0). Simpler — one code path — but means a tampered or
corrupted download fails open instead of loud. A missing release is an
absence; a bad checksum is an integrity failure, and those deserve different
exit codes.

## Consequences

- `scripts/lint-install.sh` needs a digest table — version, OS, arch, SHA-256
  — that has to be bumped by hand on every `shellcheck` version bump, a
  maintenance chore that does not exist today.
- A new fixture suite, `test/lint-install/`, joins `test/redgreen/` and
  `test/check/` at the repo root — network-free by construction (it feeds
  the script local fixture files, never a real URL), so it can sit beside
  the other two without reopening `make check`'s no-network guarantee. If
  this record is accepted, `.claude/settings.json`'s `PostToolUse` guard list
  and `CLAUDE.md`'s "`make check`'s three parts never short-circuit" line
  both need updating to account for a fourth command — that edit is left to
  the plan, not decided here.
- `make lint` goes from "best-effort, maybe absent" to "best-effort, maybe
  network-gated" — still not part of `make check`, but now failable in a new
  way (a bad checksum) that today's version can't produce.
- Does not amend `ARCHITECTURE.md`'s Risks and known debt bullet about this
  exact gap by itself; accepting this record is what retires that bullet,
  and that edit belongs to the plan's last wave, same pattern
  [0001](0001-dogfood-the-harness.md) and
  [0003](0003-interactive-design-skill.md) both used.
