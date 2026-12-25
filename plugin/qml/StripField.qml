// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The translation strip's text: the part of Maliit's field (MInputMethodQuick)
// the handlers read and send to, backed by a string and a cursor. A handler
// whose `field` is this types into the strip instead of the app. Like a
// native app's field: commits go in at once, arrows move the cursor, a
// selection runs from the anchor to the cursor and a commit, a preedit or
// Backspace replaces it. Stops at maxLength, so a translation request stays
// small.
import QtQuick 2.6
import com.meego.maliitquick 1.0

QtObject {
    id: strip

    // As MInputMethodQuick.
    property string surroundingText: ""
    property bool surroundingTextValid: true
    property int cursorPosition: 0
    property int anchorPosition: 0
    readonly property bool hasSelection: anchorPosition !== cursorPosition
    readonly property int selectionStart: Math.min(anchorPosition, cursorPosition)
    readonly property int selectionEnd: Math.max(anchorPosition, cursorPosition)
    readonly property string selectedText: surroundingText.substring(selectionStart, selectionEnd)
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
        _place("", 0)
        _end()
    }

    // The cursor and the anchor at `cursor`, then the text: `text`. Where
    // the text shrinks the cursor moves first (a handler reading the field
    // on a change never sees it past the end). The anchor is set before the
    // cursor, so a handler that hears the cursor's change sees the final
    // anchor with it.
    function _place(text, cursor) {
        if (text.length < surroundingText.length) {
            anchorPosition = cursor
            cursorPosition = cursor
            surroundingText = text
        } else {
            surroundingText = text
            anchorPosition = cursor
            cursorPosition = cursor
        }
    }

    // The text and the cursor once the selection is taken out.
    function _withoutSelection() {
        if (!hasSelection)
            return { "text": surroundingText, "cursor": cursorPosition }
        return { "text": surroundingText.substring(0, selectionStart) + surroundingText.substring(selectionEnd),
                 "cursor": selectionStart }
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
    // cursor, as Maliit's, inside `base` (text and cursor).
    function _range(base, replaceStart, replaceLength) {
        var from = Math.max(0, Math.min(base.text.length, base.cursor + (replaceStart || 0)))
        var to = Math.max(from, Math.min(base.text.length, from + Math.max(0, replaceLength || 0)))
        return { "from": from, "to": to }
    }

    // The preedit, in place of the selection; a replace range takes that
    // committed text back into it.
    function sendPreedit(text, attributes, replaceStart, replaceLength) {
        var base = _withoutSelection()
        var r = _range(base, replaceStart, replaceLength)
        var rest = base.text.substring(0, r.from) + base.text.substring(r.to)
        var shown = _fit(text || "", maxLength - rest.length)
        _begin()
        if (r.to > r.from || hasSelection)
            _place(rest, r.from)
        preedit = shown
        _end()
    }

    // Commits `text` in place of the preedit, the selection and the replace
    // range; cursorPos: the cursor from the commit's start (-1 or none: its
    // end).
    function sendCommit(text, replaceStart, replaceLength, cursorPos) {
        var base = _withoutSelection()
        var r = _range(base, replaceStart, replaceLength)
        var before = base.text.substring(0, r.from)
        var after = base.text.substring(r.to)
        var added = _fit(text || "", maxLength - before.length - after.length)
        var at = cursorPos === undefined || cursorPos < 0 ? added.length : Math.min(added.length, cursorPos)
        _begin()
        preedit = ""
        _place(before + added + after, r.from + at)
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

    // Backspace deletes the selection, else the code point before the
    // cursor; arrows, Home and End move the cursor (an arrow first ends a
    // selection at its side). Any other key, and every release, is ignored.
    function sendKey(key, modifiers, text, type) {
        if (type === Maliit.KeyRelease)
            return
        var pos = cursorPosition
        if (key === Qt.Key_Backspace) {
            if (hasSelection) {
                var rest = _withoutSelection()
                _begin()
                _place(rest.text, rest.cursor)
                _end()
                return
            }
            if (pos === 0)
                return
            var start = pos - _step(pos, -1)
            _begin()
            _place(surroundingText.substring(0, start) + surroundingText.substring(pos), start)
            _end()
        } else if (key === Qt.Key_Left) {
            if (hasSelection)
                _moveTo(selectionStart)
            else if (pos > 0)
                _moveTo(pos - _step(pos, -1))
        } else if (key === Qt.Key_Right) {
            if (hasSelection)
                _moveTo(selectionEnd)
            else if (pos < surroundingText.length)
                _moveTo(pos + _step(pos, 1))
        } else if (key === Qt.Key_Home) {
            _moveTo(0)
        } else if (key === Qt.Key_End) {
            _moveTo(surroundingText.length)
        }
    }

    function _moveTo(pos) {
        anchorPosition = pos
        cursorPosition = pos
    }

    // Marks that belong to the character before them: accents and other
    // combining marks, joiners, variation selectors.
    function _attached(character) {
        return /[\u0300-\u036F\u0483-\u0489\u0591-\u05BD\u05BF-\u05C7\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0900-\u0903\u093A-\u094F\u0951-\u0957\u0962\u0963\u0981-\u0983\u09BC-\u09D7\u0E31\u0E34-\u0E3A\u0E47-\u0E4E\u1AB0-\u1AFF\u1DC0-\u1DFF\u200C\u200D\u20D0-\u20FF\uFE00-\uFE0F\uFE20-\uFE2F]/.test(character)
    }

    // Whether a cursor at `pos` of `text` would split a character: a
    // surrogate pair, a letter and its marks, an emoji and its skin tone or
    // a joined emoji.
    function _inside(text, pos) {
        if (pos <= 0 || pos >= text.length)
            return false
        var low = text.charCodeAt(pos), high = text.charCodeAt(pos - 1)
        if (low >= 0xDC00 && low <= 0xDFFF && high >= 0xD800 && high <= 0xDBFF)
            return true
        if (_attached(text.charAt(pos)) || text.charAt(pos - 1) === "\u200D")
            return true
        return text.charCodeAt(pos) === 0xD83C && /[\uDFFB-\uDFFF]/.test(text.charAt(pos + 1))   // a skin tone
    }

    // The nearest position of `text` that splits no character, at or
    // before `pos` (way < 0 or none) or after it (way > 0).
    function boundaryIn(text, pos, way) {
        var p = Math.max(0, Math.min(text.length, Math.round(pos)))
        while (_inside(text, p))
            p += way > 0 ? 1 : -1
        return p
    }
    function boundary(pos, way) {
        return boundaryIn(text, pos, way)
    }

    // Selects from `anchor` to `cursor` (equal: only moves the cursor), as
    // positions of `text`, widened so that no character is split. A
    // preedit goes into the text as it is first, as an app's field does on
    // a reset; the handler is told to leave it (TranslateSession.editBegin).
    function select(anchor, cursor) {
        var all = text
        var a, c
        if (anchor === cursor) {
            a = c = boundaryIn(all, cursor, -1)
        } else {
            a = boundaryIn(all, anchor, anchor < cursor ? -1 : 1)
            c = boundaryIn(all, cursor, anchor < cursor ? 1 : -1)
        }
        if (preedit === "" && a === anchorPosition && c === cursorPosition)
            return
        _begin()
        if (preedit !== "") {
            surroundingText = all
            preedit = ""
        }
        anchorPosition = a
        cursorPosition = c
        _end()
    }

    function selectAll() {
        select(0, text.length)
    }

    // Selects the word at `pos` (or right before it); nothing there: only
    // moves the cursor.
    function selectWordAt(pos) {
        var all = text
        var start = Math.max(0, Math.min(all.length, pos)), end = start
        while (start > 0 && _inWord(all.charAt(start - 1)))
            --start
        while (end < all.length && _inWord(all.charAt(end)))
            ++end
        select(start, end)
    }

    function _inWord(character) {
        return !/[\s.,;:!?()\[\]{}"\u00ab\u00bb\u201c\u201d\u201e\u2026\/\\]/.test(character)
    }
}
