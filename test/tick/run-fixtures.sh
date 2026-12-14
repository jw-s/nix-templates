#!/bin/sh
# Fixture run for templates/go/scripts/tick.sh.
#
# Lives at the nix-templates repo root, not inside templates/go/, for the same
# reason test/redgreen/ does: `nix flake init -t` copies templates/go/
# verbatim, so a fixture suite under there would ship into every stamped
# project that will never run it.
#
# Usage, from the repo root: sh test/tick/run-fixtures.sh
#
# tick.sh is the only path that ticks a `## N.` group of an OpenSpec change's
# tasks.md, so it is where docs/design/0005's INV-4 (a `red (build)` with a
# surviving mutant does not tick), INV-6's tick half (a red `make check` does
# not tick) and INV-10 (a verdict with an uncovered scenario, or a weakened or
# deleted test, does not tick) are decided. Most cases below are therefore
# refusals, and every refusal asserts two things beyond the exit code:
# tasks.md is byte-identical, and HEAD did not move.
#
# Each case is a throwaway git repository under `mktemp -d`, holding one
# change whose tasks.md has groups 1, 2 and 10 — `## 10.` is there so a
# prefix match of `## 1` would tick the wrong group and be caught. `make` is a
# stub first on PATH, exiting whatever the case says and logging that it ran,
# so no case needs a Go toolchain or Nix.

set -u

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
script="$here/../../templates/go/scripts/tick.sh"

if [ ! -f "$script" ]; then
  printf 'cannot find %s\n' "$script" >&2
  exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

failed=0
rejections=0
ran=0

# sha256sum is GNU, shasum is macOS, cksum is the POSIX floor. A fixture, not
# a security boundary.
if command -v sha256sum >/dev/null 2>&1; then
  digest() { sha256sum "$1" | cut -d' ' -f1; }
elif command -v shasum >/dev/null 2>&1; then
  digest() { shasum -a 256 "$1" | cut -d' ' -f1; }
else
  digest() { cksum "$1" | cut -d' ' -f1; }
fi

change=demo
rel="openspec/changes/$change/tasks.md"

write_tasks() {
  cat >"$1" <<'EOF'
## 1. Outbox

- [ ] 1.1 Add the outbox table
- [ ] 1.2 Enqueue before returning
  - [ ] 1.2.1 nested sub-step

## 2. Send path

- [x] 2.1 Already done
- [ ] 2.2 Call the outbox from Send

## 10. Wiring

- [ ] 10.1 Wire it into main
- [ ] 10.2 Restart test
EOF
}

# mkrepo <dir>: a committed change, a stub make, and a passing verdict.
mkrepo() {
  d=$1
  mkdir -p "$d/openspec/changes/$change" "$d.bin" "$d/sub"
  git -c init.defaultBranch=main init -q "$d"
  git -C "$d" config user.name "tick fixtures"
  git -C "$d" config user.email "fixtures@example.invalid"
  git -C "$d" config commit.gpgsign false

  write_tasks "$d/$rel"
  printf 'keep\n' >"$d/sub/.keep"
  git -C "$d" add -A
  git -C "$d" commit -qm initial

  # Stub make, outside the repo like the verdict: exits $STUB_MAKE_EXIT, and
  # logs its arguments so a case can tell whether tick.sh ran the gate at all.
  # Inside the repo it would be an untracked file, which a stamped project's
  # real `make check` refuses to run over.
  cat >"$d.bin/make" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >>"$STUB_MAKE_LOG"
exit "${STUB_MAKE_EXIT:-0}"
EOF
  chmod +x "$d.bin/make"

  # Lives outside the repo so it is never an untracked file in the tree.
  cat >"$d.verdict" <<'EOF'
coverage: Enqueued message survives restart => TestEnqueueIsDurableAcrossReopen in internal/outbox/outbox_test.go
coverage: Send returns a stable id => TestSendReturnsID in internal/whatsapp/whatsapp_test.go
weakened_or_deleted: none
out_of_scope: internal/whatsapp/whatsapp.go
EOF
}

# run <dir> <make exit> <args...>: runs tick.sh from <dir>, PATH-stubbed.
# Sets $out, $got.
run() {
  rd=$1
  mk=$2
  shift 2
  : >"$tmp/make.log"
  out=$(cd "$rd" && PATH="$d.bin:$PATH" STUB_MAKE_EXIT="$mk" STUB_MAKE_LOG="$tmp/make.log" \
    sh "$script" "$@" 2>&1)
  got=$?
}

