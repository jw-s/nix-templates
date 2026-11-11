#!/bin/sh
# `go test` output for a test that built and whose assertion failed — the
# strong red. Recorded strings, not a real compiler: see the plan's Notes on
# the residual risk this leaves.
cat <<'OUT'
--- FAIL: TestAdded (0.00s)
    thing_test.go:9: got "", want "new"
FAIL
FAIL	example.com/x	0.003s
FAIL
OUT
exit 1
