#!/bin/sh
# Stands in for `go test` and reports a PASS against the pre-change tree: the
# test would have passed without the change, so it is not evidence of
# anything and redgreen must exit non-zero.
echo "ok   example.com/x	0.002s"
exit 0
