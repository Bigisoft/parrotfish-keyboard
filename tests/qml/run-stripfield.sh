#!/bin/bash
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
#
# The translation strip's text model on a PC (ctest: qml-stripfield):
# tst_stripfield.qml with plugin/qml/StripField.qml next to it and maliit's
# stand-in from stubs/. No plugin needed. Needs qmltestrunner (Qt 5).
# usage: tests/qml/run-stripfield.sh
set -eo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$(dirname "$(dirname "$HERE")")
RUNNER=${QMLTESTRUNNER:-$(command -v qmltestrunner-qt5 || command -v qmltestrunner)}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/imports/com/meego" "$TMP/strip"
cp -r "$HERE/stubs/com/meego/maliitquick" "$TMP/imports/com/meego/"
cp "$SRC/plugin/qml/StripField.qml" "$TMP/strip/"
cp "$HERE/tst_stripfield.qml" "$TMP/"
cd "$TMP"
QML2_IMPORT_PATH="$TMP/imports" QT_QPA_PLATFORM=offscreen QT_FORCE_STDERR_LOGGING=1 \
    timeout 60 "$RUNNER" -input tst_stripfield.qml
