#!/bin/sh
# `go test` output when the test package will not compile without the change —
# the commonest case for "a new function plus its new test", and the reason a
# `--- FAIL` line cannot be required. Reported as the weaker red (build).
cat <<'OUT'
# example.com/x [example.com/x.test]
x/thing_test.go:9:5: undefined: Added
FAIL	example.com/x [build failed]
OUT
exit 1
