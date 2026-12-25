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
import "clock.js" as Clock

QtObject {
    id: live

    // "preedit" or "plain", chosen by start() (plain for the rest of a
    // sentence after an app's reset of the preedit: ownReset()).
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
    // When the last preedit was sent (Clock ms).
    property double _sentTime: 0
    // The mode start() chose: each strip sentence starts in it.
    property string _startMode: "plain"

    // A session opens: the mode for the app's field as it is now.
    function start() {
        _forget()
        _startMode = MInputMethodQuick.surroundingTextValid && MInputMethodQuick.anchorPosition >= 0
                && !FieldText.android(MInputMethodQuick) ? "preedit" : "plain"
        mode = _startMode
    }

    // The translation of the strip's text; "": nothing (the strip emptied).
    function show(result) {
        if (result === "") {
            if (mode === "preedit" && _shown !== "") {
                _sendPreedit("")
            } else if (_shown !== "") {
                _replaceInserted("")   // plain text in the field: still tracked
                _result = ""
                return
            }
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
        _sendPreedit(_prefix + result)
        _shown = _prefix + result
    }

    function _sendPreedit(text) {
        MInputMethodQuick.sendPreedit(text)
        _sentTime = Clock.now()
    }

    // The app reset the input method. True: right after our own preedit (an
    // app that resets after each and commits it, as Sailfish Browser on
    // 5.2): not the user's doing. Nothing is sent; the shown text counts as
    // plain text in the field, tracked, and the rest of this sentence is
    // plain mode (a replacing preedit would lose letters there).
    function ownReset() {
        if (mode !== "preedit" || _shown === "" || Clock.now() - _sentTime >= 300)
            return false
        mode = "plain"
        return true
    }

    // Task 11: the inserted plain text (_shown) becomes `text` in the field,
    // with Backspace over what differs. Until then nothing is sent: the
    // field keeps what is there, never a second copy.
    function _replaceInserted(text) {
    }

    // OK: the translation goes into the field for good.
    function finalise() {
        if (mode === "preedit") {
            if (_shown !== "")
                MInputMethodQuick.sendCommit(_shown)   // in the preedit's place
        } else if (_shown !== "") {
            if (_result !== "" && _prefix + _result !== _shown)
                _replaceInserted(_prefix + _result)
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

    // The sentence ends: the next starts in start()'s mode.
    function _forget() {
        _shown = ""
        _result = ""
        _prefix = ""
        _prefixDecided = false
        mode = _startMode
    }
}
