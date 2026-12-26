#!/bin/sh
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
#
# Downloads the sources of the translation engine (mozilla/translations'
# inference/, Bergamot with its Marian fork) and the submodules it needs,
# pinned by commit and SHA-256, into translate/deps/ (not in the
# repository), unpacks the submodules in place and applies
# translate/patches/. Needed before translate/build-deps.sh. intgemm is
# used only on x86 (the smoke test); the phone uses ruy.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
deps=$here/deps
src=$deps/src/translations
mkdir -p "$deps/downloads"

fetch() { # url sha256
    f=$deps/downloads/$(echo "$1" | cut -d/ -f5)-${1##*/}
    if ! echo "$2  $f" | sha256sum -c --status - 2>/dev/null; then
        curl -fsSL --retry 3 -o "$f.part" "$1"
        echo "$2  $f.part" | sha256sum -c --quiet -
        mv "$f.part" "$f"
    fi
}

# unpack ARCHIVE DIR [MEMBER...]: the archive's top folder becomes DIR; with
# MEMBERs (paths under the top folder), only those.
unpack() {
    archive=$1 dir=$2
    shift 2
    top=$(tar -tzf "$archive" | head -n 1)
    top=${top%%/*}
    rm -rf "$dir"
    mkdir -p "$dir"
    if [ $# -gt 0 ]; then
        set -- $(for m in "$@"; do echo "$top/$m"; done)
    fi
    tar -xzf "$archive" -C "$dir" --strip-components=1 "$@"
}

# name owner/repo commit sha256 path (under inference/; - for the top)
pins="
translations mozilla/translations 69c16b73f5e907466799d79e14b8df2241479c41 240e58bba59afc4bd058c644661482b2737b0673d6f236f4ef1b7dafa37b4820 -
sentencepiece browsermt/sentencepiece ae41b7740d7006596bb9257e83340b2620db9d00 4d2148ae7e240cd113586004d2cf0102f7ab1bae363b91b2934ee83c5ae3dbbe marian-fork/src/3rd_party/sentencepiece
ruy google/ruy 2d950b3bfa7ebfbe7a97ecb44b1cc4da5ac1d6f0 6593ec4323ae69e542bde97711d5680069cb802301512063289b1103c5374244 marian-fork/src/3rd_party/ruy
cpuinfo pytorch/cpuinfo 5916273f79a21551890fd3d56fc5375a78d1598d f3c16d5d393d6d1fa6b6ed8621dd0a535552df9bc88cbba739375dde38a93142 marian-fork/src/3rd_party/ruy/third_party/cpuinfo
simd_utils browsermt/simd_utils d0793d86aea9036a5bc77b9ca7791dff024168ca 829325e164ee2be5dffed51ccf8cc4b776edbb4269d174e79f6708fd89fca59f marian-fork/src/3rd_party/simd_utils
ssplit-cpp browsermt/ssplit-cpp a311f9865ade34db1e8e080e6cc146f55dafb067 937ded1229ee69f340772056a4ff6daaede5b899f12c4c7b091c40f430c56fd8 3rd_party/ssplit-cpp
intgemm kpu/intgemm f7401513da71758dacce52fed1c7855549abee59 8e827c445dbb1b117a9667616bac23b3c945e626da0a3466786cfd058ed2f41d marian-fork/src/3rd_party/intgemm
"

echo "$pins" | while read -r name repo commit sha path; do
    [ -n "$name" ] || continue
    fetch "https://github.com/$repo/archive/$commit.tar.gz" "$sha"
done

rm -rf "$deps/src"
# In this order: the top first, then each submodule into its (empty) folder,
# ruy before its cpuinfo.
echo "$pins" | while read -r name repo commit sha path; do
    [ -n "$name" ] || continue
    archive=$deps/downloads/$(echo "$repo" | cut -d/ -f2)-$commit.tar.gz
    if [ "$path" = - ]; then
        unpack "$archive" "$src" LICENSE inference
    else
        unpack "$archive" "$src/inference/$path"
    fi
done
patch -s -d "$src" -p1 < "$here/patches/translations-arm.patch"
echo "The translation engine's sources in $src/inference"
