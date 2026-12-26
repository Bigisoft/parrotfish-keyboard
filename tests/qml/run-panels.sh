#!/bin/bash
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
#
# The layout's panels and the smart bar on a PC (ctest: qml-panels):
# tst_panels.qml, and tst_smartbar.qml with the real layout, with the engine
# plugin of BUILD_DIR and the stand-ins of run.sh. The layouts sit in
# com/jolla/layouts/parrotfish as on the phone, so their "../../.." import
# finds the stand-ins for Jolla's keys in stubs-jolla/. Any QML warning
# fails it. Needs qmltestrunner (Qt 5).
# usage: tests/qml/run-panels.sh BUILD_DIR
set -eo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$(dirname "$(dirname "$HERE")")
BUILD=$(cd "${1:?usage: run-panels.sh BUILD_DIR}" && pwd)
RUNNER=${QMLTESTRUNNER:-$(command -v qmltestrunner-qt5 || command -v qmltestrunner)}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/imports/Parrotfish/Keyboard" "$TMP/com/jolla/layouts" "$TMP/home"
# Voice input: the stand-in helper and a model marked as downloaded.
VOICE="$TMP/home/.local/share/parrotfish-keyboard/voice/parakeet-tdt-0.6b-ultra-int8"
mkdir -p "$VOICE"
echo test > "$VOICE/revision"
cp -r "$HERE/stubs/." "$TMP/imports/"
cp "$SRC/plugin/qmldir" "$BUILD/plugin/libparrotfishkeyboard.so" "$TMP/imports/Parrotfish/Keyboard/"
cp "$SRC/plugin/emoji/emojiutil.js" "$SRC/plugin/emoji/emoticons.js" "$TMP/imports/Parrotfish/Keyboard/"
cp "$SRC"/plugin/qml/*.qml "$SRC"/plugin/qml/*.js "$TMP/imports/Parrotfish/Keyboard/"
cp "$HERE/clock.js" "$TMP/imports/Parrotfish/Keyboard/"   # a clock the tests move on
cp "$HERE"/stubs-jolla/*.qml "$SRC/handler/ParrotfishPlainHandler.qml" "$TMP/com/jolla/"
cp -r "$SRC/layouts/parrotfish" "$TMP/com/jolla/layouts/"
cp "$HERE/tst_panels.qml" "$HERE/tst_smartbar.qml" "$TMP/"
cd "$TMP"
failed=0
for test in tst_panels.qml tst_smartbar.qml; do
    HOME="$TMP/home" XDG_DATA_HOME= QML_XHR_ALLOW_FILE_READ=1 PARROTFISH_DATA_DIR="$BUILD/data" \
        PARROTFISH_VOICE_HELPER="$BUILD/voice/parrotfish-voice-standin" \
        QML2_IMPORT_PATH="$TMP/imports" QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1 \
        timeout 120 "$RUNNER" -input "$test" 2>&1 | tee "$TMP/log" || failed=1
    # not Qt 5.15's about the Connections syntax Qt 5.6 needs, nor the theme's
    # icons (Silica's image provider, only on the phone)
    if grep -E '\.(qml|js):[0-9]+(:[0-9]+)?: ' "$TMP/log" | grep -v -e 'Implicitly defined onFoo' \
            -e 'Invalid image provider: image://theme/'; then
        echo "FAIL!  : QML warnings above"
        failed=1
    fi
done
exit "$failed"
