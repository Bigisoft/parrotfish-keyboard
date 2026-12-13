// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// How far arrow keys may move the cursor (SpaceCursor.qml). A multi-line
// editor reports only the cursor's paragraph, and passes an arrow key at the
// text's end on to the app. So moves are counted within the paragraph; at its
// end one key goes on as a probe, and the field's report tells whether it
// reached another paragraph. No report: the text's end, where no more keys
// go in that slide (two empty lines in a row look the same).
import QtQuick 2.6
import "spacecursor.js" as Slide

Item {
    id: room

    // surroundingText, cursorPosition, surroundingTextValid, hasSelection
    // (MInputMethodQuick).
    property QtObject field: null
    // How long the field may take to report a move, or the next of several (ms).
    property int reportTime: 300

    // Characters left in the paragraph each way; -1: the field doesn't
    // report its text, keys go without limit.
    property int _left: -1
    property int _right: -1
    // `_left` after each key the field hasn't reported yet.
    property var _unreported: []
    property bool _sliding: false
    // The way of the last probe until the next key, and the field before it.
    property int _probe: 0
    property string _probeText
    property int _probeCursor
    // Paragraphs passed since the slide's start, and where the text's first
    // and last were found.
    property int _paragraph: 0
    property var _first
    property var _last

    signal arrow(int way)            // send this arrow key
    signal ready()                   // a move that had to wait can be tried again
    signal note(string message)      // for the debug log

    // Once the handler has committed the word being typed.
    function begin() {
        stop()
        _sliding = true
        _paragraph = 0
        _first = undefined
        _last = undefined
        _count()
        if (_left >= 0 && field.hasSelection)
            _left = _right = 1   // the first key only drops the selection: then count again
        note("field: length " + field.surroundingText.length + ", cursor " + field.cursorPosition
             + ", room left " + _left + ", right " + _right)
    }

    function stop() {
        _sliding = false
        probeTimer.stop()
        settleTimer.stop()
        reported.stop()
        _probe = 0
    }

    // One character `way` (-1, 1): "moved"; "end" of the text; "wait" for
    // the field's report, then ready().
    function move(way) {
        if (probeTimer.running || settleTimer.running)
            return "wait"
        if ((way < 0 ? _left : _right) !== 0) {
            _probe = 0
            if (_left >= 0) {
                _left += way
                _right -= way
                _unreported.push(_left)
            }
        } else if (_paragraph === (way < 0 ? _first : _last)) {
            return "end"
        } else if (!_settled()) {
            settleTimer.restart()   // else a late report would pass for the probe's answer
            return "wait"
        } else {
            _probe = way
            _probeText = field.surroundingText
            _probeCursor = field.cursorPosition
            probeTimer.restart()
        }
        arrow(way)
        return "moved"
    }

    // Whether the field has reported every move so far.
    function _settled() {
        return _unreported.length === 0 && _characters(0, field.cursorPosition) === _left
                && _characters(field.cursorPosition) === _right
    }

    function _characters(from, to) {
        return Slide.characters(field.surroundingText.substring(from, to))
    }

    function _count() {
        _unreported = []
        var position = field.cursorPosition
        var known = field.surroundingTextValid && position >= 0 && position <= field.surroundingText.length
        _left = known ? _characters(0, position) : -1
        _right = known ? _characters(position) : -1
    }

    function _report() {
        // The field may skip some, reporting only the last of several.
        _unreported.splice(0, _unreported.indexOf(_characters(0, field.cursorPosition)) + 1)
        if (settleTimer.running) {
            if (!_settled()) {
                settleTimer.restart()
                return
            }
            settleTimer.stop()
            ready()
        } else if (_probe !== 0 && (field.surroundingText !== _probeText || field.cursorPosition !== _probeCursor)) {
            // Also after reportTime: the paragraph then wasn't the last.
            probeTimer.stop()
            if (_first === _paragraph && _probe < 0)
                _first = undefined
            else if (_last === _paragraph && _probe > 0)
                _last = undefined
            _paragraph += _probe
            _probe = 0
            _count()
            note("another paragraph: room left " + _left + ", right " + _right)
            ready()
        }
    }

    Connections {
        target: room._sliding ? room.field : null
        onSurroundingTextChanged: reported.restart()
        onCursorPositionChanged: reported.restart()
    }

    // Text and cursor come as two signals: read them together.
    Timer {
        id: reported
        interval: 0
        onTriggered: room._report()
    }

    Timer {
        id: probeTimer
        interval: room.reportTime
        onTriggered: {
            if (room._probe < 0)
                room._first = room._paragraph
            else
                room._last = room._paragraph
            room.note("no report: the text's end")
            room.ready()
        }
    }

    // The field shows something else than the count (the app changed the
    // text, a selection): count again.
    Timer {
        id: settleTimer
        interval: room.reportTime
        onTriggered: {
            room._count()
            room.ready()
        }
    }
}
