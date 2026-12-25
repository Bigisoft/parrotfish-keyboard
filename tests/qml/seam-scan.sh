#!/bin/bash
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
#
# The field seam (ctest: qml-seam): the handlers, the field writer and the
# delete drag reach the field's text and send to it only through their
# `field` property (Maliit's field, or the translation strip's while it is
# open). Fails on a direct MInputMethodQuick reference to those members or
# MInputMethodQuick handed to fieldtext.js, as an upstream merge may bring back.
# A Connections on MInputMethodQuick for focusTargetChanged is allowed (and
# not matched here): the strip never tells a focus change, Maliit does.
# usage: tests/qml/seam-scan.sh SOURCE_DIR
SRC=${1:?usage: seam-scan.sh SOURCE_DIR}
cd "$SRC" || exit 2
members='surroundingText|surroundingTextValid|cursorPosition|anchorPosition|hasSelection|hiddenText'
members="$members|predictionEnabled|autoCapitalizationEnabled|contentType|send(Commit|Preedit|Key)"
hits=$(grep -n -E "MInputMethodQuick\.($members)|FieldText\.[A-Za-z]+\(MInputMethodQuick" \
        handler/ParrotfishHandler.qml handler/ParrotfishPlainHandler.qml \
        plugin/qml/FieldWriter.qml plugin/qml/DeleteDrag.qml)
if [ -n "$hits" ]; then
    echo "$hits"
    echo "FAIL: use the field property, not MInputMethodQuick, for the field's text and sends"
    exit 1
fi
echo "field seam intact"
