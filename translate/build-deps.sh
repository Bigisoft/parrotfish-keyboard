#!/bin/sh
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
#
# Builds the translation engine (Bergamot and its Marian fork) from
# translate/deps/src (translate/fetch-deps.sh) into static libraries in
# BUILD_DIR/prefix, for a build with -DPARROTFISH_TRANSLATE=ON
# -DPARROTFISH_TRANSLATE_PREFIX=BUILD_DIR/prefix: lib/*.a, include/ and
# engine.cmake, which defines the target bergamot::engine with what the
# engine's own command line program (translator-cli) is compiled and linked
# with. The third-party notices to ship land in BUILD_DIR/licenses.
#   translate/build-deps.sh BUILD_DIR
# Env: JOBS (parallel jobs), ENGINE_ARCH (armv8-a, the default, for the
# phone; x86-64 for the smoke test on the PC).
set -eu

here=$(cd "$(dirname "$0")" && pwd)
B=$(mkdir -p "$1" && cd "$1" && pwd)
JOBS=${JOBS:-$(nproc)}
ENGINE_ARCH=${ENGINE_ARCH:-armv8-a}
top=$here/deps/src/translations
inf=$top/inference
bld=$B/build
pfx=$B/prefix

if [ ! -f "$inf/CMakeLists.txt" ]; then
    echo "translate/deps/src is missing: run translate/fetch-deps.sh" >&2
    exit 1
fi

# On x86 Marian takes intgemm for the 8-bit products, but for the float ones
# it wants a BLAS library (MKL, OpenBLAS) and has none without: ruy does
# them there, as it does on the phone.
case $ENGINE_ARCH in
    x86*) sgemm="-DUSE_RUY=ON -DUSE_RUY_SGEMM=ON" ;;
    *) sgemm= ;;
esac
# CMAKE_POLICY_VERSION_MINIMUM: some of the bundled projects ask for a CMake
# older than 3.5, which CMake 4 refuses.
cmake -S "$inf" -B "$bld" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DBUILD_ARCH="$ENGINE_ARCH" \
    -DUSE_MKL=OFF -DUSE_THREADS=ON -DCOMPILE_TESTS=OFF \
    -DSSPLIT_USE_INTERNAL_PCRE2=OFF -DSSPLIT_COMPILE_LIBRARY_ONLY=ON -DUSE_STATIC_LIBS=ON $sgemm
# translator-cli too: one more file, and proof that the libraries link.
cmake --build "$bld" --target bergamot-translator-source translator-cli -j "$JOBS"

rm -rf "$pfx"
mkdir -p "$pfx/lib" "$pfx/include"
find "$bld" -name '*.a' -not -path '*/CMakeFiles/*' | while read -r a; do
    if [ -e "$pfx/lib/${a##*/}" ]; then
        echo "two libraries named ${a##*/}" >&2
        exit 1
    fi
    cp "$a" "$pfx/lib/"
done

# How translator-cli is built: its compile command for the definitions,
# options and include folders, its link command for the libraries.
commands=$(ninja -C "$bld" -t commands translator-cli)
compile=$(echo "$commands" | grep -e ' -c [^ ]*translator_cli\.cpp' | tail -n 1)
link=$(echo "$commands" | tail -n 1)
if [ -z "$compile" ] || [ -z "$link" ]; then
    echo "no commands for translator-cli" >&2
    exit 1
fi

# copy_headers DIR: its headers into prefix/include, under src/ (from the
# sources) or gen/ (generated in the build); prints the copy's folder.
copy_headers() {
    [ -d "$1" ] || return 0   # named, but not there (SQLiteCpp)
    case $1 in
        "$inf"/*|"$inf") dest=$pfx/include/src${1#"$inf"} ;;
        "$bld"/*|"$bld") dest=$pfx/include/gen${1#"$bld"} ;;
        *) return 0 ;;   # the system's
    esac
    mkdir -p "$dest"
    (
        cd "$1"
        # Not ssplit's prefix data (LGPL, neither shipped nor loaded).
        find . -type f \( -name '*.h' -o -name '*.hh' -o -name '*.hpp' -o -name '*.hxx' \
            -o -name '*.inc' -o -name '*.inl' -o -name '*.ipp' \) -not -path '*/CMakeFiles/*' \
            -not -path '*/nonbreaking_prefixes/*' > "$B/headers.txt"
        # And the sources some headers include (spdlog's format.cc,
        # Bergamot's threadsafe_batching_pool.cpp).
        tr '\n' '\0' < "$B/headers.txt" | xargs -0 grep -hoE '^[[:space:]]*#[[:space:]]*include[[:space:]]*"[^"]+\.(cc|cpp)"' \
            | sed -E 's/.*"([^"]+)"/\1/; s|.*/||' | sort -u | while read -r n; do
                find . -type f -name "$n" -not -path '*/CMakeFiles/*'
            done >> "$B/headers.txt"
        tar -cf - -T "$B/headers.txt"
    ) | (cd "$dest" && tar -xf -)
    echo "$dest"
}

