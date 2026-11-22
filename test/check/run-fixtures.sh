#!/bin/sh
# Fixture run for the root Makefile's `check` target and scripts/arch-check.sh.
#
# Lives at the repo root next to test/redgreen/, for the same reason that one
# does: it tests this repo's own tooling, not anything templates/go ships to a
# stamped project.
#
# The thing worth proving by test rather than trusting by eye is
# docs/design/0001-dogfood-the-harness.md's INV-5: `make check` runs both
# halves of the gate even when the first one fails, so a fix to one half
# cannot silently mask a break in the other. Each fixture below builds a
# throwaway sandbox with its own Makefile (copied from the real one),
# stubbed-out test/redgreen and test/check scripts whose exit codes we
# control, and a docs/design/ARCHITECTURE.md shaped to pass or fail the real
# scripts/arch-check.sh on purpose.
#
# Usage, from the repo root: sh test/check/run-fixtures.sh

set -u

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
makefile="$here/../../Makefile"
archcheck="$here/../../scripts/arch-check.sh"

for f in "$makefile" "$archcheck"; do
  if [ ! -f "$f" ]; then
    printf 'cannot find %s\n' "$f" >&2
    exit 1
  fi
done

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

failed=0
ran=0

# mksandbox <dir> <redgreen-stub-exit> <check-stub-exit> <good|missing|unmentioned|none>
#
# "missing": ARCHITECTURE.md names templates/rust, which the sandbox never
# creates -- triggers arch-check's rule 1 (describes a path that is gone).
# "unmentioned": templates/go exists on disk but the doc never says so --
# rule 2. "none": no ARCHITECTURE.md at all, so arch-check no-ops.
mksandbox() {
  d=$1
  mkdir -p "$d/test/redgreen" "$d/test/check" "$d/scripts" "$d/docs/design" "$d/templates/go"
  cp "$makefile" "$d/Makefile"
  cp "$archcheck" "$d/scripts/arch-check.sh"
  chmod +x "$d/scripts/arch-check.sh"

  cat >"$d/test/redgreen/run-fixtures.sh" <<EOF
#!/bin/sh
echo "marker: redgreen-stub ran"
exit $2
EOF
  chmod +x "$d/test/redgreen/run-fixtures.sh"

  cat >"$d/test/check/run-fixtures.sh" <<EOF
#!/bin/sh
echo "marker: check-stub ran"
exit $3
EOF
  chmod +x "$d/test/check/run-fixtures.sh"

  case "$4" in
  good)
    printf '# Example\n\ntemplates/go is the only template.\n' >"$d/docs/design/ARCHITECTURE.md"
    ;;
  missing)
    printf '# Example\n\ntemplates/go and templates/rust are templates.\n' >"$d/docs/design/ARCHITECTURE.md"
    ;;
  unmentioned)
    printf '# Example\n\nNo templates named here.\n' >"$d/docs/design/ARCHITECTURE.md"
    ;;
  deep-file)
    # Regression case: a deep mention of a specific *file*, with an
    # extension, inside a template that does exist. A regex matching past
    # the first path segment stops at the dot in ".sh" and existence-checks
    # the truncated path, which was never going to exist -- this is exactly
    # the bug found while writing docs/design/ARCHITECTURE.md for real.
    printf '# Example\n\ntemplates/go is the only template. See templates/go/scripts/redgreen.sh for the fixture-worthy script.\n' >"$d/docs/design/ARCHITECTURE.md"
    ;;
  none)
    rm -f "$d/docs/design/ARCHITECTURE.md"
    ;;
  esac
}

# expect <label> <dir> <wanted exit> <needle>...
# Runs `make check` in the sandbox, asserts the exit code, and that every
# needle argument appears somewhere in the output.
expect() {
  label=$1
  d=$2
  want=$3
  shift 3

  ran=$((ran + 1))
  out=$(cd "$d" && make check 2>&1)
  got=$?

  if { [ "$want" = nonzero ] && [ "$got" -eq 0 ]; } || { [ "$want" != nonzero ] && [ "$got" -ne "$want" ]; }; then
    printf 'FAIL %s: expected exit %s, got %s\n%s\n' "$label" "$want" "$got" "$out" >&2
    failed=$((failed + 1))
    return
  fi

  for needle in "$@"; do
    case $out in
    *"$needle"*) ;;
    *)
      printf 'FAIL %s: output never said "%s"\n%s\n' "$label" "$needle" "$out" >&2
      failed=$((failed + 1))
      return
      ;;
    esac
  done
  printf 'ok   %s\n' "$label"
}

d="$tmp/all-green"
mksandbox "$d" 0 0 good
expect "all green: exit 0" "$d" 0 "marker: redgreen-stub ran" "marker: check-stub ran"

d="$tmp/redgreen-fails"
mksandbox "$d" 1 0 good
expect "redgreen half fails alone" "$d" nonzero "marker: redgreen-stub ran"

