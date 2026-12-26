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
// stops for good (lost()) when the field's reports no longer match it, or
// when the part to delete holds an emoji sequence. Plain text never holds a
// line break (sent as a space).
import QtQuick 2.6
import com.meego.maliitquick 1.0
import "fieldtext.js" as FieldText
import "emojiutil.js" as EmojiUtil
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
    // Plain text: the update an OK waited for (finalise() returned false)
    // is in the field now; finalise() again goes on.
    signal caughtUp()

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
    // When LiveOutput last sent something to the field (Clock ms).
    property double _sentTime: 0
    // The field's last report may be late (an Android field): nothing is
    // sent until one matches (ruling 23); _wanted is the text to show then.
    property bool _lagging: false
    // Held by an app's reset, no report since (ruling 30).
    property bool _resetHeld: false
    property bool _pending: false
    property string _wanted: ""
    // finalise() waits for _wanted to be applied.
    property bool _finalising: false
    // The mode start() chose: each strip sentence starts in it.
    property string _startMode: "plain"

    // Backspace in the app's field (a deleting commit in a terminal).
    property QtObject _writer: FieldWriter {}

    // A report's text and cursor come as two signals: checked once both are in.
    property Connections _field: Connections {
        target: MInputMethodQuick
        onSurroundingTextChanged: live._report.restart()
        onCursorPositionChanged: live._report.restart()
    }
    property Timer _report: Timer {
        interval: 0
        onTriggered: live._check()
    }
    // No matching report within a second of the last send (or of an app's
    // reset): lost. After a reset with no report since, the field's state
    // is read again: Maliit tells only changes, so a reset that moved
    // nothing brings no report (ruling 30).
    property Timer _deadline: Timer {
        onTriggered: {
            if (!live._lagging)
                return
            if (live._resetHeld && live._report.running) {
                interval = 1   // a report is about to be checked: it decides
                start()
                return
            }
            if (live._resetHeld) {
                live._resetHeld = false
                if (live._exact()) {
                    live._earlier = []
                    live._lagging = false
                    live._applyPending()
                    return
                }
            }
            live._forget()
            live.lost()
        }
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
            _finalising = false
            _replaceInserted("")   // plain text in the field: deleted while tracked
            if (_shown === "")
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
        if (mode === "plain") {
            _replaceInserted(_prefix + _plainText(result))   // also replaces an update still waiting
            return
        }
        if (_shown === _prefix + result)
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
    // Also true in a terminal (a reset is no change of its text), and in
    // an Android field whose reports tell whether its text changed: the
    // reset may be a tap elsewhere, reported a moment later, so nothing is
    // sent until a report matches (_check()), for at most a second (ruling
    // 26). A field that reports no text: false (the reset may be the only
    // sign).
    function ownReset() {
        if (_startMode === "plain") {
            if (_writer.maybeTerminal())
                return true
            if (!MInputMethodQuick.surroundingTextValid || !FieldText.android(MInputMethodQuick))
                return false
            _lagging = true
            _resetHeld = true
            _deadline.interval = 1000
            _deadline.restart()
            return true
        }
        if (mode !== "preedit" || _shown === "" || Clock.now() - _sentTime >= 300)
            return false
        mode = "plain"
        return true
    }

    // The inserted plain text (_shown) is to become `text` in the field:
    // at once, or once a report matches if the last one lags or isn't
    // checked yet (ruling 23).
    function _replaceInserted(text) {
        if (_lagging || _report.running) {
            if (_pending || text !== _shown) {
                _pending = true
                _wanted = text
            }
            return
        }
        _apply(text)
    }

    // What they have in common stays, one Backspace a code point of the
    // rest of the old, then the rest of the new is committed (ruling 20).
    // _shown is the new text before anything is sent: the field's reports
    // in between show states on the way to it, or of the old text. An emoji
    // sequence in the part to delete: lost, nothing sent (ruling 27).
    function _apply(text) {
        var old = _shown
        if (old === text)
            return
        var same = 0
        while (same < old.length && same < text.length && old.charAt(same) === text.charAt(same))
            ++same
        if (same > 0 && /[\uD800-\uDBFF]/.test(old.charAt(same - 1)))
            --same   // not inside a surrogate pair
        if (_sequenceAfter(old, same)) {
            _forget()
            lost()
            return
        }
        if (same < old.length)
            _earlier = _earlier.concat([old]).slice(-10)
        _shown = text
        _sentTime = Clock.now()
        var removed = FieldText.codePoints(old.substring(same))
        for (var n = 0; n < removed; ++n) {
            _writer.backspace()
            if (_shown !== text)
                return   // lost: the field changed under it
        }
        if (text.length > same)
            MInputMethodQuick.sendCommit(text.substring(same))
        if (text === "")
            _restart()   // nothing shown: the next text decides its prefix again
    }

    // Whether part of an emoji of more than one code point (a flag, a skin
    // tone, a ZWJ sequence, a keycap, a VS16) lies after `from` in `text`:
    // an Android editor deletes the whole sequence with one Backspace, so
    // one Backspace a code point would delete text before it too.
    function _sequenceAfter(text, from) {
        for (var end = text.length; end > from; --end) {
            if (EmojiUtil.emojiAtEnd(text.substring(0, end)) !== "")
                return true
        }
        return false
    }

    // Plain text in the field never holds a line break: an app may take a
    // committed one as Enter (a chat sends the message). A space instead
    // (ruling 28); a preedit keeps it.
    function _plainText(result) {
        return result.replace(/\r\n|[\r\n\u2028\u2029]/g, " ")
    }

    // The update that waited, now the field's report matches.
    function _applyPending() {
        if (!_pending)
            return
        _pending = false
        var text = _wanted
        _apply(text)
        if (_shown !== text || !_finalising)
            return   // lost, or no OK waiting
        _finalising = false
        caughtUp()
    }

    // A field report while plain text is tracked: it must end with the
    // context and the text shown. In an Android field it may also be late
    // (a state on the way to it, as FieldWriter.dropIfMoved allows): then
    // nothing is sent until a report matches, for at most a second after
    // the last send (ruling 23). Anything else: lost. A terminal, or a field
    // that reports no text, has nothing to compare.
    function _check() {
        _resetHeld = false   // a report came
        if (mode === "plain" && _shown !== "" && MInputMethodQuick.surroundingTextValid
                && !_writer.maybeTerminal()) {
            var before = FieldText.before(MInputMethodQuick)
            if (!FieldText.sameEnd(before, FieldText.tail(_context + _shown))) {
                if (!FieldText.android(MInputMethodQuick) || !_late(before)) {
                    _forget()
                    lost()
                    return
                }
                if (!_lagging) {
                    _lagging = true
                    _deadline.interval = Math.max(1, _sentTime + 1000 - Clock.now())
                    _deadline.restart()
                }
                return
            }
            _earlier = []   // up to date: no late report follows
        }
        _lagging = false
        _deadline.stop()
        _applyPending()
    }

    // The field's state as last told ends with the context and the text shown.
    function _exact() {
        return MInputMethodQuick.surroundingTextValid
                && FieldText.sameEnd(FieldText.before(MInputMethodQuick), FieldText.tail(_context + _shown))
    }

    // `before` may be a late report of the text shown or of one shown before.
    function _late(before) {
        var states = _earlier.concat([_shown])
        for (var i = 0; i < states.length; ++i) {
            if (FieldText.laggingEnd(before, FieldText.tail(_context + states[i]), states[i].length))
                return true
        }
        return false
    }

    // OK: the translation goes into the field for good. False: plain text
    // waits for the field's report (caughtUp() or lost() follows).
    function finalise() {
        if (mode === "preedit") {
            if (_shown !== "")
                MInputMethodQuick.sendCommit(_shown)   // in the preedit's place
        } else if (_shown !== "") {
            if (_result !== "")
                _replaceInserted(_prefix + _plainText(_result))
            // lost() may have fired in there: the session then ended the
            // sentence and _forget() ran; forgetting again below is harmless.
            if (_pending) {
                _finalising = true
                return false
            }
        } else if (_result !== "") {
            MInputMethodQuick.sendCommit(_prefix + _plainText(_result))
            _sentTime = Clock.now()
        }
        _forget()
        return true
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
        _lagging = false
        _resetHeld = false
        _pending = false
        _wanted = ""
        _finalising = false
        _deadline.stop()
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