fail() {
  printf 'FAIL %s: %s\n%s\n' "$label" "$1" "$out" >&2
  failed=$((failed + 1))
}

# refuses <label> <dir> <make exit> <needle> <args...>
#
# Asserts: non-zero exit, a `tick:` line containing <needle>, tasks.md
# byte-identical, and no new commit.
refuses() {
  label=$1
  d=$2
  mk=$3
  needle=$4
  shift 4
  ran=$((ran + 1))
  rejections=$((rejections + 1))

  if [ -f "$d/$rel" ]; then before=$(digest "$d/$rel"); else before=ABSENT; fi
  head_before=$(git -C "$d" rev-parse HEAD)

  run "$d" "$mk" "$@"

  if [ -f "$d/$rel" ]; then after=$(digest "$d/$rel"); else after=ABSENT; fi
  head_after=$(git -C "$d" rev-parse HEAD)

  if [ "$got" -eq 0 ]; then
    fail "expected a refusal, got exit 0"
    return
  fi
  case $out in
  *"tick: "*"$needle"*) ;;
  *)
    fail "exit $got was right but no 'tick:' line said \"$needle\""
    return
    ;;
  esac
  if [ "$before" != "$after" ]; then
    fail "refused, but tasks.md changed ($before -> $after)"
    return
  fi
  if [ "$head_before" != "$head_after" ]; then
    fail "refused, but HEAD moved"
    return
  fi
  printf 'ok   %s\n' "$label"
}

# expected_after <N>: tasks.md as it must read once group N alone is ticked.
expected_after() {
  write_tasks "$tmp/expected"
  awk -v h="## $1." '
    /^## / { g = (index($0, h) == 1) }
    g { sub(/- \[ \]/, "- [x]") }
    { print }
  ' "$tmp/expected"
}

# ticks <label> <dir> <run-from> <N> <args...>
#
# Asserts: exit 0, make check ran, tasks.md is exactly the original with
# group N's boxes (and only group N's) flipped, and HEAD is a new commit
# `tick: demo group N` touching tasks.md and nothing else.
ticks() {
  label=$1
  d=$2
  from=$3
  grp=$4
  shift 4
  ran=$((ran + 1))
  head_before=$(git -C "$d" rev-parse HEAD)

  run "$from" 0 "$@"

  if [ "$got" -ne 0 ]; then
    fail "expected exit 0, got $got"
    return
  fi
  if ! grep -qx 'check' "$tmp/make.log"; then
    fail "exited 0 without ever running 'make check'"
    return
  fi
  expected_after "$grp" >"$tmp/want"
  if ! cmp -s "$tmp/want" "$d/$rel"; then
    printf 'FAIL %s: tasks.md is not exactly group %s ticked:\n' "$label" "$grp" >&2
    diff "$tmp/want" "$d/$rel" >&2
    failed=$((failed + 1))
    return
  fi
  if [ "$(git -C "$d" rev-parse HEAD~1)" != "$head_before" ]; then
    fail "HEAD is not exactly one commit past where it was"
    return
  fi
  subject=$(git -C "$d" log -1 --format=%s)
  if [ "$subject" != "tick: $change group $grp" ]; then
    fail "commit subject is '$subject'"
    return
  fi
  files=$(git -C "$d" show --name-only --format= HEAD)
  if [ "$files" != "$rel" ]; then
    fail "tick commit touched more than tasks.md: $files"
    return
  fi
  if ! git -C "$d" diff --quiet HEAD -- "$rel"; then
    fail "tasks.md still differs from HEAD after the commit"
    return
  fi
  printf 'ok   %s\n' "$label"
}

# --- INV-6, the tick half: a red make check does not tick ---------------------

d="$tmp/check-red"
mkrepo "$d"
refuses "check red: no tick, non-zero exit (INV-6)" "$d" 2 "make check exited 2" \
  "$change" 1 assertion - "$d.verdict"

# --- INV-4: red (build) with a surviving mutant does not tick ------------------

