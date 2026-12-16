# Every check lives behind a target here. If a check only exists in CI or in
# someone's shell history, it drifts and agents cannot run it.
#
#   make dev    — seconds, no Nix. Wired to the PostToolUse hook.
#   make check  — nix flake check + openspec validate. The source of truth: Stop hook, CI, pre-commit.

.DEFAULT_GOAL := help
.PHONY: help dev quick check arch redgreen fmt test build run deps update rebase clean race modernize mutate mutate-all vuln deadcode stress

APP      := APPNAME
GO       ?= go
PKG      ?= ./...
ARGS     ?=
OPENSPEC ?= openspec
# Base ref for the change-scoped quality targets (mutate). Detected rather
# than hardcoded to "main", because getting it wrong is not a clean failure:
# gomutants diffs against the merge base, so a ref that resolves to the wrong
# commit silently widens or empties the scope. Override when a branch forked
# from something else: make mutate SINCE=HEAD~1
SINCE    ?= $(shell git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null \
              || git for-each-ref --format='%(refname:short)' --count=1 \
                   refs/heads/main refs/heads/master refs/heads/mainline 2>/dev/null)
GO_FILES := $(shell find . -name '*.go' -not -path './vendor/*' -not -path './.gopath/*')

help: ## List targets
	@grep -hE '^[a-z][a-z-]*:.*?## ' $(MAKEFILE_LIST) \
		| sort \
		| awk 'BEGIN { FS = ":.*?## " } { printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2 }'

dev: ## Fast feedback: gofmt, vet, tests
	@unformatted="$$(gofmt -l $(GO_FILES))"; \
	if [ -n "$$unformatted" ]; then \
		echo "gofmt needed (run 'make fmt'):"; \
		echo "$$unformatted"; \
		exit 1; \
	fi
	$(GO) vet ./...
	$(GO) test -shuffle=on ./...

quick: ## Per-edit feedback for one package. Wired to the PostToolUse hook.
	@# `make dev` runs the whole suite, which is right for a human loop and
	@# wrong for a per-keystroke hook: it grows with the repo until every edit
	@# costs the full suite. This scopes the *tests* to the edited package but
	@# keeps a whole-tree `go build`, because the thing scoped tests miss is
	@# exactly the thing agents break most — an edit in one package that stops
	@# another compiling. Build is near-free when cached; tests are not.
	@test -n "$(PKG)" || { echo "make quick needs PKG=./some/package" >&2; exit 1; }
	@unformatted="$$(gofmt -l $(GO_FILES))"; \
	if [ -n "$$unformatted" ]; then \
		echo "gofmt needed (run 'make fmt'):"; \
		echo "$$unformatted"; \
		exit 1; \
	fi
	$(GO) build ./...
	$(GO) vet $(PKG)
	$(GO) test -shuffle=on $(PKG)

race: ## Run tests under the race detector (needs cgo; gcc is in the dev shell)
	$(GO) test -race -shuffle=on $(PKG) $(ARGS)

check: ## Gate: nix flake check (build, lint, fmt, race, tests) + openspec validate --all --strict
	@# The gate builds from the git tree, so an untracked file is not stale in
	@# the build — it is absent. Untracked vendor/ fails as "inconsistent
	@# vendoring"; an untracked _test.go is worse, because the gate then passes
	@# without ever compiling it. Refuse in a second rather than report a
	@# result the tree does not support.
	@if git rev-parse --git-dir >/dev/null 2>&1; then \
		untracked="$$(git ls-files --others --exclude-standard --directory)"; \
		if [ -n "$$untracked" ]; then \
			echo "untracked files — 'nix flake check' builds from the git tree and cannot see these:" >&2; \
			echo "$$untracked" | sed 's/^/  /' >&2; \
			echo "stage them ('git add -N <path>' is enough, no commit needed) or .gitignore them" >&2; \
			exit 1; \
		fi; \
	fi
	@# Both halves always run, even if the first fails: a fix to one must not
	@# hide a break in the other. Hence one shell with fail=0 ... exit $$fail,
	@# not two recipe lines and not `check: a b` -- either of those stops at
	@# the first failure. The untracked guard above stays a precondition for
	@# both. openspec comes from the dev shell's PATH, like everything else; a
	@# missing one is a red half with a hint, not a bare exit 127.
	@fail=0; \
	echo "nix flake check"; \
	nix flake check || fail=1; \
	echo "openspec validate --all --strict"; \
	if command -v $(OPENSPEC) >/dev/null 2>&1; then \
		$(OPENSPEC) validate --all --strict || fail=1; \
	else \
		echo "$(OPENSPEC): not on PATH -- this half of the gate cannot run." >&2; \
		echo "  The dev shell provides it (pkgs.openspec). After a make rebase that added it," >&2; \
		echo "  re-enter the shell (direnv reload, or exit and nix develop); if the shell then" >&2; \
		echo "  fails to evaluate, your flake.lock predates openspec: run make update." >&2; \
		fail=1; \
	fi; \
	exit $$fail

