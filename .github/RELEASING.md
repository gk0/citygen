# Citygen downloads

Every branch push builds both packages. Sign in to GitHub and open **Actions**,
choose **CI** for Linux or **windows** for Windows, then open the run for your
commit. Downloads appear under **Artifacts** for 14 days after a successful build.

For example, branch `feature/roads` at commit `abc1234` produces
`citygen-feature-roads-abc1234-x86_64.AppImage` and `citygen-feature-roads-abc1234.zip`.
Branch builds do not publish releases.

## Linux x86-64

Download the AppImage and make it executable. For version 1.0, run

```sh
chmod +x citygen-1.0-x86_64.AppImage
./citygen-1.0-x86_64.AppImage
```

The AppImage bundles OGRE, Cg, wxWidgets and the media. It expects a Debian 13
compatible desktop with GTK 3, X11 or XWayland, and a working OpenGL driver.
If FUSE is unavailable, run `./citygen-1.0-x86_64.AppImage --appimage-extract-and-run`.

## Windows x64

Extract the entire ZIP and run `citygen.exe` inside the extracted folder.
Keep the DLLs and `Media/` alongside it.

## Publishing a GitHub Release

Tag the commit you want to ship after the release workflow is included in it.
For example, to publish version 1.0 from the current commit, run

```sh
git tag -a 1.0 -m "Citygen 1.0"
git push origin refs/tags/1.0
```

Pushing a new tag like `1.0`, `1.0.1`, `v1.0` or `v1.0.1` starts the Release workflow.
After both builds and smoke tests pass, it creates a GitHub Release with generated
notes and attaches the AppImage and Windows ZIP. The optional `v` is removed
from file and folder names. Prerelease tags are ignored.

## Preview packages locally

Build and test the AppImage in Docker, then copy it to the current directory.

```sh
docker build --target smoke -t citygen-smoke .
cid=$(docker create citygen-smoke)
docker cp "$cid":/tmp/citygen-x86_64.AppImage .
docker rm "$cid"
```

With 7-Zip and a staged Windows runtime, run
`bash .github/workflows/package-windows.sh build/runtime 1.0`
to create `citygen-1.0.zip` locally.