d="$tmp/mutant"
mkrepo "$d"
refuses "build with mutate non-zero: no tick (INV-4)" "$d" 0 "make mutate exited 1" \
  "$change" 1 build 1 "$d.verdict"

d="$tmp/mutate-dash"
mkrepo "$d"
refuses "build with a non-integer mutate exit: no tick" "$d" 0 "must be an integer" \
  "$change" 1 build - "$d.verdict"

# --- INV-10: the reviewer's verdict gates the tick ------------------------------

d="$tmp/cov-none"
mkrepo "$d"
cat >"$d.verdict" <<'EOF'
coverage: Enqueued message survives restart => none
coverage: Send returns a stable id => TestSendReturnsID in internal/whatsapp/whatsapp_test.go
weakened_or_deleted: none
out_of_scope: none
EOF
refuses "verdict coverage none: no tick (INV-10)" "$d" 0 \
  'no covering test for scenario "Enqueued message survives restart"' \
  "$change" 1 assertion - "$d.verdict"

d="$tmp/weakened"
mkrepo "$d"
cat >"$d.verdict" <<'EOF'
coverage: Enqueued message survives restart => TestEnqueueIsDurableAcrossReopen in internal/outbox/outbox_test.go
weakened_or_deleted: TestSendParsesConversationAndCallsSendMessage in internal/whatsapp/whatsapp_test.go — body assertion cut to a nil check
out_of_scope: none
EOF
refuses "verdict reports a weakened test: no tick (INV-10)" "$d" 0 \
  "weakened or deleted test: TestSendParsesConversationAndCallsSendMessage" \
  "$change" 1 assertion - "$d.verdict"

d="$tmp/deleted"
mkrepo "$d"
cat >"$d.verdict" <<'EOF'
coverage: Send returns a stable id => TestSendReturnsID in internal/whatsapp/whatsapp_test.go
weakened_or_deleted: TestEnqueueIsDurableAcrossReopen deleted from internal/outbox/outbox_test.go
out_of_scope: none
EOF
refuses "verdict reports a deleted test: no tick (INV-10)" "$d" 0 \
  "weakened or deleted test: TestEnqueueIsDurableAcrossReopen deleted" \
  "$change" 1 assertion - "$d.verdict"

# --- the verdict fails closed --------------------------------------------------

d="$tmp/no-verdict"
mkrepo "$d"
refuses "fail closed: missing verdict file" "$d" 0 "missing or unreadable" \
  "$change" 1 assertion - "$d.nonexistent"

d="$tmp/no-coverage"
mkrepo "$d"
printf 'weakened_or_deleted: none\nout_of_scope: none\n' >"$d.verdict"
refuses "fail closed: zero coverage lines" "$d" 0 "no coverage: lines" \
  "$change" 1 assertion - "$d.verdict"

d="$tmp/no-wod"
mkrepo "$d"
printf 'coverage: A => TestA in a_test.go\nout_of_scope: none\n' >"$d.verdict"
refuses "fail closed: no weakened_or_deleted line" "$d" 0 "no weakened_or_deleted: line" \
  "$change" 1 assertion - "$d.verdict"

d="$tmp/no-arrow"
mkrepo "$d"
printf 'coverage: A TestA in a_test.go\nweakened_or_deleted: none\n' >"$d.verdict"
refuses "fail closed: a coverage line with no =>" "$d" 0 'has no "=>"' \
  "$change" 1 assertion - "$d.verdict"

# --- arguments and tasks.md ------------------------------------------------------

d="$tmp/bad-kind"
mkrepo "$d"
refuses "bad red kind" "$d" 0 "red kind must be" \
  "$change" 1 compile 0 "$d.verdict"

d="$tmp/no-tasks"
mkrepo "$d"
refuses "tasks.md missing" "$d" 0 "does not exist" \
  other-change 1 assertion - "$d.verdict"

d="$tmp/no-heading"
mkrepo "$d"
refuses "no ## N. heading" "$d" 0 "no '## 3.' heading" \
  "$change" 3 assertion - "$d.verdict"

