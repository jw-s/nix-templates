#!/bin/sh
# Fixture run for templates/go/Makefile's `check` target.
#
# Lives at the repo root, not inside templates/go/, for the same reason
# test/redgreen/ and test/check/ do: `nix flake init -t` copies
# templates/<name>/ verbatim into every stamped project, and a fixture suite
# for the template's own Makefile would ship forever into a tree that never
# runs it.
#
# The thing worth proving by test is docs/design/0005-openspec-with-owned-executor.md's
# INV-1: WHEN `openspec validate --all --strict` exits non-zero, `make check`
# SHALL exit non-zero -- and, because the two halves must not short-circuit
# each other, `nix flake check` still runs in that case (and vice versa).
#
# Each fixture copies the real template Makefile into a throwaway sandbox and
# puts stub `nix` and `openspec` on PATH. Each stub appends its argv to a
# marker file (so the fixture can see it ran, and with what) and exits with
# the code in $STUB_NIX_EXIT / $STUB_OPENSPEC_EXIT.
#
# Sandboxes are NOT git repos by default, so the Makefile's untracked-files
# guard is skipped (it is gated on `git rev-parse --git-dir`).
# GIT_CEILING_DIRECTORIES stops git from discovering some enclosing repo if
# $TMPDIR happens to live inside one. One extra fixture does make the sandbox
# a git repo, to show the untracked guard still refuses before either half.
#
# Usage, from the repo root: sh test/template-check/run-fixtures.sh

set -u

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
makefile="$here/../../templates/go/Makefile"

if [ ! -f "$makefile" ]; then
  printf 'cannot find %s\n' "$makefile" >&2
  exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

GIT_CEILING_DIRECTORIES=$tmp
export GIT_CEILING_DIRECTORIES

failed=0
ran=0

# mksandbox <dir>
# A copy of the template Makefile plus stub nix/openspec in <dir>/bin.
mksandbox() {
  d=$1
  mkdir -p "$d/bin"
  cp "$makefile" "$d/Makefile"
  for tool in nix openspec; do
    upper=$(printf '%s' "$tool" | tr '[:lower:]' '[:upper:]')
    cat >"$d/bin/$tool" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >>"$d/$tool.ran"
exit \${STUB_${upper}_EXIT:-0}
EOF
    chmod +x "$d/bin/$tool"
  done
}

# expect <label> <dir> <nix-exit> <openspec-exit> <wanted exit: 0|nonzero|N> <nix ran: yes|no> <openspec ran: yes|no>
expect() {
  label=$1
  d=$2
  nixexit=$3
  specexit=$4
  want=$5
  wantnix=$6
  wantspec=$7

  ran=$((ran + 1))
  out=$(cd "$d" && STUB_NIX_EXIT=$nixexit STUB_OPENSPEC_EXIT=$specexit PATH="$d/bin:$PATH" make check 2>&1)
  got=$?

  if { [ "$want" = nonzero ] && [ "$got" -eq 0 ]; } || { [ "$want" != nonzero ] && [ "$got" -ne "$want" ]; }; then
    printf 'FAIL %s: expected exit %s, got %s\n%s\n' "$label" "$want" "$got" "$out" >&2
    failed=$((failed + 1))
    return
  fi

  if [ -f "$d/nix.ran" ]; then sawnix=yes; else sawnix=no; fi
  if [ -f "$d/openspec.ran" ]; then sawspec=yes; else sawspec=no; fi

  if [ "$sawnix" != "$wantnix" ] || [ "$sawspec" != "$wantspec" ]; then
    printf 'FAIL %s: expected nix ran=%s openspec ran=%s, got nix ran=%s openspec ran=%s\n%s\n' \
      "$label" "$wantnix" "$wantspec" "$sawnix" "$sawspec" "$out" >&2
    failed=$((failed + 1))
    return
  fi

  # The stubs must have been called with the exact invocations the gate
  # promises -- a stub that ran with the wrong arguments is not the check.
  if [ "$sawnix" = yes ] && [ "$(cat "$d/nix.ran")" != "flake check" ]; then
    printf 'FAIL %s: nix called as "%s", want "flake check"\n' "$label" "$(cat "$d/nix.ran")" >&2
    failed=$((failed + 1))
    return
  fi
  if [ "$sawspec" = yes ] && [ "$(cat "$d/openspec.ran")" != "validate --all --strict" ]; then
    printf 'FAIL %s: openspec called as "%s", want "validate --all --strict"\n' "$label" "$(cat "$d/openspec.ran")" >&2
    failed=$((failed + 1))
    return
  fi

  printf 'ok   %s\n' "$label"
}

d="$tmp/both-green"
mksandbox "$d"
expect "both green: exit 0, both ran" "$d" 0 0 0 yes yes

# INV-1: openspec red means make check red -- and nix still ran.
d="$tmp/openspec-red"
mksandbox "$d"
expect "INV-1: openspec red, nix green: non-zero, nix still ran" "$d" 0 1 nonzero yes yes

# The mirror: nix red must not stop openspec from running.
d="$tmp/nix-red"
mksandbox "$d"
expect "nix red, openspec green: non-zero, openspec still ran" "$d" 1 0 nonzero yes yes

# A stamped project that rebased in pkgs.openspec but is still in its old dev
# shell: openspec absent from PATH must be a red half with a hint, not a bare
# exit 127 -- and nix must still run. OPENSPEC names a binary that cannot
# exist, so a real openspec elsewhere on PATH cannot mask the case.
d="$tmp/openspec-missing"
mksandbox "$d"
rm "$d/bin/openspec"
ran=$((ran + 1))
out=$(cd "$d" && PATH="$d/bin:$PATH" make check OPENSPEC=openspec-fixture-absent 2>&1)
got=$?
if [ "$got" -eq 0 ]; then
  printf 'FAIL openspec missing: expected non-zero, got 0\n%s\n' "$out" >&2
  failed=$((failed + 1))
elif [ ! -f "$d/nix.ran" ]; then
  printf 'FAIL openspec missing: nix did not run\n%s\n' "$out" >&2
  failed=$((failed + 1))
elif ! printf '%s' "$out" | grep -q 'make update'; then
  printf 'FAIL openspec missing: no make update hint\n%s\n' "$out" >&2
  failed=$((failed + 1))
else
  printf 'ok   openspec missing from PATH: non-zero with a make update hint, nix still ran\n'
fi

d="$tmp/both-red"
mksandbox "$d"
expect "both red: non-zero, both ran" "$d" 1 1 nonzero yes yes

# The untracked guard is a precondition ahead of both halves: in a git repo
# with an untracked file, neither stub runs.
d="$tmp/untracked-guard"
mksandbox "$d"
(
  cd "$d" &&
    git -c init.defaultBranch=main init -q &&
    git config user.name fixture &&
    git config user.email fixture@example.invalid &&
    git config commit.gpgsign false &&
    printf 'bin/\n*.ran\n' >.gitignore &&
    git add Makefile .gitignore &&
    git commit -q -m sandbox &&
    : >untracked.txt
) || {
  printf 'FAIL could not build git sandbox\n' >&2
  failed=$((failed + 1))
}
expect "untracked file in a git sandbox: non-zero, neither half ran" "$d" 0 0 nonzero no no

if [ "$failed" -ne 0 ]; then
  printf '\n%s of %s fixtures failed\n' "$failed" "$ran" >&2
  exit 1
fi

printf '\n%s fixtures pass\n' "$ran"
