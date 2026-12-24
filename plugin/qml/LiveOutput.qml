// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The translation in the app's field while the strip is open: the only
// writer of translations to Maliit's field (MInputMethodQuick). In a native
// field it is a preedit, replaced as a whole on each update and committed
// on OK. Elsewhere (Android fields, terminals, fields that report no text)
// it is plain text: here only committed once on OK (the live replacement
// with Backspace comes later).
import QtQuick 2.6
import com.meego.maliitquick 1.0
import "fieldtext.js" as FieldText

QtObject {
    id: live

    // "preedit" or "plain", chosen by start().
    property string mode: "plain"
    // The text now in the field, prefix included; "" when nothing is shown.
    readonly property string shown: _shown
    // The keyboard follows the text it put in the field.
    readonly property bool tracking: _shown !== ""

    property string _shown: ""
    // The translation last shown (plain mode: remembered, not sent).
    property string _result: ""
    // A space before the translation, decided at its first show.
    property string _prefix: ""
    property bool _prefixDecided: false

    // A session opens: the mode for the app's field as it is now.
    function start() {
        _forget()
        mode = MInputMethodQuick.surroundingTextValid && MInputMethodQuick.anchorPosition >= 0
                && !FieldText.android(MInputMethodQuick) ? "preedit" : "plain"
    }

    // The translation of the strip's text; "": nothing (the strip emptied).
    function show(result) {
        if (result === "") {
            if (mode === "preedit" && _shown !== "")
                MInputMethodQuick.sendPreedit("")
            _forget()
            return
        }
        if (!_prefixDecided) {
            // After text that doesn't end in a space, unless a sign starts it.
            var before = FieldText.before(MInputMethodQuick)
            _prefix = before !== "" && !/\s$/.test(before) && !/^[.,;:!?)\]}"'’”»…]/.test(result) ? " " : ""
            _prefixDecided = true
        }
        _result = result
        if (mode !== "preedit" || _shown === _prefix + result)
            return
        _shown = _prefix + result
        MInputMethodQuick.sendPreedit(_shown)
    }

    // OK: the translation goes into the field for good.
    function finalise() {
        if (mode === "preedit") {
            if (_shown !== "")
                MInputMethodQuick.sendCommit(_shown)   // in the preedit's place
        } else if (_result !== "") {
            MInputMethodQuick.sendCommit(_prefix + _result)
        }
        _forget()
    }

    // X: what the field shows stays (a preedit is committed).
    function keep() {
        if (mode === "preedit")
            finalise()
        else
            _forget()
    }

    // Focus lost, keyboard hidden, the app reset: nothing more is sent (the
    // next field may already be there).
    function abandon() {
        _forget()
    }

    function _forget() {
        _shown = ""
        _result = ""
        _prefix = ""
        _prefixDecided = false
    }
}
