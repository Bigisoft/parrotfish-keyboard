// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The translation strip's text: the part of Maliit's field (MInputMethodQuick)
// the handlers read and send to, backed by a string and a cursor. A handler
// whose `field` is this types into the strip instead of the app. Like a
// native app's field: commits go in at once, arrows move the cursor, the
// anchor is the cursor (nothing is ever selected). Stops at maxLength, so a
// translation request stays small.
import QtQuick 2.6
import com.meego.maliitquick 1.0

QtObject {
    id: strip

    // As MInputMethodQuick.
    property string surroundingText: ""
    property bool surroundingTextValid: true
    property int cursorPosition: 0
    property int anchorPosition: cursorPosition
    property bool hasSelection: false
    property bool hiddenText: false
    property bool predictionEnabled: true
    property bool autoCapitalizationEnabled: true
    property int contentType: Maliit.FreeTextContentType
    // Never emitted: the strip keeps its focus while it is open (focus
    // changes are heard from MInputMethodQuick).
    signal focusTargetChanged(bool activeEditor)

    // The word being typed, shown at the cursor.
    property string preedit: ""
    // The whole text: surroundingText with the preedit at the cursor. Set
    // once a send is done, never in between (a commit empties the preedit
    // before the text holds the word).
    readonly property string text: _text
    property string _text: ""
    property bool _changing: false
    onSurroundingTextChanged: _sync()
    onCursorPositionChanged: _sync()
    onPreeditChanged: _sync()
    function _sync() {
        if (!_changing)
            _text = surroundingText.substring(0, cursorPosition) + preedit + surroundingText.substring(cursorPosition)
    }
    function _begin() {
        _changing = true
    }
    function _end() {
        _changing = false
        _sync()
    }
    // The most characters the text may hold; more is cut and capped() told.
    property int maxLength: 1000
    signal capped()

    function clear() {
        _begin()
        preedit = ""
        surroundingText = ""
        cursorPosition = 0
        _end()
    }

    // `text` cut to `room` characters, a surrogate pair kept whole; capped()
    // when cut.
    function _fit(text, room) {
        if (text.length <= room)
            return text
        var n = Math.max(0, room)
        var c = text.charCodeAt(n - 1)
        if (n > 0 && c >= 0xD800 && c <= 0xDBFF)
            --n
        capped()
        return text.substring(0, n)
    }

    // The range [replaceStart, replaceStart + replaceLength) relative to the
    // cursor, as Maliit's, inside the text.
    function _range(replaceStart, replaceLength) {
        var from = Math.max(0, Math.min(surroundingText.length, cursorPosition + (replaceStart || 0)))
        var to = Math.max(from, Math.min(surroundingText.length, from + Math.max(0, replaceLength || 0)))
        return { "from": from, "to": to }
    }

    // The preedit; a replace range takes that committed text back into it.
    function sendPreedit(text, attributes, replaceStart, replaceLength) {
        var r = _range(replaceStart, replaceLength)
        var rest = surroundingText.substring(0, r.from) + surroundingText.substring(r.to)
        var shown = _fit(text || "", maxLength - rest.length)
        _begin()
        if (r.to > r.from) {
            surroundingText = rest
            cursorPosition = r.from
        }
        preedit = shown
        _end()
    }

    // Commits `text` in place of the preedit and of the replace range;
    // cursorPos: the cursor from the commit's start (-1 or none: its end).
    function sendCommit(text, replaceStart, replaceLength, cursorPos) {
        var r = _range(replaceStart, replaceLength)
        var before = surroundingText.substring(0, r.from)
        var after = surroundingText.substring(r.to)
        var added = _fit(text || "", maxLength - before.length - after.length)
        var at = cursorPos === undefined || cursorPos < 0 ? added.length : Math.min(added.length, cursorPos)
        _begin()
        preedit = ""
        surroundingText = before + added + after
        cursorPosition = r.from + at
        _end()
    }

    // The code units of the code point before (way -1) or after (way 1) `pos`.
    function _step(pos, way) {
        if (way < 0) {
            var low = surroundingText.charCodeAt(pos - 1)
            return pos >= 2 && low >= 0xDC00 && low <= 0xDFFF ? 2 : 1
        }
        var high = surroundingText.charCodeAt(pos)
        return pos + 1 < surroundingText.length && high >= 0xD800 && high <= 0xDBFF ? 2 : 1
    }

    // Backspace deletes the code point before the cursor; arrows, Home and
    // End move the cursor. Any other key, and every release, is ignored.
    function sendKey(key, modifiers, text, type) {
        if (type === Maliit.KeyRelease)
            return
        var pos = cursorPosition
        if (key === Qt.Key_Backspace) {
            if (pos === 0)
                return
            var start = pos - _step(pos, -1)
            _begin()
            surroundingText = surroundingText.substring(0, start) + surroundingText.substring(pos)
            cursorPosition = start
            _end()
        } else if (key === Qt.Key_Left) {
            if (pos > 0)
                cursorPosition = pos - _step(pos, -1)
        } else if (key === Qt.Key_Right) {
            if (pos < surroundingText.length)
                cursorPosition = pos + _step(pos, 1)
        } else if (key === Qt.Key_Home) {
            cursorPosition = 0
        } else if (key === Qt.Key_End) {
            cursorPosition = surroundingText.length
        }
    }
}
