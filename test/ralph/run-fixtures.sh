#!/bin/sh
# Fixture run for templates/go/scripts/ralph.sh.
#
# Lives at the nix-templates repo root, not inside templates/go/, for the same
# reason test/redgreen/ and test/tick/ do: `nix flake init -t` copies
# templates/go/ verbatim, so a fixture suite under there would ship into every
# stamped project that will never run it.
#
# Usage, from the repo root: sh test/ralph/run-fixtures.sh
#
# ralph.sh is the unattended loop over an OpenSpec change, so it is where
# docs/design/0005's INV-6 ralph half (a red unit stops the loop non-zero),
# INV-7 (group 1 clean, group 2 `red (build)` with a surviving mutant: stop at
# group 2 with group 1 ticked) and INV-8 (a fixed iteration cap) are decided.
#
# Each case is a throwaway git repository under `mktemp -d` holding one
# committed change, with the real ralph.sh and the real tick.sh copied into
# its scripts/ and committed. Two stubs go first on PATH:
#
#   claude  stands in for `claude -p "/build <change> --group <N>"`. It logs
#           every call, reads group N's scripted outcome from the case's
#           scenario directory, writes a verdict where /build writes one —
#           "$(git rev-parse --git-dir)/opsx-build/<change>-<N>.verdict" — and
#           runs the real `sh scripts/tick.sh`, exiting with its exit code.
#           So the decision to tick or refuse is tick.sh's, not the stub's.
#   make    exits whatever the outcome said `make check` should, and logs.
#
# A scenario file `<scen>/<N>` holds one line, "<red kind> <mutate exit>
# <make check exit> <mode>"; a group without one is clean
# (`assertion - 0 tick`). Mode `lie` makes the stub exit 0 without ticking.
#
# The stub claude also kills its parent once a run passes 30 calls. No green
# case gets near that; it is there so a broken ralph.sh with no cap and no
# stop-on-failure ends the run instead of hanging it.

set -u

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ralph_src="$here/../../templates/go/scripts/ralph.sh"
tick_src="$here/../../templates/go/scripts/tick.sh"

for f in "$ralph_src" "$tick_src"; do
  if [ ! -f "$f" ]; then
    printf 'cannot find %s\n' "$f" >&2
    exit 1
  fi
done

# A developer's own settings must not leak into a case that does not set them.
unset RALPH_MAX_ITERATIONS RALPH_CLAUDE_FLAGS

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

failed=0
ran=0

change=demo
rel="openspec/changes/$change/tasks.md"

# --- the stubs, shared by every case --------------------------------------------

mkdir -p "$tmp/bin"

cat >"$tmp/bin/claude" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >>"$RALPH_FIXTURE_CALLS"
calls=$(wc -l <"$RALPH_FIXTURE_CALLS" | tr -d ' ')
if [ "$calls" -gt 30 ]; then
  printf 'stub claude: call %s is past the fixture bound, killing ralph\n' "$calls" >&2
  kill "$PPID" 2>/dev/null
  exit 99
fi

if [ "$#" -lt 2 ] || [ "$1" != -p ]; then
  printf 'stub claude: expected -p "<prompt>" first, got: %s\n' "$*" >&2
  exit 64
fi
# shellcheck disable=SC2086 # split the prompt into its words on purpose
set -- $2
if [ "$#" -ne 4 ] || [ "$1" != /build ] || [ "$3" != --group ]; then
  printf 'stub claude: prompt is not "/build <change> --group <N>": %s\n' "$*" >&2
  exit 64
fi
change=$2
n=$4

outcome="assertion - 0 tick"
if [ -f "$RALPH_FIXTURE_SCEN/$n" ]; then outcome=$(cat "$RALPH_FIXTURE_SCEN/$n"); fi
# shellcheck disable=SC2086
set -- $outcome
kind=$1
mutate=$2
mk=$3
mode=$4

[ "$mode" != lie ] || exit 0

dir="$(git rev-parse --git-dir)/opsx-build"
mkdir -p "$dir"
verdict="$dir/$change-$n.verdict"
cat >"$verdict" <<VERDICT
coverage: Group $n behaves => TestGroup$n in internal/demo/demo_test.go
weakened_or_deleted: none
out_of_scope: none
VERDICT

STUB_MAKE_EXIT=$mk sh scripts/tick.sh "$change" "$n" "$kind" "$mutate" "$verdict"
EOF
chmod +x "$tmp/bin/claude"

