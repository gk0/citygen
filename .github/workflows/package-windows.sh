#!/usr/bin/env bash
# Run from the repository root with the clean Windows runtime and archive label.
set -euo pipefail

runtime=${1:?expected Windows runtime directory}
label=${2:?expected version or branch and commit}
[[ $label =~ ^[a-zA-Z0-9._-]+$ ]] || { echo "Invalid archive label: $label" >&2; exit 1; }

name="citygen-$label"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/$name"
shopt -s nocaseglob
cp "$runtime"/citygen.exe "$runtime"/*.dll LICENSE "$work/$name/"
cp -r "$runtime/Media" "$work/$name/"

(
    cd "$work/$name"
    for file in OgreMain.dll RenderSystem_GL.dll Plugin_CgProgramManager.dll \
                Plugin_OctreeSceneManager.dll cg.dll Media/resources.cfg; do
        [[ -s $file ]] || { echo "Missing runtime file: $file" >&2; exit 1; }
    done
    [[ ! -e opengl32.dll ]] || { echo "Unexpected software OpenGL driver" >&2; exit 1; }
    cd ..
    7z a -tzip "$name.zip" "$name" >/dev/null
    7z t "$name.zip"
)
mv "$work/$name.zip" .
