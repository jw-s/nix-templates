# nix-templates

Nix flake templates for projects you build with a coding agent. Each one ships
the scaffolding that work depends on: a single check command, a pinned
toolchain, written-down specs, and hooks that stop an agent session from
quietly ending on a red tree.

| Template | What it is |
| --- | --- |
| [`go`](templates/go) (default) | Go + Nix, with [OpenSpec](https://github.com/Fission-AI/OpenSpec) specs and a test-first executor for [Claude Code](https://claude.com/claude-code) |

**Contents:** [Requirements](#requirements) · [Quick start](#quick-start) ·
[The Go template](#the-go-template) · [Rebase](#rebase-merging-later-template-changes-into-an-existing-project) ·
[Contributing](#contributing) · [License](#license)

## Requirements

- [Nix](https://nixos.org/download/) with
  [flakes enabled](https://wiki.nixos.org/wiki/Flakes). It supplies the rest of
  the toolchain: Go, linters, OpenSpec.
- `git`.
- Optional: [direnv](https://direnv.net/), to enter the dev shell on `cd`.
- Optional: Claude Code, for the slash commands, agents and hooks. The build,
  the checks and the `make` targets work without it.

The Go template's flake targets Linux and macOS, on x86_64 and aarch64.

## Quick start

```sh
mkdir myproject && cd myproject
nix flake init -t github:jw-s/nix-templates#go
nix run .#bootstrap -- github.com/you/myproject

git init && git add -A && git commit -m "init"
nix develop         # or: direnv allow
make check
```

Templates cannot interpolate (`nix flake init` copies files verbatim), so the
tree lands with `APPNAME` and `MODULE_PATH` placeholders. `bootstrap` fills
them in, vendors dependencies, and removes itself.

### In an existing repo

`nix flake init` **will not overwrite existing files**: it stamps in only what
is missing. Two consequences:

- Run `git add -A` before `bootstrap`. Nix cannot see untracked files in a git
  repo, so it will not find the flake otherwise.
- Your `go.mod` and `README.md` survive. `go.mod` is authoritative for the
  module path, so `bootstrap` takes the path from it, says so, and uses the
  argument you pass only to name the binary.

### Before you start an agent session

The template includes `.claude/settings.json`, which pre-approves a list of
`make`, `go` and `git` commands and runs `make` targets from hooks. Read it
first, as you would any project configuration that runs commands on your
machine.

## The Go template

| | |
| --- | --- |
| `/architecture`, `/opsx:propose`, `/build`, `/harden`, `/opsx:archive` | the golden path: system overview → OpenSpec change → one fresh agent per task group → quality pass → merge into the current spec |
| `make quick` / `make dev` | per-edit and per-batch feedback, seconds, wired to the hooks |
| `make check` | `nix flake check` (build, lint, fmt, race, modernize) then `openspec validate --all --strict`; both always run. The `Stop` hook and `tick.sh` use the same command, and your CI should too |
| `make mutate` | mutation testing via a pinned `gomutants`: does the test suite assert anything? |
| `make redgreen` | would this test have failed before the change? Run against a stub-first `red:` commit |
| `scripts/tick.sh`, `scripts/ralph.sh` | the only thing that ticks `tasks.md`, and an unattended loop over `/build` |
| `flake.nix` | `buildGo127Module`, `vendorHash = null` with `vendor/` committed, version stamped via `ldflags`; `pkgs.openspec` in the dev shell |
| `CLAUDE.md` / `AGENTS.md` | the expensive-to-discover facts, plus Go idiom and memory-model references |
| `docs/design/ARCHITECTURE.md`, `openspec/` | a whole-system overview whose drift fails the build; current-truth specs plus changes in flight |
| `.claude/agents/` | six single-purpose agents, each anchored to one signal |
| `.claude/settings.json` | hooks so a session cannot end over a red tree |
| `make rebase` | three-way merge this template's later changes into the project |

### The golden path

```
/architecture <idea>  docs/design/ARCHITECTURE.md  what the system is for (run once)
/opsx:propose <what>  openspec/changes/<id>/       proposal, design, spec deltas, tasks.md
/build <id>                                        one `## N.` group per fresh agent; tick.sh decides
/harden                                            mutation, concurrency, API, requirement drift
/opsx:archive <id>    openspec/specs/              fold the deltas into the current truth
```

Each stops where the next begins. A change implemented in the same breath as
it was proposed never got reviewed, and a green gate says the code works, not
that the tests are worth anything. Small changes need none of it. The
[stamped project's README](templates/go/README.md) walks through one change
end to end.

### Design choices

**Why OpenSpec, and why not its `apply`.** The spec *format* is stock
[OpenSpec](https://github.com/Fission-AI/OpenSpec): `openspec/specs/` is the
current truth, and each change is a proposal, a design (which keeps the
rejected approaches and why), spec deltas made of `SHALL` requirements with
`WHEN`/`THEN` scenarios, and a `tasks.md`. It comes pinned from nixpkgs, so
there is no CLI to install, and it keeps a living spec where per-feature
formats like spec-kit's go stale once the feature ships. The *executor* is the
template's own. OpenSpec's `apply` works through every task in one session, so
context piles up and the session that wrote the code is the one that judges
it. `/build` gives each `## N.` group a fresh implementer that commits a
failing test against a stub before implementing, then a fresh read-only
reviewer that names the test covering each scenario. Only `scripts/tick.sh`
ticks the group, and it refuses unless that evidence holds and `make check` is
green. [0005](docs/design/0005-openspec-with-owned-executor.md) has the full
reasoning and the alternatives that lost.

**`ARCHITECTURE.md` is checked.** It is the single entry point for an
overview, and the one
document that claims to describe the whole system — which is exactly why it
rots. So `make arch` is a `nix flake check` check: add a package without
describing it, or describe one you deleted, and the build goes red. It holds
purpose, context, quality goals and cross-cutting concepts, and deliberately
**not** a package list or dependency graph, because `go list ./...` and the
compiler hold those accurately. Amendments arrive as the last group of the
change that needed them, after the code exists, so it describes what was
built. It is opt-in: delete the file and the check no-ops.

Three more choices worth knowing about before you adopt it:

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

## Rebase: merging later template changes into an existing project

A template is normally a one-shot copy: project and template drift apart from
the moment it is stamped. So `bootstrap` records which revision of this repo
the project came from in `.template.json`, and the project keeps a `rebase`
app that uses it:

```sh
make rebase ARGS='--dry-run'    # or: nix run .#rebase -- --dry-run
make rebase
```

It is a three-way merge with the template as the common ancestor, the same
mechanism [cruft](https://github.com/cruft/cruft) and
[copier](https://github.com/copier-org/copier) use. Both template revisions are
rendered with your project's names first, so a file is reported as changed only
when the template really changed it. `git merge-file` then merges each file, so
local edits survive and real collisions arrive as ordinary conflict markers.
The implementation is one shell script,
[`rebase.sh`](templates/go/scripts/rebase.sh).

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
and `git restore .` is the undo button. That is why it refuses to run over
uncommitted changes to tracked files. It exits non-zero when conflicts remain,
like `git merge` does.

`.template.json` is provenance, not configuration: hand-editing the revision
either re-applies changes the project already has or silently skips ones it
does not.

Projects stamped before `rebase` or OpenSpec existed need extra steps: see
[docs/migrating.md](docs/migrating.md).

## Contributing

Issues and pull requests are welcome. This repo is shell and Nix, and its gate
needs only `sh`, `git`, `make`, `jq` and standard Unix tools. There is no Nix
build and no network access:

```sh
make check    # every fixture suite, plus the architecture check
make lint     # shellcheck, skipped if it is not installed
```

Run `make check` before opening a pull request. Beyond that:

- **Start with [`CLAUDE.md`](CLAUDE.md)**, for people as well as agents. It has
  the commands, the shell conventions, and the rules that are not obvious from
  the tree.
- **Write non-trivial changes down first**, as a record in
  [`docs/design/`](docs/design/README.md). A small fix does not need one.
  [`ARCHITECTURE.md`](docs/design/ARCHITECTURE.md) is the overview.
- **Fixtures live in `test/`, never under `templates/`.** `nix flake init`
  copies a template directory verbatim, so anything in there ships to every
  stamped project.
- **The root flake takes no inputs.** Adding one would make every
  `nix flake init` fetch it, which is also why the gate is not a flake check.

### Adding a template

Put it in `templates/<name>/`, add an entry to `templates` in `flake.nix` with
a `description` and a `welcomeText` saying what to run next, and describe it in
`docs/design/ARCHITECTURE.md` (`make check` fails until you do).

## License

[MIT](LICENSE). As an exception, projects generated from these templates may use
the template files under any terms, without keeping the copyright notice.

The OpenSpec-generated files in the Go template (`.claude/commands/opsx/` and
`.claude/skills/openspec-*/`) are not covered by that exception. They remain
under OpenSpec's own MIT license, which ships beside them as
[`.claude/OPENSPEC-LICENSE`](templates/go/.claude/OPENSPEC-LICENSE).
