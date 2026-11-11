# APPNAME

Go + Nix. Module path `MODULE_PATH`, one binary at `cmd/APPNAME`.

## The golden path

Each command stops where the next begins.

| | | |
| --- | --- | --- |
| `/architecture <idea>` | writes `docs/design/ARCHITECTURE.md` — purpose, context, quality goals, cross-cutting concepts | **rarely**: at project start, or when a decision changes the system's shape |
| `/design <what>` | writes `docs/design/NNNN-*.md` — the decision, and the rejected alternatives | before any non-trivial change |
| `/plan NNNN` | writes `docs/plans/NNNN-*.md` — waves of tasks, each citing the invariant it `discharges:` and how that is verified | once the design is agreed |
| `/build NNNN` | executes the plan wave by wave, parallel within a wave | once the plan is agreed |
| `/harden` | mutation testing, concurrency proof, API review, invariant audit | once `make check` is green |

The split is the point. A design implemented in the same breath never got
reviewed; a task that cannot name the invariant it discharges is still design
work; and a green gate says the code works, not that the tests are any good.

`/architecture` is the odd one out: run it once, then leave it alone. Per-record
amendments arrive through the plan's last wave, not by re-running it — an
overview rewritten every feature is one nobody trusts. `docs/design/README.md`
explains the division of labour between the overview, the records, this file,
and the compiler.

Small changes do not need all four. A one-line fix needs none of them — but if
you find yourself wanting to skip `/design` on something that is *not* small,
that is the signal to write the record, not to skip it.

## Commands

| Command | What it does | When |
| --- | --- | --- |
| `make dev` | `gofmt -l`, `go vet`, `go test -shuffle=on ./...` | after a batch of edits; seconds |
| `make quick PKG=./x` | same, but tests one package and builds the tree | wired to the `PostToolUse` hook |
| `make check` | `nix flake check` — build, lint, fmt, race, modernize, arch, hermetically | before claiming done |
| `make arch` | does `ARCHITECTURE.md` still describe the real tree? | after adding or removing a package |
| `make redgreen PKG=./internal/x ARGS='-run TestName'` | would this test have failed before the change? | before the task's own command, for every `Test` criterion |
| `make test PKG=./internal/x ARGS='-run TestName'` | one package or one test | while iterating |
| `make race` | `go test -race -shuffle=on` | after touching anything concurrent |
| `make deps` | `go mod tidy && go mod vendor`, then stages them | after **any** dependency change |
| `make update` | `nix flake update` | only when deliberately moving pins |
| `make rebase ARGS='--dry-run'` | three-way merge the template's later changes in | occasionally, on a clean tree |
| `make run ARGS='-version'` | run from source | manual check |

`make check` is the gate. `make dev` is a fast approximation of it, not a
substitute — it skips `golangci-lint`, the race detector and the Nix build.

### Quality commands

These are deliberately **not** in `make check`: `mutate` takes minutes and
`vuln` needs network, which a Nix sandbox does not have. They answer questions
the gate cannot, and `/harden` is what runs them as a set.

| Command | What it answers |
| --- | --- |
| `make mutate` | do the tests assert anything? Changes the code and checks whether any test notices. Diff-scoped; `make mutate-all` for the tree. |
| `make stress PKG=./x ARGS='-run TestFoo'` | is this test flaky? 200 parallel runs under `-race`. |
| `make modernize` | applies the Go-idiom rewrites the gate fails on. |
| `make vuln` | are the dependencies vulnerable? |
| `make deadcode` | advisory: unreachable functions. Flags anything not yet wired to `main`, so expect noise mid-feature. |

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
- **`gotools` is rebuilt against the pinned Go on purpose.** nixpkgs builds it
  against the *default* Go, which lags. A 1.26-built `modernize` cannot parse a
  1.27 tree: it prints "package requires newer Go version", analyses nothing,
  and still **exits 0** — a check that is silently always green. The
  `pkgs.gotools.override` in `flake.nix` is what makes it mean anything, so do
  not "simplify" it back to `pkgs.gotools`.