cat >"$tmp/bin/make" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >>"$RALPH_FIXTURE_MAKE"
exit "${STUB_MAKE_EXIT:-0}"
EOF
chmod +x "$tmp/bin/make"

# --- tasks.md shapes ------------------------------------------------------------

# Group 1's only open box is an indented sub-item; group 2 is already done;
# the boxes under `## Notes` belong to no group and must never be a unit.
tasks_main() {
  cat <<'EOF'
## 1. Outbox

- [x] 1.1 Add the outbox table
  - [ ] 1.1.1 nested sub-step

## 2. Send path

- [x] 2.1 Already done
- [x] 2.2 Also done

## 3. Wiring

- [ ] 3.1 Wire it into main
- [ ] 3.2 Restart test

## Notes

- [ ] not a group, never a unit
EOF
}

tasks_two() {
  cat <<'EOF'
## 1. Outbox

- [ ] 1.1 Add the outbox table
- [ ] 1.2 Enqueue before returning

## 2. Send path

- [ ] 2.1 Call the outbox from Send
EOF
}

# tasks_many <count>: groups 1..count, two open boxes each.
tasks_many() {
  k=1
  while [ "$k" -le "$1" ]; do
    printf '## %s. Step %s\n\n- [ ] %s.1 do it\n- [ ] %s.2 test it\n\n' "$k" "$k" "$k" "$k"
    k=$((k + 1))
  done
}

# --- sandbox and runner ---------------------------------------------------------

# mkrepo <dir> <tasks writer...>: sets $d and $base.
mkrepo() {
  d=$1
  shift
  mkdir -p "$d/openspec/changes/$change" "$d/scripts" "$d/sub" "$d.scen"
  git -c init.defaultBranch=main init -q "$d"
  git -C "$d" config user.name "ralph fixtures"
  git -C "$d" config user.email "fixtures@example.invalid"
  git -C "$d" config commit.gpgsign false

  "$@" >"$d/$rel"
  cp "$ralph_src" "$d/scripts/ralph.sh"
  cp "$tick_src" "$d/scripts/tick.sh"
  printf 'keep\n' >"$d/sub/.keep"
  git -C "$d" add -A
  git -C "$d" commit -qm initial
  cp "$d/$rel" "$d.orig"
  base=$(git -C "$d" rev-parse HEAD)
}

# scenario <N> <kind> <mutate> <make check exit> <mode>
scenario() {
  printf '%s %s %s %s\n' "$2" "$3" "$4" "$5" >"$d.scen/$1"
}

# run <from> [VAR=value ...] <command...>: runs from <from> with the stubs
# first on PATH. Sets $out, $got, $calls.
run() {
  from=$1
  shift
  : >"$d.calls"
  : >"$d.make"
  out=$(cd "$from" && env PATH="$tmp/bin:$PATH" RALPH_FIXTURE_CALLS="$d.calls" \
    RALPH_FIXTURE_MAKE="$d.make" RALPH_FIXTURE_SCEN="$d.scen" "$@" 2>&1)
  got=$?
  calls=$(wc -l <"$d.calls" | tr -d ' ')
}

# --- assertions: each records a problem, finish reports them all at once ----------

begin() {
  label=$1
  bad=
  ran=$((ran + 1))
}

problem() {
  bad="$bad
  - $1"
}

finish() {
  if [ -z "$bad" ]; then
    printf 'ok   %s\n' "$label"
  else
    printf 'FAIL %s:%s\n  --- output:\n%s\n' "$label" "$bad" "$out" >&2
    failed=$((failed + 1))
  fi
}

expect_exit() {
  [ "$got" -eq "$1" ] || problem "exit $got, want $1"
}

expect_calls() {
  [ "$calls" -eq "$1" ] || problem "claude called $calls time(s), want $1"
}

# expect_call_lines <line...>: the exact argument lists claude got, in order.
expect_call_lines() {
  want=$(printf '%s\n' "$@")
  have=$(cat "$d.calls")
  [ "$have" = "$want" ] || problem "claude calls were:
$have
    want:
$want"
}

