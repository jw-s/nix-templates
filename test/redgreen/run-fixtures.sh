#!/bin/sh
# Fixture run for templates/go/scripts/redgreen.sh.
#
# Lives at the nix-templates repo root, not inside templates/go/: this tests
# the template's own script for whoever maintains this repo, and `nix flake
# init -t` copies templates/go/ verbatim, so anything under there ships into
# every stamped project. A fixture suite for a tool a stamped project will
# never modify does not belong riding along.
#
# Usage, from the repo root: sh test/redgreen/run-fixtures.sh
#
# `redgreen` is the only script here that *writes* to the working tree, which
# makes it the one most worth testing on its own rather than trusting by eye.
# So most of these cases are trees it must refuse or verdicts it must call
# wrong-way, and every case that lets it reach the reverse-apply also asserts
# the tree came back.
#
# Two problems to get around:
#
#   - There is no `go` here and templates/go/ is an unstamped template that
#     does not evaluate, so a fixture cannot run `go test`. REDGREEN_TEST_CMD
#     substitutes a stub from ./stubs/ that exits 0 or 1 on demand.
#   - `redgreen` manipulates `git diff HEAD` and reverse-applies patches, so it
#     needs a real repository. Each fixture is a throwaway one built under
#     `mktemp -d`. `git init` inside a test needs -c init.defaultBranch and
#     local user.name/user.email, or it inherits the developer's config and
#     sometimes fails outright.
#
# "Byte-identical" is measured as a manifest — path, mode and a digest for
# every tracked and untracked file, sorted, plus the output of `git diff HEAD`
# itself. Not `git status --porcelain`, which would miss a file whose content
# was restored with a different mode, and not `git diff` alone, which would
# miss an untracked file the script created and failed to clean up.

set -u

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
script="$here/../../templates/go/scripts/redgreen.sh"
stubs="$here/stubs"

if [ ! -f "$script" ]; then
  printf 'cannot find %s\n' "$script" >&2
  exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

failed=0
rejections=0
ran=0

# A digest per file. sha256sum is GNU, shasum is macOS; cksum is the POSIX
# fallback and is weaker, but this is a fixture detecting an unrestored file,
# not a security boundary.
if command -v sha256sum >/dev/null 2>&1; then
  digest() { sha256sum "$1" | cut -d' ' -f1; }
elif command -v shasum >/dev/null 2>&1; then
  digest() { shasum -a 256 "$1" | cut -d' ' -f1; }
else
  digest() { cksum "$1" | cut -d' ' -f1; }
fi

manifest() {
  (
    cd "$1" || exit 1
    git ls-files --cached --others --exclude-standard | sort -u |
      while IFS= read -r f; do
        if [ -f "$f" ]; then
          printf '%s\t%s\t%s\n' "$f" "$(ls -ld "$f" | cut -d' ' -f1)" "$(digest "$f")"
        else
          printf '%s\tABSENT\tABSENT\n' "$f"
        fi
      done
    printf -- '--- git diff HEAD ---\n'
    git diff HEAD
  )
}

# A repository holding the commonest shape of task: a package with one existing
# function and its test, plus an uncommitted change that adds a second function
# in the non-test file and a second test in the _test.go file.
mkrepo() {
  d=$1
  mkdir -p "$d/x"
  git -c init.defaultBranch=main init -q "$d"
  git -C "$d" config user.name "redgreen fixtures"
  git -C "$d" config user.email "fixtures@example.invalid"
  git -C "$d" config commit.gpgsign false

  cat >"$d/x/thing.go" <<'EOF'
package x

func Existing() string { return "old" }
EOF
  cat >"$d/x/thing_test.go" <<'EOF'
package x

import "testing"

func TestExisting(t *testing.T) {
	if Existing() != "old" {
		t.Fatal("Existing")
	}
}
EOF
  git -C "$d" add -A
  git -C "$d" commit -qm initial

  cat >>"$d/x/thing.go" <<'EOF'

func Added() string { return "new" }
EOF
  cat >>"$d/x/thing_test.go" <<'EOF'

func TestAdded(t *testing.T) {
	if Added() != "new" {
		t.Fatal("Added")
	}
}
EOF
}

# expect <label> <dir> <stub> <wanted exit> <needle> — runs redgreen in the
# fixture repo and asserts the exit code, that the output says the thing a
# reader needs, and that the tree is byte-identical afterwards.
expect() {
  label=$1
  d=$2
  stub=$3
  want=$4
  needle=$5

  ran=$((ran + 1))
  [ "$want" -eq 0 ] || rejections=$((rejections + 1))

  before=$(manifest "$d")
  out=$(cd "$d" && REDGREEN_TEST_CMD="$stub" sh "$script" --pkg ./x --args '-run TestAdded' 2>&1)
  got=$?
  after=$(manifest "$d")

  if [ "$got" -ne "$want" ]; then
    printf 'FAIL %s: expected exit %s, got %s\n%s\n' "$label" "$want" "$got" "$out" >&2
    failed=$((failed + 1))
    return
  fi
  if [ -n "$needle" ]; then
    case $out in
    *"$needle"*) ;;
    *)
      printf 'FAIL %s: exit %s was right but the output never said "%s"\n%s\n' \
        "$label" "$got" "$needle" "$out" >&2
      failed=$((failed + 1))
      return
      ;;
    esac
  fi
  if [ "$before" != "$after" ]; then
    printf 'FAIL %s: the working tree did not come back. Manifest diff:\n' "$label" >&2
    printf '%s\n' "$before" >"$tmp/before.manifest"
    printf '%s\n' "$after" >"$tmp/after.manifest"
    diff "$tmp/before.manifest" "$tmp/after.manifest" >&2
    failed=$((failed + 1))
    return
  fi
  printf 'ok   %s\n' "$label"
}

