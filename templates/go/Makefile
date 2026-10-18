# Every check lives behind a target here. If a check only exists in CI or in
# someone's shell history, it drifts and agents cannot run it.
#
#   make dev    — seconds, no Nix. Wired to the PostToolUse hook.
#   make check  — nix flake check. The source of truth: Stop hook, CI, pre-commit.

.DEFAULT_GOAL := help
.PHONY: help dev check fmt test build run deps update clean

APP      := APPNAME
GO       ?= go
PKG      ?= ./...
ARGS     ?=
GO_FILES := $(shell find . -name '*.go' -not -path './vendor/*' -not -path './.gopath/*')

help: ## List targets
	@grep -hE '^[a-z][a-z-]*:.*?## ' $(MAKEFILE_LIST) \
		| sort \
		| awk 'BEGIN { FS = ":.*?## " } { printf "  \033[36m%-6s\033[0m %s\n", $$1, $$2 }'

dev: ## Fast feedback: gofmt, vet, tests
	@unformatted="$$(gofmt -l $(GO_FILES))"; \
	if [ -n "$$unformatted" ]; then \
		echo "gofmt needed (run 'make fmt'):"; \
		echo "$$unformatted"; \
		exit 1; \
	fi
	$(GO) vet ./...
	$(GO) test ./...

race: ## Run tests under the race detector (needs cgo; gcc is in the dev shell)
	$(GO) test -race $(PKG) $(ARGS)

check: ## Hermetic gate: build, lint, fmt, race and tests under Nix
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
	nix flake check

fmt: ## Rewrite Go and Nix files in place
	gofmt -w $(GO_FILES)
	nixfmt ./*.nix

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

clean: ## Remove build output
	rm -rf bin result
