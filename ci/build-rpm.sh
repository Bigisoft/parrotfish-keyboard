#!/bin/sh
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
#
# Builds the RPM for one architecture in a Sailfish SDK Docker image, as the
# release workflow does. The RPM lands in out/. With dictionaries in
# prebuilt/ (*.pfd and inputs.sha256, from a PC build's build/data/), the
# RPM's build copies them if their inputs match instead of building them
# (data/CMakeLists.txt); they are the same files on any machine.
#
# For aarch64, the translation engine must be in translate/prebuilt
# (ci/build-translate-engine.sh); a finished helper there
# (translate/prebuilt/bin, the zig route) is used only with
# TRANSLATE_METHOD=zig, so that the SDK route never ships a binary it didn't
# link itself.
#
#   ci/build-rpm.sh <aarch64|armv7hl> [Sailfish OS release, default 5.1.0.11]
set -eu

arch=$1
release=${2:-5.1.0.11}
image=coderus/sailfishos-platform-sdk-$arch:$release

cd "$(dirname "$0")/.."
# Voice's prebuilt libraries and Chinese input's sources (aarch64 only)
if [ "$arch" = aarch64 ]; then
    # The translation engine is built beforehand (long, and cached in CI).
    if [ ! -f translate/prebuilt/prefix/engine.cmake ] && [ ! -f translate/prebuilt/bin/parrotfish-translate ]; then
        echo "translate/prebuilt is missing: run ci/build-translate-engine.sh sdk (or zig) first" >&2
        exit 1
    fi
    if [ -e translate/prebuilt/bin/parrotfish-translate ] && [ "${TRANSLATE_METHOD:-sdk}" != zig ]; then
        echo "translate/prebuilt/bin/parrotfish-translate is a prebuilt helper, but TRANSLATE_METHOD is not zig: refused" >&2
        exit 1
    fi
    voice/fetch-deps.sh
    cjk/fetch-deps.sh
    python3 -I tools/data/chinese-release.py fetch data/chinese.json cjk/data   # the offline package
fi
mkdir -p out
chmod 777 out

# The image runs as its own user (mersdk), so build in a copy of the sources
# in its home rather than in the mounted checkout. scratchbox2 in the image
# runs the ARM tools; the host needs no emulation set up.
docker run --rm -v "$PWD":/share:ro -v "$PWD/out":/out "$image" /bin/bash -euxc '
    mkdir -p ~/build
    cd ~/build
    cp -r /share/. .
    # Leftovers of local builds in the source tree
    rm -rf RPMS out .sfdk documentation.list build build-*
    # -X: the Version of the spec, not one made from the latest git tag
    mb2 -X -t "SailfishOS-$0-$1" build
    cp RPMS/*.rpm /out/
' "$release" "$arch"

ls -l out