fmt: ## Rewrite Go and Nix files in place
	gofmt -w $(GO_FILES)
	nixfmt ./*.nix

arch: ## Check docs/design/ARCHITECTURE.md still describes the real tree
	@sh scripts/arch-check.sh && echo "architecture overview matches the tree"

redgreen: ## Prove the test could have failed. make redgreen PKG=./internal/x ARGS='-run TestName'
	@# Not in `make check` — it writes to the working tree, which a hermetic
	@# check must never do. Dev-shell-and-task-executor only: a green
	@# verification command is evidence it passed, not evidence the invariant
	@# holds, so task-executor runs this first and reports both exit codes.
	@#
	@# REDGREEN_TEST_CMD is deliberately NOT passed through: it exists so the
	@# script's own fixtures can substitute a stub, and `make redgreen
	@# REDGREEN_TEST_CMD=false` would report a red that never happened. An
	@# agent can still set it in the environment, which is why the script
	@# echoes the command it ran into its output and from there into the
	@# evidence line. This raises the cost of a false claim rather than making
	@# one impossible.
	@if [ "$(PKG)" = "./..." ]; then \
		echo "make redgreen: PKG is the default ./... — name the package the task owns, or the red you get may belong to some other package" >&2; \
	fi
	@sh scripts/redgreen.sh --pkg '$(PKG)' --args '$(ARGS)'

# ---------------------------------------------------------------------------
# Quality targets. None of these are in `make check`: mutate takes minutes and
# vuln needs network, which a Nix sandbox does not have. They are the signals
# the quality agents own — run after the gate is green, not instead of it.
# ---------------------------------------------------------------------------

modernize: ## Apply the Go-idiom rewrites `make check` gates on
	modernize -fix ./...

mutate: ## Mutation test the diff vs SINCE. Surviving mutants = tests that assert nothing.
	@# Scoped to changed lines by default: a full-tree run is minutes, a
	@# changed-lines run is seconds and is the one that answers "are the tests
	@# I just wrote any good?". New files are invisible to git diff until
	@# staged, so stage before trusting the count — same rule as `make check`.
	@# Use `make mutate-all` for the whole tree; expect a low mutant coverage
	@# number there, because main() is deliberately untestable.
	@if [ -z "$(SINCE)" ]; then \
		echo "could not detect a base branch; pass one: make mutate SINCE=HEAD~1" >&2; \
		exit 1; \
	fi
	gomutants --changed-since $(SINCE) --threshold-efficacy 100 $(PKG)

mutate-all: ## Mutation test the whole tree. Minutes, not seconds.
	gomutants $(PKG)

vuln: ## Check dependencies against the Go vulnerability database (needs network)
	govulncheck ./...

deadcode: ## Report unreachable functions. Advisory: flags anything not yet wired to main.
	@deadcode ./... || true

stress: ## Hammer one test to prove it is not flaky. make stress PKG=./internal/x ARGS='-run TestFoo'
	@# A concurrency test that passes once has told you nothing. This builds
	@# the test binary and runs it in parallel in a loop until it fails or
	@# hits -count. See CLAUDE.md on why a green `make race` can be worthless.
	$(GO) test -c -race -o /tmp/$(APP)-stress.test $(PKG)
	stress -count 200 /tmp/$(APP)-stress.test $(patsubst -run%,-test.run%,$(ARGS))

test: ## Run tests. make test PKG=./internal/version ARGS='-run TestVersionIsNeverEmpty'
	$(GO) test $(PKG) $(ARGS)

build: ## Quick unstamped build to bin/. Use `nix build` for a real artifact.
	$(GO) build -o bin/$(APP) ./cmd/$(APP)

run: ## Run from source. make run ARGS='-version'
	$(GO) run ./cmd/$(APP) $(ARGS)

deps: ## Re-tidy and re-vendor, and stage the result. Required after any dependency change.
	$(GO) mod tidy
	$(GO) mod vendor
	@# `nix flake check` builds from the git tree, so a freshly written vendor/
	@# or go.sum that git does not know about is simply absent from the build —
	@# which surfaces as "inconsistent vendoring", not as "missing file".
	@# Staging (not committing) is what makes the new tree visible. -A so that
	@# vendored packages dropped by `go mod tidy` are staged as deletions too;
	@# a stale tracked file under vendor/ breaks the build the same way.
	@if git rev-parse --git-dir >/dev/null 2>&1; then \
		for p in go.mod go.sum vendor; do \
			if [ -e "$$p" ] || git ls-files --error-unmatch -- "$$p" >/dev/null 2>&1; then \
				git add -A -- "$$p"; \
			fi; \
		done; \
		echo "staged dependency changes — 'nix flake check' only sees tracked files"; \
	fi

update: ## Update flake.lock. The only sanctioned way to move pins.
	nix flake update

rebase: ## Merge the template's later changes in. Start with ARGS='--dry-run'.
	@# Three-way merge against the template revision in .template.json. See
	@# scripts/rebase.sh. `nix run` reads the git tree, so an untracked
	@# scripts/rebase.sh is invisible to it — `git add -A` first, or run
	@# `bash scripts/rebase.sh` directly.
	nix run .#rebase -- $(ARGS)

clean: ## Remove build output
	rm -rf bin result .gomutants-cache.json mutation-report.json mutation-report.html
