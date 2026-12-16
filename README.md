# nix-templates

Project templates that ship the scaffolding agentic work depends on: one check
command, a pinned toolchain, and written-down design and plan artifacts.

## Use

```sh
mkdir myproject && cd myproject
nix flake init -t github:jw-s/nix-templates#go
nix run .#bootstrap -- github.com/jw-s/myproject
```

`nix flake init` **will not overwrite existing files**, so it is also safe to run
inside an existing repo — it stamps in only what is missing. Two consequences
worth knowing there:

- If the repo is already a git repo, `git add -A` first. Nix cannot see
  untracked files, so `nix run .#bootstrap` will not find the flake otherwise.
- Your existing `go.mod` and `README.md` survive untouched. Since `go.mod` is
  authoritative for the module path, bootstrap takes the path from it and the
  argument you pass only names the binary. It says so when this happens.

Templates cannot interpolate — `nix flake init` copies files verbatim — so the
tree lands with `APPNAME` and `MODULE_PATH` placeholders and `nix run
.#bootstrap` fills them in, vendors dependencies, and removes itself.

## Rebase: merging later template changes into an existing project

A template is normally a one-shot copy — the project and the template drift
apart from the moment it is stamped, and every later improvement here has to be
hand-copied, which in practice means never. So bootstrap records which revision
of this repo the project came from in `.template.json`, and the project keeps a
`rebase` app that uses it:

```sh
make rebase ARGS='--dry-run'    # or: nix run .#rebase -- --dry-run
make rebase
```

