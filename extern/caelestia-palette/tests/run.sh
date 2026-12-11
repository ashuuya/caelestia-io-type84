#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

set -euo pipefail

cd "$(dirname "$0")/.."

run_case() {
    local mode="$1" fixture="$2" failure="${3:-}" invalid="${4:-}"
    local tmp out path pid i
    tmp=$(mktemp -d)
    out="$tmp/out.log"
    if [ -n "$failure" ] && [ "$invalid" = "2" ]; then
        printf '%s' '{ "mode": "dark", "colours": { "primary": "zzzzzz" } }' >"$tmp/scheme.json"
        path="$tmp/scheme.json"
    elif [ -n "$failure" ] && [ -n "$invalid" ]; then
        printf '%s' '{ "colours": ' >"$tmp/scheme.json"
        path="$tmp/scheme.json"
    elif [ -n "$failure" ]; then
        path="$tmp/absent.json"
    else
        cp "$fixture" "$tmp/scheme.json"
        path="$tmp/scheme.json"
    fi

    printf '%s' "$PWD/tests/fixtures/wallpaper-black.png" >"$tmp/wallpaper.txt"

    CAELESTIA_PALETTE_SCHEME="$path" CAELESTIA_PALETTE_MODE="$mode" CAELESTIA_PALETTE_FAILURE="$failure" CAELESTIA_PALETTE_WALLPAPER="$tmp/wallpaper.txt" qs -p tests/run --no-color >"$out" 2>&1 &
    pid=$!

    for i in $(seq 1 300); do
        grep -qE 'TESTS (PASSED|FAILED)' "$out" && break
        sleep 0.05
    done

    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true

    grep -E 'PASS |FAIL |TESTS ' "$out" || {
        echo "no test output:"
        cat "$out"
        rm -rf "$tmp"
        return 1
    }
    grep -q 'TESTS PASSED' "$out"
    rm -rf "$tmp"
}

run_case dark tests/fixtures/scheme-dark.json
run_case light tests/fixtures/scheme-light.json
run_case "" "" "missing scheme"
run_case "" "" "invalid JSON" 1
run_case "" "" "bad colour" 2
echo "ALL SUITES PASSED"