d="$tmp/arch-missing"
mksandbox "$d" 0 0 missing
expect "arch half fails alone (names a path that is gone)" "$d" nonzero \
  "templates/rust', which does not exist"

d="$tmp/arch-unmentioned"
mksandbox "$d" 0 0 unmentioned
expect "arch half fails alone (omits a path that exists)" "$d" nonzero \
  "'templates/go' exists but"

d="$tmp/arch-deep-file-mention"
mksandbox "$d" 0 0 deep-file
expect "arch tolerates a deep file mention with an extension (regression)" "$d" 0 \
  "marker: redgreen-stub ran" "marker: check-stub ran"

# The compositional case: INV-5. Both halves broken in the same run. Proof is
# that BOTH markers of the broken halves are visible in the one output --
# fixing only the arch-check problem would still leave the redgreen marker
# there to prove it was never masked, and vice versa.
d="$tmp/both-fail"
mksandbox "$d" 1 0 missing
expect "both halves fail and both are reported" "$d" nonzero \
  "marker: redgreen-stub ran" "templates/rust', which does not exist"

d="$tmp/no-architecture-doc"
mksandbox "$d" 0 0 none
expect "no ARCHITECTURE.md: arch half no-ops, test result decides" "$d" 0 \
  "marker: redgreen-stub ran" "marker: check-stub ran"

# --- PostToolUse hook: interactive vs autonomous (docs/design/0002) ---
#
# Nothing above exercises a hook command with crafted stdin JSON -- this
# reads the live command straight out of .claude/settings.json and runs it
# for real, against a sandboxed guarded-path edit (the sandbox's own
# Makefile) with a fake `make` on PATH that leaves a marker and exits 2. That
# proves whether `make check` was INVOKED (and whether its exit code
# propagated), without paying for a real multi-second `make check` run.
settings="$here/../../.claude/settings.json"
posttooluse_cmd=$(jq -r '.hooks.PostToolUse[0].hooks[0].command' "$settings")

# run_hook <dir> <mode> <entrypoint>
# Sets $hook_out and $hook_exit.
run_hook() {
  hd=$1
  hmode=$2
  hentry=$3

  mkdir -p "$hd/bin"
  cat >"$hd/bin/make" <<'EOF'
#!/bin/sh
echo "marker: make invoked"
exit 2
EOF
  chmod +x "$hd/bin/make"
  : >"$hd/Makefile"

  hpayload=$(printf '{"tool_input":{"file_path":"%s/Makefile"},"permission_mode":"%s"}' "$hd" "$hmode")
  hook_out=$(cd "$hd" && printf '%s' "$hpayload" | CLAUDE_CODE_ENTRYPOINT="$hentry" PATH="$hd/bin:$PATH" sh -c "$posttooluse_cmd" 2>&1)
  hook_exit=$?
}

# expect_hook <label> <want-exit> <want-marker: yes|no>
expect_hook() {
  elabel=$1
  ewant=$2
  ewantmarker=$3

  ran=$((ran + 1))

  if [ "$hook_exit" -ne "$ewant" ]; then
    printf 'FAIL %s: expected exit %s, got %s\n%s\n' "$elabel" "$ewant" "$hook_exit" "$hook_out" >&2
    failed=$((failed + 1))
    return
  fi

  case $hook_out in
  *"marker: make invoked"*) saw_marker=yes ;;
  *) saw_marker=no ;;
  esac

  if [ "$saw_marker" != "$ewantmarker" ]; then
    printf 'FAIL %s: expected marker=%s, got marker=%s\n%s\n' "$elabel" "$ewantmarker" "$saw_marker" "$hook_out" >&2
    failed=$((failed + 1))
    return
  fi

  printf 'ok   %s\n' "$elabel"
}

# Both of the next two cases run the same hook command against the same kind
# of red guarded-path edit (the fake `make` exiting 2) within this one script
# execution, accumulating into the same ran/failed counters below -- the
# first skips (INV-1), the second actually invokes `make` and propagates its
# exit 2 (INV-2). Running them back to back, in one run, is what discharges
# INV-3: proof that the mode branch really does both jobs rather than one
# masking the other.

d="$tmp/posttooluse-interactive"
mkdir -p "$d"
run_hook "$d" "default" ""
expect_hook "PostToolUse interactive (default mode): skips, no make check" 0 no

d="$tmp/posttooluse-autonomous-mode"
mkdir -p "$d"
run_hook "$d" "bypassPermissions" ""
expect_hook "PostToolUse autonomous (bypassPermissions mode): runs, exit 2" 2 yes

d="$tmp/posttooluse-autonomous-entrypoint"
mkdir -p "$d"
run_hook "$d" "default" "local-agent"
expect_hook "PostToolUse autonomous (local-agent entrypoint): runs, exit 2" 2 yes

if [ "$failed" -ne 0 ]; then
  printf '\n%s of %s fixtures failed\n' "$failed" "$ran" >&2
  exit 1
fi

printf '\n%s fixtures pass\n' "$ran"
