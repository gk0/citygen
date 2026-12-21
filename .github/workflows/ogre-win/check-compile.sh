#!/usr/bin/env bash
# Run from the repository root. Compile Windows objects without linking
# Debian's MinGW runtime against MSYS2 UCRT64 static libraries.
# Set JOBS to override the number of CPUs available inside Docker.
set -euo pipefail
dir=.github/workflows/ogre-win
image=${CROSS_IMAGE:-citygen-check}
if [[ -z ${CROSS_IMAGE:-} ]]; then
    docker build --target toolchain -f "$dir/Dockerfile.cross" -t "$image" "$dir"
fi

# Use the same OGRE source as the Windows workflow.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ogre=${OGRE_ARCHIVE:-$work/ogre.tar.bz2}
if [[ -z ${OGRE_ARCHIVE:-} ]]; then
    curl -fsSL "$(awk '/^  OGRE_URL:/ {print $2}' .github/workflows/windows.yml)" -o "$ogre"
fi
echo "$(awk '/^  OGRE_SHA256:/ {print $2}' .github/workflows/windows.yml)  $ogre" | sha256sum -c -
mkdir "$work/ogre"
tar -xjf "$ogre" -C "$work/ogre" --strip-components=1
for p in "$dir"/patches/*.patch; do patch -s -p1 -d "$work/ogre" < "$p"; done

# Resolve the current packages from pacman's index, not the mirror's
# directory listing, which also includes superseded releases.
repo=https://repo.msys2.org/mingw/ucrt64
curl -fsSL "$repo/ucrt64.db" -o "$work/index"
for dep in boost wxwidgets3.2-{common,msw,msw-libs}; do
    tar -xOf "$work/index" --wildcards "mingw-w64-ucrt-x86_64-$dep-[0-9]*/desc" > "$work/desc"
    file=$(awk '/^%FILENAME%$/ {getline; print}' "$work/desc")
    sha=$(awk '/^%SHA256SUM%$/ {getline; print}' "$work/desc")
    echo "Fetching $file"
    curl -fsSL "$repo/$file" -o "$work/pkg"
    echo "$sha  $work/pkg" | sha256sum -c -
    tar -xf "$work/pkg" -C "$work" ucrt64
done

docker run --rm --network none -v "$PWD:/src:ro" -v "$work:/deps:ro" \
    "$image" bash -euc '
    cmake -S /src -B /build -G Ninja -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_SYSTEM_NAME=Windows -DCMAKE_CXX_COMPILER=x86_64-w64-mingw32-g++-posix \
        -DOGRE_HOME=/deps/ogre -DOGRE_WIN_BUILD=/build -DMSYS2_PREFIX=/deps/ucrt64
    cd /build
    mapfile -t objects < <(ninja -t targets all | sed -n "s/^\\(CMakeFiles\/.*\\.cpp.obj\\):.*/\\1/p")
    test "${#objects[@]}" -gt 0
    jobs=${1:-$(nproc)}
    echo "Compiling ${#objects[@]} Windows objects with $jobs parallel jobs"
    ninja -j "$jobs" "${objects[@]}"
' bash "${JOBS:-}"