# expect_tasks [N...]: tasks.md is the committed original with exactly the
# boxes of the named groups flipped — nothing more, nothing less.
expect_tasks() {
  cp "$d.orig" "$tmp/want"
  for g in "$@"; do
    awk -v h="## $g." '
      /^## / { t = (index($0, h) == 1) }
      t { sub(/- \[ \]/, "- [x]") }
      { print }
    ' "$tmp/want" >"$tmp/want.next"
    mv "$tmp/want.next" "$tmp/want"
  done
  cmp -s "$tmp/want" "$d/$rel" ||
    problem "tasks.md is not the original with exactly group(s) [$*] ticked:
$(diff "$tmp/want" "$d/$rel")"
}

# expect_commits [subject...]: the commits since the sandbox's initial one, in
# order — only tick commits, one per ticked group.
expect_commits() {
  want=$(printf '%s\n' "$@")
  have=$(git -C "$d" log --reverse --format=%s "$base..HEAD")
  [ "$have" = "$want" ] || problem "commits since the initial one:
$have
    want:
$want"
}

expect_said() {
  case $out in
  *"ralph: "*"$1"*) ;;
  *) problem "no 'ralph:' line said \"$1\"" ;;
  esac
}

expect_clean_tree() {
  st=$(git -C "$d" status --porcelain)
  [ -z "$st" ] || problem "working tree is not clean afterwards:
$st"
}

# --- all clean: every group ticked, exit 0 -----------------------------------------

d="$tmp/clean"
mkrepo "$d" tasks_main
begin "all clean, run from a subdirectory: groups 1 and 3 ticked, Notes and done group 2 skipped, exit 0"
run "$d/sub" sh "$d/scripts/ralph.sh" "$change"
expect_exit 0
expect_call_lines "-p /build $change --group 1" "-p /build $change --group 3"
expect_tasks 1 3
expect_commits "tick: $change group 1" "tick: $change group 3"
[ "$(grep -c '^check$' "$d.make")" -eq 2 ] || problem "make check ran $(grep -c '^check$' "$d.make") time(s), want 2 (once per tick, by tick.sh)"
[ -f "$d/.git/opsx-build/$change-3.verdict" ] || problem "no verdict at .git/opsx-build/$change-3.verdict"
expect_clean_tree
expect_said "every group"
finish

# --- INV-6, the ralph half: a red make check stops the loop, group unticked --------

d="$tmp/check-red"
mkrepo "$d" tasks_two
scenario 1 assertion - 2 tick
begin "check red on group 1: stops non-zero after one call, nothing ticked (INV-6)"
run "$d" sh "$d/scripts/ralph.sh" "$change"
expect_exit 1
expect_calls 1
expect_tasks
expect_commits
expect_said "group 1: claude exited 1"
case $out in *"tick: make check exited 2"*) ;; *) problem "tick.sh's refusal 'make check exited 2' is not in the output" ;; esac
finish

d="$tmp/check-red-2"
mkrepo "$d" tasks_two
scenario 2 assertion - 2 tick
begin "check red on group 2: group 1 stays ticked, group 2 does not, exit 1 (INV-6)"
run "$d" sh "$d/scripts/ralph.sh" "$change"
expect_exit 1
expect_calls 2
expect_tasks 1
expect_commits "tick: $change group 1"
expect_said "group 2: claude exited 1"
finish

# --- INV-7: group 2 is red (build) with a surviving mutant ---------------------------

d="$tmp/mutant"
mkrepo "$d" tasks_two
scenario 2 build 1 0 tick
begin "group 1 clean, group 2 red (build) + surviving mutant: stops at group 2, group 1 ticked (INV-7)"
run "$d" sh "$d/scripts/ralph.sh" "$change"
expect_exit 1
expect_call_lines "-p /build $change --group 1" "-p /build $change --group 2"
expect_tasks 1
expect_commits "tick: $change group 1"
expect_said "group 2: claude exited 1"
case $out in
*"tick: red kind is build and make mutate exited 1"*) ;;
*) problem "tick.sh's surviving-mutant refusal is not in the output" ;;
esac
# The mutant refusal is one of tick.sh's cheap ones: make check ran for group
# 1's tick and never for group 2.
[ "$(grep -c '^check$' "$d.make")" -eq 1 ] || problem "make check ran $(grep -c '^check$' "$d.make") time(s), want 1"
finish

# --- INV-8: the iteration cap ----------------------------------------------------------

