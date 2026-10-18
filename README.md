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

## templates/go

Go + Nix. What it gives you:

| | |
| --- | --- |
| `make dev` | gofmt, vet, tests — seconds, wired to the `PostToolUse` hook |
| `make check` | `nix flake check`: build, lint, fmt, race, tests — CI and the `Stop` hook use the same command |
| `flake.nix` | `buildGo127Module`, `vendorHash = null` with `vendor/` committed, version stamped via `ldflags` |
| `CLAUDE.md` | the expensive-to-discover facts, plus Go idiom and memory-model references for the agent |
| `docs/design/`, `docs/plans/` | one worked example each |
| `.claude/settings.json` | hooks so a session cannot end over a red tree |

Two choices worth knowing about before you adopt it:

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

Go version is pinned in two places that must agree — `go.mod` and
`buildGo127Module`/`go_1_27` in `flake.nix`.

## Adding a template

Drop it in `templates/<name>/` and add an entry to `templates` in `flake.nix`
with a `description` and a `welcomeText` saying what to run next.
