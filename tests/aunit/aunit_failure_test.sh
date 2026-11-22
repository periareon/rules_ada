#!/usr/bin/env bash
# Runs an AUnit suite with a failing assertion and checks that the runner
# exits non-zero and names the failing routine.

set -uo pipefail

output="$("$1" 2>&1)"
status=$?

echo "${output}"

if [[ "${status}" -eq 0 ]]; then
    echo "FAIL: expected a non-zero exit status from the failing suite" >&2
    exit 1
fi

if ! grep -q "expected failure: 2 + 2 /= 5" <<<"${output}"; then
    echo "FAIL: the failing assertion's message is missing from the report" >&2
    exit 1
fi

echo "PASS: the failing suite exited ${status} and reported the assertion"
