#!/usr/bin/env bash
# Headless smoke test for citygen on Windows (native MSYS2 CI runner).
# No Xvfb needed: the runner has a desktop session. GL comes from a Mesa3D
# llvmpipe opengl32.dll staged next to the exe (runner GPUs only offer
# GDI Generic GL 1.1, which fails OGRE's vertex-program capability check).
# Usage: .github/workflows/smoke-test-windows.sh <runtime-dir>
set -euo pipefail

RUNTIME_DIR="${1:?usage: .github/workflows/smoke-test-windows.sh <runtime-dir>}"
cd "$RUNTIME_DIR"

rm -f citygen.log

# The app is a GUI event loop: it never exits on its own, so timeout(1)
# terminates it. 124 = killed by timeout = the loop ran without crashing.
# Keep the MSYS2 toolchain off the application's DLL search path.
system_root=$(cygpath -W)
set +e
PATH="$system_root/System32:$system_root" GALLIUM_DRIVER=llvmpipe /usr/bin/timeout 90 ./citygen.exe
code=$?
set -e

echo "citygen exit code: $code (124 = terminated by timeout, expected)"

if [ "$code" -ne 124 ]; then
    echo "FAIL: citygen exited before the timeout"
    tail -30 citygen.log || true
    # msys2 ldd resolves PE imports; missing DLLs show as "not found"
    for f in ./citygen.exe ./OgreMain.dll ./RenderSystem_GL.dll \
             ./Plugin_OctreeSceneManager.dll ./Plugin_CgProgramManager.dll; do
        [ -f "$f" ] || continue
        ldd "$f" 2>/dev/null | grep -i "not found" || true
    done
    if [ "$code" -eq 139 ] && command -v gdb >/dev/null; then
        echo "Retrying under GDB to capture the segmentation fault"
        # Keep the first run's log intact when citygen reopens citygen.log.
        if [ -f citygen.log ]; then mv citygen.log citygen-first-run.log; fi
        GALLIUM_DRIVER=llvmpipe timeout -k 5 90 gdb -nx -batch \
            -ex run -ex bt -ex "info sharedlibrary" --args ./citygen.exe || true
    fi
    exit 1
fi

grep -q "Installing plugin: Cg Program Manager" citygen.log \
    || { echo "FAIL: Cg Program Manager plugin was not installed"; tail -30 citygen.log; exit 1; }

grep -q "Finished parsing scripts for resource group General" citygen.log \
    || { echo "FAIL: material scripts were not parsed"; tail -30 citygen.log; exit 1; }

# WorldFrame logs the depth state only after rendering non-empty geometry.
depth=$(sed -n 's/.*GL depth state: bits=\([0-9][0-9]*\).*/\1/p' citygen.log)
if [[ ! $depth =~ ^[0-9]+$ ]] || (( depth < 16 )); then
    echo "FAIL: expected rendered geometry with at least 16 depth bits, got ${depth:-no reading}"
    exit 1
fi

if grep -qE "Unhandled unknown exception|OGRE EXCEPTION" citygen.log; then
    echo "FAIL: exceptions in Ogre log"
    grep -E "Unhandled unknown exception|OGRE EXCEPTION" citygen.log | head -5
    exit 1
fi

echo "SMOKE TEST PASSED"
