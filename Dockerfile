# syntax=docker/dockerfile:1
###############################################################################
# Reproducible build for citygen (wxWidgets 3.2 + OGRE 1.6.5 + Cg shaders)
#
# Targets:
#   build — installs deps, builds OGRE 1.6.5 from the pinned official tarball,
#           builds citygen, packages /out/citygen-x86_64.AppImage
#   smoke — build + headless run of citygen under Xvfb/llvmpipe, checks the
#           Ogre log for the Cg plugin and clean script parsing
#
# Local:  docker build --target build -t citygen-build .
#         docker build --target smoke -t citygen-smoke .
# CI:     .github/workflows/ci.yml (same targets, GHA layer cache)
###############################################################################

# Keep GTK, X11, the graphics driver and base system libraries on the host.
FROM debian:trixie AS desktop
RUN apt-get update \
 && apt-get install -y --no-install-recommends libgtk-3-0t64 libgl1 libglx-mesa0 libgl1-mesa-dri \
 && rm -rf /var/lib/apt/lists/* \
 && ldconfig -p | awk '/ => / {print $1}' > /system-libs

FROM debian:trixie AS build

ARG OGRE_URL="https://downloads.sourceforge.net/project/ogre/ogre/1.6.5/ogre-v1-6-5.tar.bz2"
ARG OGRE_SHA256="7fc0e948679c1c1f10751756d267a41d0e3395a6520a23f7853a0ae39a1281f5"
ENV OGRE_PREFIX=/opt/ogre165

# trixie: enable non-free for nvidia-cg-toolkit (Cg Program Manager plugin)
RUN sed -i 's/^Components:.*/Components: main contrib non-free non-free-firmware/' \
        /etc/apt/sources.list.d/debian.sources \
 && apt-get update \
 && apt-get install -y --no-install-recommends \
        build-essential \
        cmake \
        pkg-config \
        curl \
        bzip2 \
        ca-certificates \
        libfreetype-dev \
        libzzip-dev \
        libfreeimage-dev \
        libboost-dev \
        libx11-dev \
        libxext-dev \
        libxrandr-dev \
        libxt-dev \
        libxaw7-dev \
        libxxf86vm-dev \
        libgl1-mesa-dev \
        libglu1-mesa-dev \
        nvidia-cg-toolkit \
        libwxgtk3.2-dev \
        libgtk-3-dev \
        libboost-filesystem-dev \
        libboost-system-dev \
        xvfb \
        libgl1-mesa-dri \
        libglx-mesa0 \
 && rm -rf /var/lib/apt/lists/*

# Ogre 1.6.5 detects FreeType exclusively via freetype-config, which modern
# Debian no longer ships - shim it onto pkg-config
RUN printf '#!/bin/sh\ncase "$1" in\n  --version) exec pkg-config --modversion freetype2 ;;\n  *) exec pkg-config "$@" freetype2 ;;\nesac\n' \
        > /usr/local/bin/freetype-config \
 && chmod +x /usr/local/bin/freetype-config

# --- OGRE 1.6.5 (autotools, pinned tarball, std allocator to match citygen) ---
RUN curl -fsSL -o /tmp/ogre.tar.bz2 "${OGRE_URL}" \
 && echo "${OGRE_SHA256}  /tmp/ogre.tar.bz2" | sha256sum -c - \
 && mkdir /tmp/ogre-src \
 && tar -xjf /tmp/ogre.tar.bz2 -C /tmp/ogre-src --strip-components=1 \
 && cd /tmp/ogre-src \
 && ./configure --prefix="${OGRE_PREFIX}" --with-allocator=std --disable-ogre-demos \
        CXXFLAGS="-O2 -std=gnu++98 -include stddef.h -DXTSTRINGDEFINES" \
 && make -j"$(nproc)" \
 && make install \
 && rm -rf /tmp/ogre-src /tmp/ogre.tar.bz2

# Pin the AppImage runtime separately so appimagetool never fetches a moving release.
RUN curl -fsSL https://github.com/AppImage/appimagetool/releases/download/1.9.1/appimagetool-x86_64.AppImage -o /usr/local/bin/appimagetool \
 && echo "ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0  /usr/local/bin/appimagetool" | sha256sum -c - \
 && chmod +x /usr/local/bin/appimagetool \
 && curl -fsSL https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64 -o /tmp/runtime-x86_64 \
 && echo "2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d  /tmp/runtime-x86_64" | sha256sum -c -

RUN apt-get update && apt-get install -y --no-install-recommends patchelf desktop-file-utils file \
 && rm -rf /var/lib/apt/lists/*

# --- citygen ---
WORKDIR /src
COPY . /src
RUN cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DOGRE_HOME="${OGRE_PREFIX}" \
 && cmake --build build -j"$(nproc)"

# Package the same AppImage that CI uploads, including plugin dependencies.
COPY --from=desktop /system-libs /system-libs
RUN bash .github/workflows/package-linux.sh build/runtime /out /system-libs

# Run without FUSE on a clean desktop with no OGRE, Cg or build tools.
FROM desktop AS smoke
RUN apt-get update && apt-get install -y --no-install-recommends xvfb xauth \
 && rm -rf /var/lib/apt/lists/*
COPY --from=build /out/citygen-x86_64.AppImage /tmp/
COPY .github/workflows/smoke-test.sh /tmp/
RUN APPIMAGE_EXTRACT_AND_RUN=1 bash /tmp/smoke-test.sh /tmp ./citygen-x86_64.AppImage
