#!/bin/bash
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
#
# The layout on a PC (ctest: qml-layout). First its pure parts: tst_layout.qml
# with layouts/parrotfish next to it, no plugin, no stand-ins; it reads the
# layout's own text for its wiring. Then, with a
# BUILD_DIR, the translation strip in the real layout (tst_strip.qml):
# jolla-keyboard's types from stubs-jolla/, Sailfish OS's modules from stubs/,
# the plugin of BUILD_DIR, the stand-in translation helper and made-up packs;
# and without any pack (tst_nopack.qml). Any QML warning fails it. Needs
# qmltestrunner (Qt 5).
# usage: tests/qml/run-layout.sh [BUILD_DIR]
set -eo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$(dirname "$(dirname "$HERE")")
BUILD=${1:+$(cd "$1" && pwd)}
RUNNER=${QMLTESTRUNNER:-$(command -v qmltestrunner-qt5 || command -v qmltestrunner)}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# run NAME.qml [VAR=value...]: in $TMP. A failure is kept for the end, so
# that the other test files still run.
failed=0
run() {
    local test=$1
    shift
    env QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1 QML_XHR_ALLOW_FILE_READ=1 "$@" \
        timeout 90 "$RUNNER" -input "$test" 2>&1 | tee "$TMP/log" || failed=1
    # not Qt 5.15's about the Connections syntax Qt 5.6 needs, nor the theme's
    # images, which only the phone has
    if grep -E '\.(qml|js):[0-9]+(:[0-9]+)?: ' "$TMP/log" \
            | grep -v -e 'Implicitly defined onFoo' -e 'image provider' -e 'image://'; then
        echo "FAIL!  : QML warnings above"
        failed=1
    fi
}

ln -s "$SRC/layouts/parrotfish" "$TMP/parrotfish"
cp "$HERE/tst_layout.qml" "$TMP/"
cd "$TMP"
run tst_layout.qml

[ -n "$BUILD" ] || exit "$failed"
MODULE="$TMP/imports/Parrotfish/Keyboard"
mkdir -p "$MODULE" "$TMP/jk/layouts" "$TMP/data" "$TMP/home" "$TMP/empty"
cp -r "$HERE/stubs/." "$TMP/imports/"
cp "$SRC/plugin/qmldir" "$BUILD/plugin/libparrotfishkeyboard.so" "$MODULE/"
cp "$SRC/plugin/emoji/emojiutil.js" "$SRC/plugin/emoji/emoticons.js" "$MODULE/"
cp "$SRC"/plugin/qml/*.qml "$SRC"/plugin/qml/*.js "$MODULE/"
cp "$HERE/clock.js" "$MODULE/"
cp "$HERE"/stubs-jolla/*.qml "$TMP/jk/"
ln -s "$SRC/handler/ParrotfishPlainHandler.qml" "$TMP/jk/ParrotfishPlainHandler.qml"
ln -s "$SRC/layouts/parrotfish" "$TMP/jk/layouts/parrotfish"
# The package's dictionaries and the translation catalog (the languages' names).
ln -s "$BUILD"/data/* "$TMP/data/"
cp "$SRC/data/translate.json" "$TMP/data/"
python3 "$SRC/tests/translate/fakepack.py" "$TMP/home/.local/share/parrotfish-keyboard/translate" \
    de es et nl --bad nl
cp "$HERE/tst_strip.qml" "$HERE/tst_nopack.qml" "$TMP/"
ENV=(PARROTFISH_DATA_DIR="$TMP/data" PARROTFISH_TRANSLATE_HELPER="$BUILD/translate/parrotfish-translate-standin"
     XDG_DATA_HOME= QML2_IMPORT_PATH="$TMP/imports")
run tst_nopack.qml HOME="$TMP/empty" "${ENV[@]}"
run tst_strip.qml HOME="$TMP/home" "${ENV[@]}"
exit "$failed"