- **`flake.lock` moves only via `make update`.** Never edit it by hand.
- **`.template.json` is provenance, not configuration.** It records the
  template revision this project was stamped from, and `make rebase` is the
  only thing that should move it: the recorded revision is the common ancestor
  for the three-way merge, so editing it by hand either re-applies changes that
  are already here or skips ones that are not. `nix run .#rebase -- --dry-run`
  classifies every file and writes nothing; the real run leaves ordinary
  unstaged changes, with `git merge-file` conflict markers where the template
  and this project changed the same lines. `flake.lock`, `go.sum` and `vendor/`
  are never merged — they are generated, so `make update` and `make deps`
  regenerate them instead.
- **Version stamping goes through `internal/version`.** `ldflags` in `flake.nix`
  sets it; a binary reporting `dev` did not come from `nix build`.
- Generated or ignored, never commit: `result`, `bin/`, `.direnv/`, `.gopath/`,
  `.gocache/`. The last two exist because the Nix store is read-only and Go
  needs a writable `GOPATH`/`GOCACHE`.

## Go idiom this module assumes

Not a style guide — `gofmt`, `go vet` and `golangci-lint` already enforce style,
and arguing with them is wasted work. `go.mod` declares **go 1.27**, so all of
it is available.

**Most of the "write modern Go" rules are now enforced, not advised.** The
`modernize` check in `make check` fails on the dead `i := i` shadow copy
(loop variables have been per-iteration since 1.22), on `for i := 0; i < 3;
i++` where `for i := range 3` works, on `interface{}` instead of `any`, on
hand-rolled `min`/`max`, and on loops that `slices` or `maps` already cover.
`make modernize` applies all of them. Do not spend attention remembering this
list — write it however, and let the tool rewrite it.

What is left is the part no tool checks:

- **`sync.WaitGroup.Go(f)`** (Go 1.25+) replaces `wg.Add(1); go func() { defer
  wg.Done(); … }()`. Caveat from its own docs: `f` must not panic.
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

