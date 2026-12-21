#!/usr/bin/env bash
# Headless smoke test for citygen.
# Usage: .github/workflows/smoke-test.sh <runtime-dir> [executable]
# Check for a clean failure without GLX and a usable depth buffer with GLX.
set -euo pipefail

RUNTIME_DIR="${1:?usage: .github/workflows/smoke-test.sh <runtime-dir>}"
cd "$RUNTIME_DIR"

app=${2:-./citygen}

# wxApp returns a nonzero status when OnInit declines to start.
code=0
output=$(GDK_BACKEND=x11 xvfb-run -a -s "-screen 0 1280x1024x24 -extension GLX" \
    timeout 10 "$app" 2>&1) || code=$?
if [[ $code != 255 || $output != *"GLX is unavailable"* ]]; then
    echo "FAIL: expected a clear startup error without GLX (exit $code)"
    echo "$output"
    exit 1
fi

# The app is a GUI event loop: it never exits on its own, so timeout(1)
# terminates it. 124 = killed by timeout = the loop ran without crashing.
set +e
GDK_BACKEND=x11 xvfb-run -a -s "-screen 0 1280x1024x24" timeout 45 "$app" 2>&1 | tee smoke.log
code=$?
set -e

echo "citygen exit code: $code (124 = terminated by timeout, expected)"

if [ "$code" -ne 124 ] && [ "$code" -ne 0 ]; then
    echo "FAIL: citygen exited abnormally before the timeout"
    tail -30 smoke.log || true
    exit 1
fi

grep -q "Installing plugin: Cg Program Manager" smoke.log \
    || { echo "FAIL: Cg Program Manager plugin was not installed"; tail -30 smoke.log; exit 1; }

grep -q "Finished parsing scripts for resource group General" smoke.log \
    || { echo "FAIL: material scripts were not parsed"; tail -30 smoke.log; exit 1; }

depth=$(sed -n 's/.*GL depth state: bits=\([0-9][0-9]*\).*/\1/p' smoke.log)
if [[ ! $depth =~ ^[0-9]+$ ]] || (( depth < 16 )); then
    echo "FAIL: expected rendered geometry with at least 16 depth bits, got ${depth:-no reading}"
    exit 1
fi

if grep -qE "Unhandled unknown exception|OGRE EXCEPTION" smoke.log; then
    echo "FAIL: exceptions in Ogre log"
    grep -E "Unhandled unknown exception|OGRE EXCEPTION" smoke.log | head -5
    exit 1
fi

echo "SMOKE TEST PASSED"