defs= opts= incs=
next=
for w in $compile; do
    if [ -n "$next" ]; then
        d=$(copy_headers "$w")
        [ -z "$d" ] || incs="$incs;$d"
        next=
        continue
    fi
    case $w in
        -DNDEBUG) ;;   # the helper's build type decides
        -D*) defs="$defs;${w#-D}" ;;
        -I) next=1 ;;
        -isystem) next=1 ;;
        -I*) d=$(copy_headers "${w#-I}"); [ -z "$d" ] || incs="$incs;$d" ;;
        -isystem*) d=$(copy_headers "${w#-isystem}"); [ -z "$d" ] || incs="$incs;$d" ;;
        -flax-vector-conversions|-fno-strict-aliasing) opts="$opts;$w" ;;
    esac
done

# The libraries in their link order, in a group as Marian's need each other;
# the system's (pcre2-8 for ssplit) by name.
libs="-Wl,--start-group" sys=
for w in $link; do
    case $w in
        "$bld"/*.a) libs="$libs;$pfx/lib/${w##*/}" ;;
        /*/lib*.a|/*/lib*.so*)
            n=${w##*/lib}
            n=${n%%.so*}
            n=${n%.a}
            sys="$sys;$n" ;;
        *.a) libs="$libs;$pfx/lib/${w##*/}" ;;   # relative: in the build
        -l*|-pthread) sys="$sys;$w" ;;
    esac
done
libs="$libs;-Wl,--end-group$sys"

# Relative to engine.cmake's folder, so that the prefix can be moved (the
# RPM build uses a cached copy at another path).
rel() { # list
    echo "$1" | sed "s|$pfx|\${CMAKE_CURRENT_LIST_DIR}|g"
}
incs=$(rel "$incs")
libs=$(rel "$libs")
case "$incs$libs" in
    *"$B"*) echo "engine.cmake would name the build folder" >&2; exit 1 ;;
esac
{
    echo "# Generated by translate/build-deps.sh (ENGINE_ARCH=$ENGINE_ARCH): the translation engine."
    echo "if(NOT TARGET bergamot::engine)"
    echo "    add_library(bergamot::engine INTERFACE IMPORTED)"
    echo "    set_target_properties(bergamot::engine PROPERTIES"
    echo "        INTERFACE_INCLUDE_DIRECTORIES \"${incs#;}\""
    echo "        INTERFACE_COMPILE_DEFINITIONS \"${defs#;}\""
    echo "        INTERFACE_COMPILE_OPTIONS \"${opts#;}\""
    echo "        INTERFACE_LINK_LIBRARIES \"$libs\")"
    echo "endif()"
} > "$pfx/engine.cmake"
cat "$pfx/engine.cmake"

# The notices of what the helper links. intgemm only on x86 (the phone uses
# ruy), sse_mathfun only there too.
rm -rf "$B/licenses"
mkdir -p "$B/licenses"
m=$inf/marian-fork/src/3rd_party
lic() { # file name
    cp "$1" "$B/licenses/$2"
}
lic "$top/LICENSE" bergamot-translator-LICENSE
lic "$inf/marian-fork/LICENSE.md" marian-LICENSE
lic "$inf/3rd_party/ssplit-cpp/LICENSE.md" ssplit-cpp-LICENSE
lic "$m/sentencepiece/LICENSE" sentencepiece-LICENSE
for t in absl darts_clone esaxx protobuf-lite; do
    lic "$m/sentencepiece/third_party/$t/LICENSE" "sentencepiece-$t-LICENSE"
done
lic "$m/ruy/LICENSE" ruy-LICENSE
lic "$m/ruy/third_party/cpuinfo/LICENSE" cpuinfo-LICENSE
lic "$m/simd_utils/LICENSE" simd_utils-LICENSE
for t in CLI cnpy faiss mio pathie-cpp phf spdlog yaml-cpp zstr; do
    lic "$m/$t/LICENSE" "marian-$t-LICENSE"
done
lic "$m/half_float/Readme.md" marian-half_float-Readme.md
sed '/\*\//q' "$m/zlib/zlib.h" > "$B/licenses/marian-zlib-LICENSE"
case $ENGINE_ARCH in
    x86*)
        lic "$m/intgemm/LICENSE" intgemm-LICENSE
        sed '/\*\//q' "$m/sse_mathfun.h" > "$B/licenses/marian-sse_mathfun-LICENSE"
        ;;
esac
echo "The translation engine in $pfx"