And a contention test that has passed once has told you little, because
whether the interleaving that breaks happens is a matter of scheduling luck.
`make stress PKG=./x ARGS='-run TestFoo'` runs it 200 times in parallel under
the detector; that is the evidence. The `race-prover` agent exists to do this
properly — `/harden` dispatches it whenever a diff touches concurrency.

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
| [gomutants](https://github.com/gomutants/gomutants) | what `make mutate` is, and what each mutant status means |

## Workflow

Design before code, and write it down. `/architecture`, `/design` and `/plan`
produce these; the formats and the division between them are documented in
`docs/design/README.md`.

0. **`docs/design/ARCHITECTURE.md`** — the single entry point: what the system
   is for, what it talks to, the quality goals that override convenience, and
   how concerns cut across packages. It holds what the code *cannot* say, and
   deliberately not a package list or a dependency graph — `go list ./...` and
   the compiler hold those accurately, and a prose copy goes stale. `make arch`
   fails the gate when it stops matching the tree, which is the only reason it
   can be trusted as an entry point.
1. **`docs/design/NNNN-<slug>.md`** — the problem, the chosen approach, the
   rejected approaches **and why**, the invariants. The "why not" section is
   what stops the next session relitigating a settled decision. Numbered,
   indexed in `docs/design/README.md`, never deleted once accepted — a decision
   that turned out wrong gets superseded, not erased.

   Each invariant carries three things: an **ID** (`INV-n`, assigned once and
   never renumbered, because a plan task cites it), one **EARS pattern** with
   `SHALL` or `SHALL NOT` (`WHEN <trigger>`, `WHILE <state>`, `WHERE
   <feature>`, `IF <trigger> THEN`, or the plain `The <system> SHALL`), and one
   **verification method** in parentheses — `Test`, `Inspection`, `Analysis` or
   `Demonstration`. At least one per record is compositional: method `Test`,
   naming two or more of the record's other IDs on a single path, because
   per-feature criteria only ever check features in isolation.
2. **`docs/plans/NNNN-<slug>.md`** — tasks grouped into **waves**, each task
   carrying the files it `owns:`, a `discharges: INV-n (Method)` field, and the
   verification line that settles it. A command says *how* someone checked and
   never *what* the check had to establish, which is why the two travel
   together: a task that cannot name the invariant it discharges is still
   design work, and so is one whose verification is "review by eye". Push it
   back a stage rather than guessing.

   A `Test`-method task proves its test could have failed before trusting it
   green: `make redgreen PKG=./internal/x ARGS='-run TestName'` reverse-applies
   the task's code and requires a red against the pre-change tree — a green
   command is evidence the command passed, not evidence the invariant holds.

   A ticked box carries evidence, not just a tick: `/build` appends an
   `### Evidence` line per task to the wave it just closed — the IDs
   discharged, the command(s), and the exit code(s) actually returned. A plan
   is a checklist before it is built and append-only history afterwards.
3. **Commit at every green state.** Cheap rollback is what makes delegation
   safe.

A wave is a parallelism claim: everything in it runs at once, each task in its
own worktree. Two tasks may share a wave only if they own disjoint files **and**
disjoint declarations — two tasks adding fields to the same struct conflict at
merge even from separate worktrees, which is the most expensive place to find
out. When in doubt, sequence it.

`docs/design/0000-*.md` and `docs/plans/0000-*.md` are worked examples. Delete
them, and their index row, once you have real ones.

## Agents

`.claude/agents/` holds four single-purpose agents, each owning exactly one
signal. `/harden` dispatches them as a set; you can also call one directly.

| | owns | writes? |
| --- | --- | --- |
| `task-executor` | one plan task | yes, in its own worktree |
| `test-strengthener` | `make mutate` survivors | tests only |
| `race-prover` | `make stress`, `-race` | tests only |
| `api-reviewer` | `go doc`, judgement | no |
| `invariant-auditor` | the design record | no |

The split is deliberate: each is anchored to a command that returns a verdict
rather than an opinion, because tool-grounded critique is substantially more
reliable than an agent reviewing its own work. There is no idiom or formatting
agent, because `make check` and `make modernize` already do that
deterministically.

## Hooks

`.claude/settings.json` wires the gate up so a session cannot end over a red
tree:

- **`PostToolUse`** on `Edit|Write|MultiEdit` runs `make quick PKG=<edited
  package>`, and only when the edited path ends in `.go` — editing this file
  should not run the test suite. It tests the edited package but builds the
  whole tree, because an edit in one package that stops another compiling is
  the failure this catches and scoped tests would miss.
- **`SubagentStop`** runs `make dev`, so a parallel task agent cannot return a
  red tree to the orchestrator. It skips when no `.go` file differs from `HEAD`.
- **`Stop`** runs `make check` with `asyncRewake`, so the turn ends immediately
  and the session is only re-woken if the hermetic gate goes red. It skips
  entirely when nothing Go- or Nix-shaped changed, so a markdown-only turn does
  not pay for a full `nix flake check`.

All three end in `|| exit 2`. That is load-bearing: a hook only blocks or
reports back on **exit code 2**, so a plain non-zero exit from `make` would fail
silently and let a red tree through.

**Both `Stop` and `SubagentStop` check `stop_hook_active` first and exit 0 if
it is already `true`.** Claude Code re-invokes a blocking Stop/SubagentStop
hook every time the model tries to end the turn, up to a hard cap (8 by
default, `CLAUDE_CODE_STOP_HOOK_BLOCK_CAP`) before giving up anyway — without
the check, a `make check` that cannot be fixed re-runs `nix flake check` from
scratch up to 8 times, which is tens of minutes for one stuck turn.
`stop_hook_active` is true exactly when this invocation is itself the result
of a previous block, so checking it caps the hook at one real attempt: it
either fixes the tree or it doesn't, and either way the second pass does not
re-run the gate.

**`Stop` only lets the retry happen when nobody is driving the session.** It
reads `permission_mode` from the hook's stdin JSON and `$CLAUDE_CODE_ENTRYPOINT`
from the environment: `auto` or `bypassPermissions` mode, or an entrypoint of
`local-agent` (the background agent daemon — `--bg`, `claude agents`,
cron/scheduled wakeups) or `remote_trigger`, means there is no human present
to react to a failure — so that's exactly when the self-correction rewake is
worth it, and the `stop_hook_active` check above still bounds it to one
attempt. An interactive, human-driven `default`/`plan`/`acceptEdits` session
gets no automatic retry at all: the first failure is reported and the hook
exits 0 immediately. The human is already watching, so looping on their
behalf would just be a retry they didn't ask for in the middle of a session
they're actively driving — better to surface the red `make check` once and
let them decide, rather than have Claude silently try again without being
asked.

If you want the gate to block instead of re-wake, drop `"asyncRewake": true`.
Either way `jq` and `make` come from the dev shell, so hooks only work in a
session started inside it.
