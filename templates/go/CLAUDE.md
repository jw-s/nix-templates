# APPNAME

Go + Nix. Module path `MODULE_PATH`, one binary at `cmd/APPNAME`.

## Commands

| Command | What it does | When |
| --- | --- | --- |
| `make dev` | `gofmt -l`, `go vet`, `go test ./...` | after every edit; seconds |
| `make check` | `nix flake check` — build, lint, fmt, tests, hermetically | before claiming done |
| `make test PKG=./internal/x ARGS='-run TestName'` | one package or one test | while iterating |
| `make race` | `go test -race` | after touching anything concurrent |
| `make deps` | `go mod tidy && go mod vendor`, then stages them | after **any** dependency change |
| `make update` | `nix flake update` | only when deliberately moving pins |
| `make run ARGS='-version'` | run from source | manual check |

`make check` is the gate. `make dev` is a fast approximation of it, not a
substitute — it skips `golangci-lint`, the race detector and the Nix build.

The dev shell is entered by direnv (`.envrc` → `use flake`). Every command above
assumes you are inside it. If `go` is not on `PATH`, run `nix develop` first.

## Rules that are not obvious from the code

- **`make check` only sees git-tracked files.** A flake builds from the git
  tree, so an untracked file is not in the build source at all — not stale,
  absent. An untracked `vendor/` reports "inconsistent vendoring" even though
  `modules.txt` is correct locally, and an untracked `_test.go` is worse: the
  gate goes green having never compiled it. `git add` fixes it; no commit is
  needed, and `git add -N` is enough since Nix reads the working tree for
  content. `make deps` stages what it generates, and `make check` refuses to
  run while untracked files exist rather than reporting a result it cannot
  stand behind. New files therefore get staged as they are created.
- **Never hand-edit `vendor/`.** It is committed on purpose: `vendorHash = null`
  in `flake.nix` means Nix consumes the vendored tree directly, so adding a
  dependency is `go get ... && make deps` with no hash round-trip. The
  alternative — chasing a `vendorHash` through a deliberately failing build — is
  a loop agents handle badly. `vendor/` diffs are generated output; do not review
  them.
- **`internal/` is compiler-enforced, not a convention.** Logic goes there. Do
  not create `pkg/` — it appears nowhere in official Go guidance, and it buys
  nothing that `internal/` or the module root does not already give.
- **`cmd/APPNAME/main.go` stays thin.** Flag parsing, wiring, exit codes. The
  real work sits in `run()` so tests can call it without a process boundary.
- **The Go version is pinned twice** and must agree: `go 1.27` in `go.mod` and
  `buildGo127Module` / `go_1_27` in `flake.nix`. Bumping one without the other
  breaks the Nix build in a way `make dev` will not catch.
- **`flake.lock` moves only via `make update`.** Never edit it by hand.
- **Version stamping goes through `internal/version`.** `ldflags` in `flake.nix`
  sets it; a binary reporting `dev` did not come from `nix build`.
- Generated or ignored, never commit: `result`, `bin/`, `.direnv/`, `.gopath/`,
  `.gocache/`. The last two exist because the Nix store is read-only and Go
  needs a writable `GOPATH`/`GOCACHE`.

## Go idiom this module assumes

Not a style guide — `gofmt`, `go vet` and `golangci-lint` already enforce style,
and arguing with them is wasted work. These are the places where habits carried
over from older Go produce code that is redundant or wrong here. `go.mod`
declares **go 1.27**, so all of it is available.

- **Loop variables are per-iteration** (Go 1.22+). `for i := range xs { go
  func() { use(i) }() }` captures a distinct `i` each time. The old
  `i := i` shadow copy before a closure is now dead weight — do not add it, and
  delete it when touching surrounding code.
- **`range` accepts an integer**: `for i := range 3`. No `for i := 0; i < 3; i++`.
- **`sync.WaitGroup.Go(f)`** (Go 1.25+) replaces `wg.Add(1); go func() { defer
  wg.Done(); … }()`. Caveat from its own docs: `f` must not panic.
- **`any`, not `interface{}`.** **`min`/`max`** are builtins. Reach for `slices`
  and `maps` before writing a loop.
- **Errors wrap, never concatenate.** `fmt.Errorf("reading %s: %w", name, err)`;
  inspect with `errors.Is` / `errors.As`, never by comparing strings.
  `errors.Join` for several. Message style is lowercase with no trailing
  punctuation, because they get embedded in other messages — `staticcheck`
  ST1005 enforces it.
- **Context is the first parameter and never a struct field.** In tests use
  `t.Context()`, which is cancelled just before `t.Cleanup` functions run.
