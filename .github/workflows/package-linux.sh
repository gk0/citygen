#!/usr/bin/env bash
# Package the Linux runtime against the desktop library list from Docker.
set -euo pipefail

runtime=$1
out=$2
system_libs=$3
mkdir -p "$out/citygen"
cp .github/appimage/{AppRun,citygen.desktop} LICENSE "$out/citygen/"
cp mondrian.xpm "$out/citygen/citygen.xpm"
cp -a "$runtime/." "$out/citygen/"
cd "$out/citygen"

# OGRE loads its plugins dynamically, so inspecting the executable alone misses Cg.
ldd ./citygen ./*.so | awk '
    NR == FNR { system_lib[$1] = 1; next }
    /=> not found/ { print "Missing dependency: " $1 > "/dev/stderr"; exit 1 }
    $2 == "=>" && !($1 in system_lib) { print $1, $3 }
' "$system_libs" - | sort -u | while read -r name path; do
    [[ -e "$name" ]] || cp -L "$path" "$name"
done

# RUNPATH applies only to direct dependencies. Plugins and bundled libraries
# must also find their dependencies beside the executable.
for lib in ./*.so ./*.so.*; do
    patchelf --set-rpath '$ORIGIN' "$lib"
done

cd ..
ARCH=x86_64 appimagetool --appimage-extract-and-run --runtime-file /tmp/runtime-x86_64 \
    citygen citygen-x86_64.AppImage