The mechanism is the standard one, the same as
[cruft](https://github.com/cruft/cruft) and
[copier](https://github.com/copier-org/copier) use: a three-way merge with the
template as the common ancestor. Both the recorded revision and the target
revision are materialised and *rendered* — placeholders substituted exactly as
bootstrap did, so a file is only reported as changed when the template really
changed it — and the project's own copy is the third side. `git merge-file`
merges each file, so local edits survive and real collisions arrive as the
conflict markers every editor and agent already understands. The implementation
is one shell script — ~330 lines of it code, the rest the reasoning — with no
Python, no CLI to install and nothing to pin:
`templates/go/scripts/rebase.sh`.

Per file it either takes the change, merges it, or refuses and says why:

| | |
| --- | --- |
| unchanged upstream | left alone, whatever the project did to it |
| changed upstream, untouched here | taken |
| changed on both sides | three-way merged; conflict markers if the lines collide |
| deleted here | left deleted — not resurrected |
| deleted upstream | removed only if the project never touched it |
| `flake.lock`, `go.sum`, `vendor/` | never merged; `make update` / `make deps` regenerate them |

Everything lands as unstaged working-tree changes, so `git diff` is the review
and `git restore .` is the undo button — which is why it refuses to run over
uncommitted changes to tracked files. It exits non-zero when conflicts remain,
like `git merge` does.

**For a project stamped before this existed**, there is no `.template.json` and
no rebase app. Re-running `nix flake init -t github:jw-s/nix-templates#go`
stamps in only what is missing — which is exactly those two files — and then:

```sh
git add -A        # Nix cannot see untracked files
bash scripts/rebase.sh --from <the rev you started from> --dry-run
```

The merge brings `flake.nix` and the `Makefile` forward with it, so the app and
`make rebase` exist from then on. `--from` is needed only that first time.
`.template.json` is provenance, not configuration: hand-editing the revision
either re-applies changes the project already has or silently skips ones it
does not.

### Migrating across 0005: `/design` and `/plan` become OpenSpec

Rebasing onto a revision that includes
[0005](docs/design/0005-openspec-with-owned-executor.md) is a deliberate
breaking change to the golden path, not a merge to smooth over:

- **Removed upstream:** `.claude/skills/design/`, `.claude/skills/plan/`,
  `docs/design/README.md` and the `0000` example record and plan. Rebase
  deletes each one the project never modified, and keeps any it did.
- **Changed meaning:** `/build` takes an OpenSpec change id
  (`openspec/changes/<id>/`), not a plan number, and ticks groups only
  through `scripts/tick.sh`. `/harden` audits a change's requirements and
  scenarios, not `INV-n` lines.
- **New tool:** `make check` now also runs `openspec validate --all --strict`,
  from `pkgs.openspec` in the dev shell. After the rebase, `direnv reload` (or
  re-enter `nix develop`). If the shell then fails to evaluate, the project's
  `flake.lock` pins a nixpkgs older than `openspec`: run `make update`.
  Until then `make check` is red and says so.

Your own `docs/design/NNNN-*.md` records and `docs/plans/NNNN-*.md` plans are
never touched — they are yours, not the template's. **Finish any plan already
in flight before rebasing**: the old `/build NNNN` is what executes it, and
after the rebase it is gone. If you have already rebased, either `git restore`
the old `.claude/skills/build/` from before the rebase commit long enough to
finish, or rewrite the remaining waves as an OpenSpec change
(`/opsx:propose`, one `## N.` group per wave) and `/build` that. Keep the old
records as history; there is no tool that converts them.

## templates/go

Go + Nix. What it gives you:

| | |
| --- | --- |
| `/architecture`, `/design`, `/plan`, `/build`, `/harden` | the golden path: system overview → decision record → waves of verifiable tasks → parallel execution → quality pass |
| `make quick` / `make dev` | per-edit and per-batch feedback, seconds, wired to the hooks |
| `make check` | `nix flake check`: build, lint, fmt, race, modernize — CI and the `Stop` hook use the same command |
| `make mutate` | mutation testing via a pinned `gomutants`: does the test suite assert anything? |
| `flake.nix` | `buildGo127Module`, `vendorHash = null` with `vendor/` committed, version stamped via `ldflags` |
| `CLAUDE.md` / `AGENTS.md` | the expensive-to-discover facts, plus Go idiom and memory-model references |
| `docs/design/`, `docs/plans/` | an architecture overview whose drift fails the build, numbered records with an index, one worked example each |
| `.claude/agents/` | four single-purpose quality agents, each anchored to one command |
| `.claude/settings.json` | hooks so a session cannot end over a red tree |
| `make rebase` | three-way merge this template's later changes into the project |

### The golden path

```
/architecture <idea>  docs/design/ARCHITECTURE.md  what the system is for (run once)
/design <what>        docs/design/NNNN-*.md        the decision, and what lost
/plan NNNN            docs/plans/NNNN-*.md         waves of tasks, each with its proof command
/build NNNN                                        executes; parallel within a wave, worktree per task
/harden                                            mutation, concurrency, API, invariant drift
```

Each stops where the next begins. A design implemented in the same breath never
got reviewed; a task without a verification command is still design work; and a
green gate says the code works, not that the tests are worth anything.

`ARCHITECTURE.md` is the single entry point for an overview, and the one
document that claims to describe the whole system — which is exactly why it
rots. So `make arch` is a `nix flake check` check: add a package without
describing it, or describe one you deleted, and the build goes red. It holds
purpose, context, quality goals and cross-cutting concepts, and deliberately
**not** a package list or dependency graph, because `go list ./...` and the
compiler hold those accurately. Amendments arrive as the last task of a plan,
after the code exists, so it describes what was built. It is opt-in: delete the
file and the check no-ops.

**Relation to spec-driven development.** The artifacts deliberately match the
conventions, so plans read the same to anyone arriving from
[spec-kit](https://github.com/github/spec-kit): `[P]` marks parallel-safe
tasks, and the phases map as `/design` ≈ `constitution`+`specify`, `/plan` ≈
`plan`+`tasks`, `/build` ≈ `implement`. The implementation does **not** match —
spec-kit ships ~136 KB of command prompts and ~1,900 lines of runtime bash
installed by a Python CLI, which is both unpinnable from a flake and larger
than this entire template. All four skills here total ~330 lines of markdown
that read a plan file and run `make` targets — spec-kit's `specify.md` alone is
18 KB — so porting them to another harness is a copy-paste. Nothing stops you running `uvx specify init --here` on top if you
want the full thing; the reverse is not true, since spec-kit wants to own your
branch model and docs tree.

One deliberate divergence: spec-kit's `specify` produces a user-story spec,
which is a different artifact from a decision record. Design records here keep
a **Rejected alternatives** section, because an agent re-opening a settled
question is the failure mode that costs most, and nothing else prevents it.

Three choices worth knowing about before you adopt it:

- **`vendor/` is committed and `vendorHash = null`.** A `vendorHash` has to be
  recovered by building with `lib.fakeHash` and reading the expected value out of
  the failure — a loop agents are bad at, because the hash is not derivable from
  source. Committing `vendor/` makes a dependency change one deterministic
  command and lets `nix build` work offline. The cost is repo size and noisy
  diffs, which `CLAUDE.md` marks non-reviewable. `proxyVendor` is in `flake.nix`
  as a commented alternative for cgo-dependent projects. Because a flake builds
  from the git tree, `make deps` stages what it generates and `make check`
  refuses to run over untracked files — otherwise a new `vendor/` is invisible
  to the build and reports "inconsistent vendoring".
- **No `pkg/`.** It appears nowhere in official Go guidance; `internal/` is
  compiler-enforced and does the job.
- **`gomutants` is pinned in the flake with resolved hashes.** It is not in
  nixpkgs, so the template pays the `vendorHash` chase once, here, and no
  project using the template ever pays it. That buys `make mutate`, which is
  the only objective answer to "do these tests assert anything?" — it found a
  real survivor in the template's own starter tests, where deleting
  `fs.SetOutput(stderr)` left every test green. Bumping its version means
  re-resolving both hashes.

Go version is pinned in two places that must agree — `go.mod` and
`buildGo127Module`/`go_1_27` in `flake.nix`. `gotools` is rebuilt against that
pinned Go rather than taken as-is, because nixpkgs builds it against the
default Go and a version-skewed `modernize` analyses nothing while still
exiting 0.

## Developing this repo

The registry and its scripts have the same kind of scaffolding `templates/go`
ships downstream, adapted to what this repo actually is — shell and Nix, no
compiler. `CLAUDE.md` is the entry point: the golden path
(`/architecture` → `/design` → `/plan` → `/build` → `/harden`), `make check`,
and the rules that are not obvious from the tree. `docs/design/0001-dogfood-the-harness.md`
is the record of why it exists and what it deliberately does not copy
verbatim from `templates/go/`.

## Testing this repo's own scripts

`nix flake init -t` copies `templates/<name>/` verbatim into every stamped
project, so a fixture suite for one of the template's own shell scripts does
not belong under `templates/`: it would ship to every project forever, testing
a tool that project will never modify. Those fixtures live at the repo root
instead, one directory per script:

```sh
sh test/redgreen/run-fixtures.sh   # templates/go/scripts/redgreen.sh
```

No Nix needed — just `sh`, `git` and `mktemp` — and nothing here is wired into
a flake check, on purpose: a `checks` output needs a builder, which means an
`nixpkgs` input, and that gets fetched every time someone runs `nix flake init
-t` against this repo regardless of whether `checks` is ever touched. Run it
by hand after changing the script it covers.

## Adding a template

Drop it in `templates/<name>/` and add an entry to `templates` in `flake.nix`
with a `description` and a `welcomeText` saying what to run next.