d="$tmp/cap"
mkrepo "$d" tasks_many 4
begin "four clean groups, RALPH_MAX_ITERATIONS=2: stops at the cap with groups 3 and 4 unticked, exit 3 (INV-8)"
run "$d" RALPH_MAX_ITERATIONS=2 sh "$d/scripts/ralph.sh" "$change"
expect_exit 3
expect_calls 2
expect_tasks 1 2
expect_commits "tick: $change group 1" "tick: $change group 2"
expect_said "iteration cap (2) with group 3 still unticked"
finish

d="$tmp/cap-default"
mkrepo "$d" tasks_many 21
begin "21 clean groups, no override: the fixed default cap stops it at 20, exit 3 (INV-8)"
run "$d" sh "$d/scripts/ralph.sh" "$change"
expect_exit 3
expect_calls 20
expect_tasks 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20
expect_said "iteration cap (20) with group 21 still unticked"
finish

d="$tmp/cap-exact"
mkrepo "$d" tasks_many 2
begin "two clean groups, cap 2: finishing on the last allowed iteration is exit 0, not the cap"
run "$d" RALPH_MAX_ITERATIONS=2 sh "$d/scripts/ralph.sh" "$change"
expect_exit 0
expect_calls 2
expect_tasks 1 2
finish

# --- a unit that exits 0 without ticking -----------------------------------------------

d="$tmp/lie"
mkrepo "$d" tasks_two
scenario 1 assertion - 0 lie
begin "claude exits 0 but ticks nothing: stops after one call, exit 1, not looping to the cap"
run "$d" sh "$d/scripts/ralph.sh" "$change"
expect_exit 1
expect_calls 1
expect_tasks
expect_commits
expect_said "group 1: claude exited 0 but the group still has 2 unchecked box(es)"
finish

# --- flags for unattended use are the caller's -------------------------------------------

d="$tmp/flags"
mkrepo "$d" tasks_two
begin "RALPH_CLAUDE_FLAGS is appended to every call, word-split, unglobbed"
run "$d" RALPH_CLAUDE_FLAGS='--permission-mode auto --allowedTools *' sh "$d/scripts/ralph.sh" "$change"
expect_exit 0
expect_call_lines "-p /build $change --group 1 --permission-mode auto --allowedTools *" \
  "-p /build $change --group 2 --permission-mode auto --allowedTools *"
expect_tasks 1 2
finish

# --- refusals before any iteration: exit 2, no claude call --------------------------------

for bad_cap in abc 0 '' -3 2x; do
  d="$tmp/cap-bad-$ran"
  mkrepo "$d" tasks_two
  begin "RALPH_MAX_ITERATIONS='$bad_cap': exit 2, claude never called"
  run "$d" RALPH_MAX_ITERATIONS="$bad_cap" sh "$d/scripts/ralph.sh" "$change"
  expect_exit 2
  expect_calls 0
  expect_tasks
  expect_said "RALPH_MAX_ITERATIONS must be a positive integer"
  finish
done

d="$tmp/no-args"
mkrepo "$d" tasks_two
begin "no change id: exit 2, claude never called"
run "$d" sh "$d/scripts/ralph.sh"
expect_exit 2
expect_calls 0
expect_said "usage:"
finish

d="$tmp/no-tasks"
mkrepo "$d" tasks_two
begin "a change with no tasks.md: exit 2, claude never called"
run "$d" sh "$d/scripts/ralph.sh" other-change
expect_exit 2
expect_calls 0
expect_said "openspec/changes/other-change/tasks.md does not exist"
finish

d="$tmp/bad-id"
mkrepo "$d" tasks_two
begin "a change id with a slash: exit 2, claude never called"
run "$d" sh "$d/scripts/ralph.sh" ../demo
expect_exit 2
expect_calls 0
finish

# --- nothing to do --------------------------------------------------------------------------

d="$tmp/done"
mkrepo "$d" tasks_two
sed 's/- \[ \]/- [x]/' "$d/$rel" >"$tmp/t" && cat "$tmp/t" >"$d/$rel"
git -C "$d" commit -qam "all done"
base=$(git -C "$d" rev-parse HEAD)
cp "$d/$rel" "$d.orig"
begin "every group already ticked: exit 0 with no claude call"
run "$d" sh "$d/scripts/ralph.sh" "$change"
expect_exit 0
expect_calls 0
expect_commits
finish

# ---------------------------------------------------------------------------------------------

if [ "$failed" -ne 0 ]; then
  printf '\n%s of %s fixtures failed\n' "$failed" "$ran" >&2
  exit 1
fi

printf '\n%s fixtures pass\n' "$ran"
