#!/bin/sh
# Proves a test could have failed, by running it against the tree as it was
# before the change.
#
# Usage: sh scripts/redgreen.sh --pkg ./internal/x --args '-run TestName'
#
# A green verification command is evidence that the command passed. It is not
# evidence that the criterion holds: a test that already passed against the
# pre-change tree is indistinguishable, in the report, from one that caught
# something. The rule is old and unambiguous — if you did not watch the test
# fail, you do not know what it tests — and this is what watches.
#
# What it does, in order:
#
#   1. Refuses, before touching anything, in three cases (below).
#   2. Splits `git diff HEAD` into its `_test.go` and non-`_test.go` halves and
#      saves the non-test half as a patch.
#   3. Reverse-applies that patch, so the tests are the new ones and the code
#      is the old code.
#   4. Runs the test command and requires that it did NOT pass.
#   5. Re-applies the patch and checks the tree came back.
#
# Exit codes, because they mean different things:
#
#   0    the test was red against the pre-change tree — the verdict is printed
#   1    the test was green against it, or its failure could not be classified
#   2    refused: this check cannot be run on this tree, and nothing was moved
#   3    the tree did not come back. Loud on purpose; see INV-2 below.
#   130  interrupted. The tree was restored first.
#
# Three refusals, each because the alternative is a result the check cannot
# stand behind:
#
#   - **Any untracked file exists.** `git diff HEAD` cannot see untracked
#     files, so reverse-applying leaves them in place and the "pre-change tree"
#     the test runs against is a tree that never existed. This is the same rule
#     `make check` already enforces, for the same reason.
#   - **The non-test half of the diff is empty.** There is nothing to
#     reverse-apply, so the test would run against the post-change tree and a
#     red would mean nothing.
#   - **A changed non-`_test.go` file declares `func Test`.** Code and its test
#     in one file: reverse-applying removes the test along with the code, so
#     again a red proves nothing. This is the case the design record words as
#     "a task's `owns:` list puts code and its test in the same file" — read
#     mechanically here, because this script is handed PKG and ARGS and never
#     sees a plan.
#
# Two kinds of red, reported under different names, because requiring a
# `--- FAIL` line would fail on correct work. For the commonest task — a new
# function plus its new test — reverse-applying the non-test half deletes the
# function the test calls, so the package does not compile and no `--- FAIL` is
# ever printed:
#
#   red (assertion)  the test package built and printed `--- FAIL`. The test
#                    ran and its assertion is what failed.
#   red (build)      the test package would not compile without the change.
#                    Weaker evidence: it proves the test references the new
#                    code, not that it asserts on the behaviour. `make mutate`
#                    is the check for the rest.
#
# A non-zero exit that is neither is not a verdict — it is a broken toolchain,
# a missing package, a vet failure — and is reported as a failure of this
# check rather than quietly counted as red.
#
# Restoration is a `trap` over EXIT INT HUP TERM, and the tree is then compared
# against the `git diff HEAD` recorded before anything moved. A reverse-apply
# that does not restore is a destructive check, so the comparison is part of
# the script rather than left to the reader's eye.
#
# The test command comes from REDGREEN_TEST_CMD (default `${GO:-go} test`), so
# the fixtures in the nix-templates repo's test/redgreen/ can substitute a stub
# and get a determinate red or green without a Go toolchain. That is also a
# way to defeat the check — `REDGREEN_TEST_CMD=false` reports a red that never
# happened — so the script echoes the command it ran, where a reviewer reading
# the evidence line sees it, and the Makefile recipe does not pass the
# variable through. This raises the cost of a false claim; it does not make
# one impossible.

set -eu

pkg=""
args=""

usage() {
  printf 'usage: sh scripts/redgreen.sh --pkg ./internal/x [--args %s-run TestName%s]\n' "'" "'" >&2
}

while [ "$#" -gt 0 ]; do
  case $1 in
  --pkg)
    [ "$#" -ge 2 ] || { usage; exit 2; }
    pkg=$2
    shift 2
    ;;
  --pkg=*)
    pkg=${1#--pkg=}
    shift
    ;;
  --args)
    [ "$#" -ge 2 ] || { usage; exit 2; }
    args=$2
    shift 2
    ;;
  --args=*)
    args=${1#--args=}
    shift
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    printf 'redgreen: unknown argument %s\n' "'$1'" >&2
    usage
    exit 2
    ;;
  esac
done

if [ -z "$pkg" ]; then
  printf 'redgreen: --pkg is required — name the package whose test must have been red\n' >&2
  usage
  exit 2
fi

test_cmd=${REDGREEN_TEST_CMD:-${GO:-go} test}

refuse() {
  printf 'redgreen: refusing — %s\n' "$1" >&2
  printf 'redgreen: nothing was moved. Fix the tree, not this check.\n' >&2
  exit 2
}

git rev-parse --git-dir >/dev/null 2>&1 ||
  refuse "this is not a git repository, and the pre-change tree is 'git diff HEAD' reverse-applied"

# --- The three refusals, all before anything is touched ---------------------

untracked=$(git ls-files --others --exclude-standard)
if [ -n "$untracked" ]; then
  printf '%s\n' "$untracked" | sed 's/^/  /' >&2
  refuse "untracked files exist. 'git diff HEAD' cannot see them, so reverse-applying would leave them in place and the pre-change tree would be one that never existed. Stage them ('git add -N <path>' is enough) or .gitignore them"
fi

changed=$(git diff --name-only HEAD)
if [ -z "$changed" ]; then
  refuse "'git diff HEAD' is empty — there is no change to reverse-apply, so a red would say nothing about this task"
fi

nontest=""
for f in $changed; do
  case $f in
  *_test.go) ;;
  *) nontest="$nontest $f" ;;
  esac
