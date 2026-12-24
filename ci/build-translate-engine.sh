#!/bin/sh
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
#
# Builds the translation engine for aarch64 into translate/prebuilt/, for
# the RPM build (ci/build-rpm.sh, rpm/parrotfish-keyboard.spec):
#   sdk: in the Sailfish SDK Docker image, as the RPMs are built: the
#        engine's static libraries in translate/prebuilt/prefix (the helper
#        is linked with them in the RPM build) and their notices in
#        translate/prebuilt/licenses.
#   zig: on a plain Linux PC (x86-64), cross-built with zig for glibc 2.28:
#        the finished, stripped helper in translate/prebuilt/bin (installed
#        as it is by the RPM build) and the notices in
#        translate/prebuilt/licenses. The fallback, if the SDK route breaks.
#
#   ci/build-translate-engine.sh <sdk|zig> [Sailfish OS release, default 5.1.0.11]
set -eu

method=${1:?usage: ci/build-translate-engine.sh <sdk|zig> [release]}
release=${2:-5.1.0.11}

cd "$(dirname "$0")/.."
out=translate/prebuilt
translate/fetch-deps.sh
rm -rf "$out"
mkdir -p "$out"

case $method in
sdk)
    # As ci/build-rpm.sh: the image runs as its own user (mersdk), so build
    # in a copy of translate/ in its home; scratchbox2 runs the target's
    # tools. Ninja: translate/build-deps.sh reads the commands from it.
    chmod 777 "$out"
    docker run --rm -v "$PWD/translate":/share:ro -v "$PWD/$out":/out \
        "coderus/sailfishos-platform-sdk-aarch64:$release" /bin/bash -euxc '
        target=SailfishOS-$0-aarch64
        mkdir -p ~/build/translate
        cd ~/build
        cp -r /share/. translate/
        rm -rf translate/prebuilt
        sb2 -t "$target" -m sdk-install -R zypper -n in cmake ninja pcre2-devel
        sb2 -t "$target" -m sdk-build sh -c "JOBS=\$(nproc) translate/build-deps.sh build-translate"
        cp -r build-translate/prefix build-translate/licenses /out/
    ' "$release"
    ;;
zig)
    # Pinned tools, in translate/deps/zig (not in the repository).
    z=$PWD/translate/deps/zig
    mkdir -p "$z/downloads" "$z/bin"
    get() { # url sha256 file
        if ! echo "$2  $z/downloads/$3" | sha256sum -c --status - 2>/dev/null; then
            curl -fsSL --retry 3 -o "$z/downloads/$3.part" "$1"
            echo "$2  $z/downloads/$3.part" | sha256sum -c --quiet -
            mv "$z/downloads/$3.part" "$z/downloads/$3"
        fi
    }
    get https://ziglang.org/download/0.13.0/zig-linux-x86_64-0.13.0.tar.xz \
        d45312e61ebcc48032b77bc4cf7fd6915c11fa16e4aad116b66c9468211230ea zig-0.13.0.tar.xz
    get https://github.com/PCRE2Project/pcre2/releases/download/pcre2-10.39/pcre2-10.39.tar.gz \
        0781bd2536ef5279b1943471fdcdbd9961a2845e1d2c9ad849b9bd98ba1a9bd4 pcre2-10.39.tar.gz
    rm -rf "$z/zig" "$z/pcre2-src" "$z/pcre2-build" "$z/pcre2"
    mkdir -p "$z/zig" "$z/pcre2-src"
    tar -xJf "$z/downloads/zig-0.13.0.tar.xz" -C "$z/zig" --strip-components=1
    tar -xzf "$z/downloads/pcre2-10.39.tar.gz" -C "$z/pcre2-src" --strip-components=1
    # The commands translate/zig-aarch64.cmake names.
    for t in cc c++ ar ranlib; do
        case $t in
            cc|c++) args="$t -target aarch64-linux-gnu.2.28" ;;
            *) args=$t ;;
        esac
        printf '#!/bin/sh\nexec "%s" %s "$@"\n' "$z/zig/zig" "$args" > "$z/bin/zig-$t"
        chmod +x "$z/bin/zig-$t"
    done
    tc=$PWD/translate/zig-aarch64.cmake

    # PCRE2 (for ssplit), static, into translate/deps/zig/pcre2: the
    # toolchain's find root.
    cmake -S "$z/pcre2-src" -B "$z/pcre2-build" -G Ninja -DCMAKE_TOOLCHAIN_FILE="$tc" \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$z/pcre2" -DCMAKE_INSTALL_LIBDIR=lib \
        -DBUILD_SHARED_LIBS=OFF -DPCRE2_BUILD_PCRE2GREP=OFF -DPCRE2_BUILD_TESTS=OFF \
        -DPCRE2_SUPPORT_JIT=OFF -DCMAKE_POSITION_INDEPENDENT_CODE=ON
    cmake --build "$z/pcre2-build" --target install

    # The engine (CMake takes the toolchain from the environment), then the
    # helper with it, linked statically with PCRE2. zig takes -march as a
    # CPU name, not armv8-a: "generic" is its plain armv8-a baseline.
    CMAKE_TOOLCHAIN_FILE=$tc ENGINE_ARCH=generic translate/build-deps.sh build-translate-zig
    cmake -S . -B build-translate-zig/helper -G Ninja -DCMAKE_TOOLCHAIN_FILE="$tc" \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_EXE_LINKER_FLAGS="-L$z/pcre2/lib" \
        -DPARROTFISH_PLUGIN=OFF -DPARROTFISH_TESTS=OFF -DPARROTFISH_TRANSLATE=ON \
        -DPARROTFISH_TRANSLATE_PREFIX="$PWD/build-translate-zig/prefix"
    cmake --build build-translate-zig/helper --target parrotfish-translate
    mkdir -p "$out/bin"
    cp build-translate-zig/helper/translate/parrotfish-translate "$out/bin/"
    cp -r build-translate-zig/licenses "$out/"
    # Linked in statically here (the SDK build uses the system's PCRE2 and
    # libstdc++): PCRE2, and zig's LLVM C++ library.
    cp "$z/pcre2-src/LICENCE" "$out/licenses/pcre2-LICENCE"
    for d in libcxx libcxxabi libunwind; do
        if [ -f "$z/zig/lib/$d/LICENSE.TXT" ]; then
            cp "$z/zig/lib/$d/LICENSE.TXT" "$out/licenses/llvm-$d-LICENSE.TXT"
        fi
    done
    file "$out/bin/parrotfish-translate" || :
    ;;
*)
    echo "unknown method $method (sdk or zig)" >&2
    exit 1
    ;;
esac
ls -lR "$out" | head -n 60