- **Accept interfaces, return concrete types**, and declare the interface in the
  package that *consumes* it. An interface defined next to its only
  implementation is usually a premature one.
- **Zero values are expected to work.** `sync.Mutex`, `bytes.Buffer` and
  `strings.Builder` need no constructor; design new types the same way so
  `var x T` is usable.
- **Never copy a struct containing a `sync.Mutex`** — including by value receiver
  or by returning it. `go vet`'s `copylocks` catches this and runs in `make dev`.
- Tests are table-driven; use `t.Helper()` in assertion helpers and `t.Cleanup`
  rather than `defer` for teardown that must survive a `t.Fatal`.

## Concurrency and the memory model

**Authoritative: <https://go.dev/ref/mem>. Do not reason about this from
intuition — read it.** The short version:

A data race is undefined behaviour, not a rare wrong answer. The compiler is
entitled to assume races do not happen, so "benign race" is not a category that
exists; an unsynchronised read of even a single word is a race.

Happens-before edges you can actually rely on:

- A send on a channel happens before the corresponding receive **completes**.
- A receive from an *unbuffered* channel happens before the send completes —
  the direction people get backwards.
- Closing a channel happens before a receive that returns zero because it closed.
- For a `sync.Mutex`, `Unlock` call *n* happens before any later `Lock` returns.
- `sync.Once.Do(f)`: `f` completes before any `Do` returns.
- Creating a goroutine happens before the goroutine runs.
- **Goroutine exit synchronises with nothing.** There is no edge on the way out;
  a channel or a `WaitGroup` has to provide it. (`errgroup` also works but lives
  in `golang.org/x/sync`, which is not vendored — `go get` it and run `make deps`
  before reaching for it.)

`sync/atomic` operations behave as though executed in one sequentially
consistent order. Prefer the typed forms (`atomic.Int64`, `atomic.Pointer[T]`)
over the loose functions — they make the atomic field impossible to read
non-atomically by accident.

Prefer handing off ownership over sharing memory. When a mutex is unavoidable,
put it immediately above the fields it guards and say in a comment which fields
those are; a mutex whose scope is not written down drifts.

`make race` is the only evidence that holds, and it is evidence rather than
proof: the detector instruments actual execution, so it sees the races your
tests happen to run and no others. A green `make race` over tests that never
start two goroutines at once says nothing at all. So a concurrency change is not
done until some test drives the goroutines against each other — that test is the
verification command for the task.

## References

Prefer these over recalling Go trivia; all are current for 1.27.

| | |
| --- | --- |
| [Memory model](https://go.dev/ref/mem) | the only authority on synchronisation |
| [Race detector](https://go.dev/doc/articles/race_detector) | what `make race` can and cannot see |
| [Effective Go](https://go.dev/doc/effective_go) | idiom, with reasons |
| [Code review comments](https://go.dev/wiki/CodeReviewComments) | the conventions reviewers actually cite |
| [Module layout](https://go.dev/doc/modules/layout) | why there is no `pkg/` |
| [Doc comments](https://go.dev/doc/comment) | the format `go doc` and `gopls` expect |
| [staticcheck checks](https://staticcheck.dev/docs/checks) | look up an `SA`/`ST` code before silencing it |
| [Spec](https://go.dev/ref/spec) | for questions about semantics, not style |
| [Google Go style](https://google.github.io/styleguide/go/) | useful on naming and API shape; not binding here |

## Workflow

Design before code, and write it down:

1. `docs/design/<feature>.md` — the problem, the chosen approach, the rejected
   approaches **and why**, the invariants. The "why not" section is what stops
   the next session relitigating a settled decision.
2. `docs/plans/<feature>.md` — checkboxes, each carrying the command that proves
   it is done. A task without a verification command is still design work; push
   it back a stage rather than guessing.
3. Work one task per session. Commit at every green state — cheap rollback is
   what makes delegation safe.

See `docs/design/_TEMPLATE.md` and `docs/plans/_TEMPLATE.md` for worked examples
of both.

## Hooks

`.claude/settings.json` wires both commands up:

- `PostToolUse` on `Edit|Write|MultiEdit` runs `make dev`, but only when the
  edited path ends in `.go` — editing this file should not run the test suite.
- `Stop` runs `make check` with `asyncRewake`, so the turn ends immediately and
  the session is only re-woken if the hermetic gate goes red. A blocking variant
  would stall every turn for as long as `nix flake check` takes.

Both commands end in `|| exit 2`. That is load-bearing: a hook only blocks or
reports back on **exit code 2**, so a plain non-zero exit from `make` would fail
silently and let a red tree through.

If you want the gate to block instead of re-wake, drop `"asyncRewake": true`.
Either way `jq` and `make` come from the dev shell, so hooks only work in a
session started inside it.
