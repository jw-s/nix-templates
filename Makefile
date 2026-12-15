.PHONY: check test arch lint

# The gate. Every part always runs, even if an earlier one fails -- a fix to
# one must not hide a break in another. See docs/design/0001-dogfood-the-harness.md
# INV-5. `check` lists the suites itself rather than depending on `test`: a
# prerequisite chain stops at the first failure, which is exactly what INV-5
# rules out -- so a suite added to `test` must be added here too. No Nix, no network, no tool beyond sh/git/mktemp: this repo's own
# README explains why a `nix flake check` output is deliberately absent here,
# and that reasoning applies just as much to a gate that runs on every edit.
check:
	@fail=0; \
	sh test/redgreen/run-fixtures.sh || fail=1; \
	sh test/check/run-fixtures.sh || fail=1; \
	sh test/template-check/run-fixtures.sh || fail=1; \
	sh test/tick/run-fixtures.sh || fail=1; \
	sh test/ralph/run-fixtures.sh || fail=1; \
	sh scripts/arch-check.sh || fail=1; \
	exit $$fail

# Just the fixture suites, for when you only want to know if the scripts
# still behave -- skips the (fast) architecture check.
test:
	@fail=0; \
	sh test/redgreen/run-fixtures.sh || fail=1; \
	sh test/check/run-fixtures.sh || fail=1; \
	sh test/template-check/run-fixtures.sh || fail=1; \
	sh test/tick/run-fixtures.sh || fail=1; \
	sh test/ralph/run-fixtures.sh || fail=1; \
	exit $$fail

# Does docs/design/ARCHITECTURE.md still describe the real tree?
arch:
	sh scripts/arch-check.sh

# Best-effort, not part of `check`: shellcheck isn't pinned or vendored
# anywhere in this repo (the whole point of the root flake having no inputs),
# so it may simply not be installed. A gate that depends on a tool that might
# not exist is not hermetic, so this stays a separate, optional target --
# the same reasoning templates/go applies to `make vuln`.
lint:
	@command -v shellcheck >/dev/null 2>&1 || { echo "shellcheck not installed -- skipping (not part of make check)"; exit 0; }
	shellcheck templates/go/scripts/*.sh test/redgreen/run-fixtures.sh test/redgreen/stubs/*.sh test/check/run-fixtures.sh scripts/arch-check.sh
