#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Installs the module into a staging prefix and runs the contract test against
# it through QML_IMPORT_PATH. Proves that the package, not the checkout, works.

set -euo pipefail

cd "$(dirname "$0")/.."

stage=$(mktemp -d)
build=$(mktemp -d)
trap 'rm -rf "$stage" "$build"' EXIT

cmake -S . -B "$build" -DCMAKE_INSTALL_PREFIX=/usr >/dev/null
DESTDIR="$stage" cmake --install "$build" >/dev/null

module="$stage/usr/lib/qt6/qml/Caelestia/Palette"
for file in qmldir CaelestiaPalette.qml PaletteMath.qml; do
    if [ ! -f "$module/$file" ]; then
        echo "FAIL missing $module/$file"
        exit 1
    fi
done
echo "PASS installed qmldir, CaelestiaPalette.qml, PaletteMath.qml"

out="$stage/contract.log"
QML_IMPORT_PATH="$stage/usr/lib/qt6/qml" CAELESTIA_PALETTE_SCHEME="$PWD/tests/fixtures/scheme-dark.json" qs -p tests/contract --no-color >"$out" 2>&1 &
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
    exit 1
}
grep -q 'TESTS PASSED' "$out"