# Only `## 10.` and `## 11.` exist; a prefix match of "## 1" would find a
# group 1 that is not there.
d="$tmp/prefix-heading"
mkrepo "$d"
sed -e 's/^## 1\. Outbox/## 11. Outbox/' -e 's/^## 2\. /## 12. /' "$d/$rel" >"$tmp/t" && cat "$tmp/t" >"$d/$rel"
git -C "$d" commit -qam "only groups 10 and up"
refuses "## 1. does not match ## 10. or ## 11." "$d" 0 "no '## 1.' heading" \
  "$change" 1 assertion - "$d.verdict"

d="$tmp/nothing-to-tick"
mkrepo "$d"
sed 's/^- \[ \] 2\.2/- [x] 2.2/' "$d/$rel" >"$tmp/t" && cat "$tmp/t" >"$d/$rel"
git -C "$d" commit -qam "group 2 done"
refuses "group with no unchecked boxes" "$d" 0 "no unchecked boxes" \
  "$change" 2 assertion - "$d.verdict"

d="$tmp/dirty-tasks"
mkrepo "$d"
printf '\nan unrelated note\n' >>"$d/$rel"
refuses "tasks.md with uncommitted changes" "$d" 0 "uncommitted changes" \
  "$change" 1 assertion - "$d.verdict"

# The commit itself fails: tasks.md must be put back, or a non-zero exit would
# no longer mean an untouched file.
d="$tmp/commit-fails"
mkrepo "$d"
printf '#!/bin/sh\nexit 1\n' >"$d/.git/hooks/pre-commit"
chmod +x "$d/.git/hooks/pre-commit"
refuses "a failing git commit leaves tasks.md as it was" "$d" 0 "git commit failed" \
  "$change" 1 assertion - "$d.verdict"
ran=$((ran + 1))
if [ -n "$(git -C "$d" status --porcelain)" ]; then
  printf 'FAIL %s\n%s\n' "failed commit leaves a clean index and tree" "$(git -C "$d" status --porcelain)" >&2
  failed=$((failed + 1))
else
  printf 'ok   %s\n' "failed commit leaves a clean index and tree"
fi

# Cheap refusals come before the expensive one: a bad verdict never runs
# `make check`.
ran=$((ran + 1))
d="$tmp/order"
mkrepo "$d"
printf 'weakened_or_deleted: none\n' >"$d.verdict"
run "$d" 0 "$change" 1 assertion - "$d.verdict"
if [ "$got" -ne 0 ] && [ ! -s "$tmp/make.log" ]; then
  printf 'ok   %s\n' "a verdict refusal does not run make check"
else
  printf 'FAIL %s: exit %s, make log:\n%s\n' "a verdict refusal does not run make check" "$got" "$(cat "$tmp/make.log")" >&2
  failed=$((failed + 1))
fi

# --- all green: exactly group N is ticked, and committed -------------------------

d="$tmp/green-build"
mkrepo "$d"
ticks "all green (build, mutate 0): only group 1 ticked, not group 10" "$d" "$d" 1 \
  "$change" 1 build 0 "$d.verdict"

d="$tmp/green-assertion"
mkrepo "$d"
ticks "all green (assertion, mutate -): only group 10 ticked, not group 1" "$d" "$d" 10 \
  "$change" 10 assertion - "$d.verdict"

# Run from a subdirectory with a relative verdict path, and with something
# else staged that must stay out of the tick commit.
d="$tmp/green-subdir"
mkrepo "$d"
cp "$d.verdict" "$d/sub/verdict.txt"
git -C "$d" add sub/verdict.txt
printf 'staged\n' >"$d/other.txt"
git -C "$d" add other.txt
ticks "from a subdirectory, relative verdict, other staged files left out" "$d" "$d/sub" 2 \
  "$change" 2 assertion - verdict.txt
ran=$((ran + 1))
if [ "$(git -C "$d" diff --cached --name-only)" = "$(printf 'other.txt\nsub/verdict.txt')" ]; then
  printf 'ok   %s\n' "other staged files are still staged afterwards"
else
  printf 'FAIL %s: staged is now:\n%s\n' "other staged files are still staged afterwards" \
    "$(git -C "$d" diff --cached --name-only)" >&2
  failed=$((failed + 1))
fi

# -----------------------------------------------------------------------------

if [ "$failed" -ne 0 ]; then
  printf '\n%s of %s fixtures failed\n' "$failed" "$ran" >&2
  exit 1
fi

printf '\n%s fixtures pass, %s of them cases tick.sh must refuse\n' "$ran" "$rejections"
