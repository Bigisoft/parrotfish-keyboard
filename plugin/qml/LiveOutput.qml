// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The translation in the app's field while the strip is open: the only
// writer of translations to Maliit's field (MInputMethodQuick). In a native
// field it is a preedit, replaced as a whole on each update and committed
// on OK. Elsewhere (Android fields, terminals, fields that report no text)
// it is plain text, replaced on each update: the part after what the old
// and new translation have in common is deleted with Backspace and the rest
// committed. The keyboard follows the plain text it put in the field and
// stops for good (lost()) when the field's reports no longer match it.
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

    // Plain text: the field changed under the keyboard (the user tapped
    // elsewhere, the app rewrote it). Nothing more is sent for this
    // sentence; the field keeps what it holds.
    signal lost()

    property string _shown: ""
    // The translation last shown (plain mode: remembered, not sent).
    property string _result: ""
    // A space before the translation, decided at its first show.
    property string _prefix: ""
    property bool _prefixDecided: false
    // The text before the cursor when the prefix was decided: what the
    // shown text follows in the field.
    property string _context: ""
    // Plain text shown before, which a late report may still show (until
    // an up-to-date one).
    property var _earlier: []
    // When the last preedit was sent (Clock ms).
    property double _sentTime: 0
    // The mode start() chose: each strip sentence starts in it.
    property string _startMode: "plain"

    // Backspace in the app's field (a deleting commit in a terminal).
    property QtObject _writer: FieldWriter {}

    property Connections _field: Connections {
        target: MInputMethodQuick
        onSurroundingTextChanged: live._check()
        onCursorPositionChanged: live._check()
    }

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
                _forget()
                return
            }
            _replaceInserted("")   // plain text in the field: deleted while tracked
            _restart()
            return
        }
        if (!_prefixDecided) {
            // After text that doesn't end in a space, unless a sign starts it.
            var before = FieldText.before(MInputMethodQuick)
            _prefix = before !== "" && !/\s$/.test(before) && !/^[.,;:!?)\]}"'’”»…]/.test(result) ? " " : ""
            _prefixDecided = true
            _context = before
        }
        _result = result
        if (_shown === _prefix + result)
            return
        if (mode === "plain") {
            _replaceInserted(_prefix + result)
            return
        }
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
    // Also true in a plain field (Android, terminal): a reset is no change
    // of its text, which its reports tell (_check()).
    function ownReset() {
        if (_startMode === "plain")
            return true
        if (mode !== "preedit" || _shown === "" || Clock.now() - _sentTime >= 300)
            return false
        mode = "plain"
        return true
    }

    // The inserted plain text (_shown) becomes `text` in the field: what
    // they have in common stays, one Backspace a code point of the rest of
    // the old, then the rest of the new is committed (ruling 20). _shown is
    // the new text before anything is sent: the field's reports in between
    // show states on the way to it, or of the old text (_earlier).
    function _replaceInserted(text) {
        var old = _shown
        if (old === text)
            return
        var same = 0
        while (same < old.length && same < text.length && old.charAt(same) === text.charAt(same))
            ++same
        if (same > 0 && /[\uD800-\uDBFF]/.test(old.charAt(same - 1)))
            --same   // not inside a surrogate pair
        if (same < old.length)
            _earlier = _earlier.concat([old]).slice(-10)
        _shown = text
        var removed = FieldText.codePoints(old.substring(same))
        for (var n = 0; n < removed; ++n) {
            _writer.backspace()
            if (_shown !== text)
                return   // lost: the field changed under it
        }
        if (text.length > same)
            MInputMethodQuick.sendCommit(text.substring(same))
    }

    // A field report while plain text is tracked: it must end with the
    // context and the text shown, or a state on the way to it a late App
    // Support report may show (as FieldWriter.dropIfMoved). A terminal
    // reports nothing to compare.
    function _check() {
        if (mode !== "plain" || _shown === "" || !MInputMethodQuick.surroundingTextValid
                || _writer.maybeTerminal())
            return
        var before = FieldText.before(MInputMethodQuick)
        if (FieldText.sameEnd(before, FieldText.tail(_context + _shown))) {
            _earlier = []   // up to date: no late report follows
            return
        }
        var states = _earlier.concat([_shown])
        for (var i = 0; i < states.length; ++i) {
            // + 2: a late report may also miss the space or sign before it.
            if (FieldText.laggingEnd(before, FieldText.tail(_context + states[i]), states[i].length + 2))
                return
        }
        _forget()
        lost()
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
        _restart()
        mode = _startMode
    }

    // Nothing shown any more: the next text decides its prefix again.
    function _restart() {
        _result = ""
        _prefix = ""
        _prefixDecided = false
        _context = ""
        _earlier = []
    }
}