done

if [ -z "$nontest" ]; then
  refuse "the non-test half of the diff is empty — every changed file is a _test.go, so reverse-applying changes nothing and the test would run against the post-change tree"
fi

for f in $nontest; do
  case $f in
  *.go) ;;
  *) continue ;;
  esac
  [ -f "$f" ] || continue
  if grep -q '^func Test' "$f"; then
    refuse "$f is not a _test.go file and declares 'func Test' — code and its test in the same file. Reverse-applying the non-test half would remove the test along with the code, so a red proves nothing. Move the test into a _test.go file beside it"
  fi
done

# --- Save, revert, run, restore ---------------------------------------------

work=$(mktemp -d)
patch="$work/nontest.patch"
before="$work/before.diff"

git diff HEAD >"$before"
# shellcheck disable=SC2086  # deliberate word splitting: $nontest is a path list
git diff HEAD -- $nontest >"$patch"

reverted=0

# Restoration is idempotent and runs from every exit path. It re-applies the
# patch it reverse-applied and nothing else: the index is never touched, so a
# staged change is still staged afterwards.
restore() {
  if [ "$reverted" -eq 1 ]; then
    if git apply --whitespace=nowarn "$patch"; then
      reverted=0
    else
      printf '\nredgreen: COULD NOT RESTORE THE WORKING TREE.\n' >&2
      printf 'redgreen: the non-test half of your change is in %s — re-apply it with:\n' "$patch" >&2
      printf '  git apply %s\n' "$patch" >&2
      printf 'redgreen: %s is deliberately NOT deleted while this is true.\n' "$work" >&2
      keep=1
    fi
  fi
}

keep=0
cleanup() {
  restore
  [ "$keep" -eq 1 ] || rm -rf "$work"
}

# INT HUP TERM restore and then exit 130, which fires the EXIT trap too; the
# second restore is a no-op because `reverted` is already back to 0. POSIX sh
# runs a trap once the current foreground command completes, so the observable
# guarantee is "restores after the test command returns" rather than
# "mid-syscall" — which is exactly what a user's Ctrl-C gets, and the right
# guarantee anyway.
trap 'restore; exit 130' INT HUP TERM
trap cleanup EXIT

if ! git apply -R --whitespace=nowarn "$patch"; then
  printf 'redgreen: could not reverse-apply the non-test half of the diff.\n' >&2
  printf 'redgreen: nothing was moved — the patch is in %s.\n' "$patch" >&2
  keep=1
  exit 2
fi
reverted=1

printf 'redgreen: pre-change tree is HEAD plus the _test.go half of the diff.\n'
printf 'redgreen: running: %s %s %s\n' "$test_cmd" "$pkg" "$args"

set +e
# shellcheck disable=SC2086  # deliberate word splitting: both are command words
$test_cmd "$pkg" $args >"$work/out" 2>&1
code=$?
set -e

sed 's/^/  | /' "$work/out"

restore

# --- INV-2: did the tree come back? -----------------------------------------

after="$work/after.diff"
git diff HEAD >"$after"
if ! cmp -s "$before" "$after"; then
  printf '\nredgreen: the working tree did not come back byte-identical.\n' >&2
  printf 'redgreen: diff of the diffs:\n' >&2
  diff "$before" "$after" >&2 || true
  keep=1
  exit 3
fi
left=$(git ls-files --others --exclude-standard)
if [ -n "$left" ]; then
  printf '\nredgreen: restoration left untracked files behind:\n' >&2
  printf '%s\n' "$left" | sed 's/^/  /' >&2
  exit 3
fi

# --- The verdict -------------------------------------------------------------

if [ "$code" -eq 0 ]; then
  cat >&2 <<EOF

redgreen: GREEN against the pre-change tree — the test passed without the code.
  command: $test_cmd $pkg $args
  exit:    0

The test cannot be the evidence for this task: it would have passed before the
change, so it is not what would fail if the invariant were violated. Either the
assertion does not reach the new behaviour, or the behaviour was already there.
Strengthen the test (or narrow --args to the test that is actually new) and run
this again.
EOF
  exit 1
fi

if grep -q -- '--- FAIL' "$work/out"; then
  printf '\nredgreen: red (assertion) — the test package built and the assertion failed.\n'
  printf '  command: %s %s %s\n' "$test_cmd" "$pkg" "$args"
  printf '  exit:    %s\n' "$code"
  exit 0
fi

# A compile failure against the pre-change tree. go test reports it as a `#
# package` header with the compiler's errors under it, and summarises the
# package line as [build failed]; `go vet`'s own failures arrive the same way.
if grep -qE '\[build failed\]|^# |undefined: |declared and not used|cannot find package|no required module provides' "$work/out"; then
  printf '\nredgreen: red (build) — the test package does not compile without the change.\n'
  printf '  command: %s %s %s\n' "$test_cmd" "$pkg" "$args"
  printf '  exit:    %s\n' "$code"
  printf 'This is weaker evidence than red (assertion): it proves the test\n'
  printf 'references the new code, not that it asserts on its behaviour.\n'
  printf '`make mutate` is the check for that.\n'
  exit 0
fi

cat >&2 <<EOF

redgreen: exit $code against the pre-change tree, but neither a '--- FAIL' nor a
build failure. That is not a verdict this check can stand behind — it looks
like a broken toolchain, a missing package or a flag typo rather than a test
that failed.
  command: $test_cmd $pkg $args
  exit:    $code
The command's output is above. Fix the invocation and run this again.
EOF
exit 1