# --- the three refusals, each before anything is touched ---------------------

d="$tmp/untracked"
mkrepo "$d"
printf 'package x\n' >"$d/x/stray.go"
expect "refuses while an untracked file exists" "$d" "$stubs/green.sh" 2 \
  "untracked files exist"

# Every changed file is a _test.go, so there is nothing to reverse-apply and a
# red would be a red against the post-change tree.
d="$tmp/tests-only"
mkrepo "$d"
git -C "$d" checkout -q -- x/thing.go
expect "refuses when the non-test half of the diff is empty" "$d" "$stubs/green.sh" 2 \
  "non-test half of the diff is empty"

# Code and its test in one file, read mechanically: reverse-applying would
# remove the test along with the code.
d="$tmp/same-file"
mkrepo "$d"
git -C "$d" checkout -q -- x/thing_test.go
cat >>"$d/x/thing.go" <<'EOF'

func TestAddedInline(t *testing.T) {
	if Added() != "new" {
		t.Fatal("Added")
	}
}
EOF
expect "refuses when a changed non-test file declares func Test" "$d" "$stubs/green.sh" 2 \
  "code and its test in the same file"

# The same class of refusal: no diff at all.
d="$tmp/clean"
mkrepo "$d"
git -C "$d" checkout -q -- x/thing.go x/thing_test.go
expect "refuses on a clean tree" "$d" "$stubs/green.sh" 2 \
  "is empty"

# --- a test that passes against the pre-change tree is not evidence --------

d="$tmp/green"
mkrepo "$d"
expect "fails when the test passes against the pre-change tree" "$d" "$stubs/green.sh" 1 \
  "GREEN against the pre-change tree"

# --- the two reds, reported under different names ---------------------------

d="$tmp/red-assertion"
mkrepo "$d"
expect "accepts red (assertion) and names it" "$d" "$stubs/red-assertion.sh" 0 \
  "red (assertion)"

d="$tmp/red-build"
mkrepo "$d"
expect "accepts red (build) and says it is weaker" "$d" "$stubs/red-build.sh" 0 \
  "weaker evidence than red (assertion)"

# A non-zero exit that is neither is a broken invocation, not a verdict.
d="$tmp/unclassifiable"
mkrepo "$d"
expect "refuses to count an unclassifiable non-zero exit as red" "$d" "$stubs/unclassifiable.sh" 1 \
  "neither a '--- FAIL' nor a"

# --- the command it ran is echoed, so a substituted one is visible ---------

d="$tmp/echoes"
mkrepo "$d"
expect "echoes the test command it actually ran" "$d" "$stubs/red-assertion.sh" 0 \
  "stubs/red-assertion.sh ./x -run TestAdded"

# --- restoration on interrupt ------------------------------------------------
#
# Every case above asserts the manifest on a normal exit, success and failure
# alike. This is the harder one: a SIGINT arriving while the non-test half is
# reverse-applied. The stub sends it to its own parent, which is the sh running
# redgreen.sh.
#
# If this case ever becomes unreliable across shells — signal delivery through
# $PPID is the kind of thing that works on three and not the fourth — a weaker
# fallback would be to assert the trap is *installed* and test TERM instead.
# That is strictly weaker, because it checks the wiring and not the outcome.
# It is NOT what is happening here: this case runs the script, interrupts it
# for real, and asserts the manifest afterwards.
d="$tmp/interrupt"
mkrepo "$d"
expect "restores the tree when interrupted mid-run" "$d" "$stubs/interrupt.sh" 130 \
  ""

# The trap's wiring is asserted as well as its outcome, because the outcome
# test can only ever interrupt at one instant and the trap has to cover four
# signals.
ran=$((ran + 1))
if grep -q "trap 'restore; exit 130' INT HUP TERM" "$script" && grep -q 'trap cleanup EXIT' "$script"; then
  printf 'ok   %s\n' "installs a restoring trap on EXIT INT HUP TERM"
else
  printf 'FAIL %s\n' "redgreen.sh does not install 'trap restore; exit 130' on INT HUP TERM plus a bare EXIT" >&2
  failed=$((failed + 1))
fi

# -----------------------------------------------------------------------------

if [ "$failed" -ne 0 ]; then
  printf '\n%s of %s fixtures failed\n' "$failed" "$ran" >&2
  exit 1
fi

printf '\n%s fixtures pass, %s of them trees or verdicts redgreen must reject\n' \
  "$ran" "$rejections"
