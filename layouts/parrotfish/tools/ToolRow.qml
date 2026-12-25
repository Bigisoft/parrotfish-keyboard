// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The tool row's keys (ToolKey), one per tool in `tools`, placed by
// Tools.place (split: around the middle strip, `gap`). Not a KeyboardRow:
// Jolla's sizing doesn't fit it. Knows nothing of the layout; activated()
// and offerTaken() tell it.
import QtQuick 2.6
import com.jolla.keyboard 1.0
import Parrotfish.Keyboard 1.0
import "../toucharea.js" as TouchArea

Item {
    id: row

    property var tools: []
    property real gap: 0
    property string openTool: ""
    property bool blocked: false   // voice input, Chinese composing, the translation strip
    property string exempt: ""   // a tool that still taps while blocked (the strip's own key)
    property int delay: 500
    property string offer: ""   // the emoji for an emoticon before the cursor
    property bool current: true   // its layout is the one shown
    // When a character key was last pressed (Clock, ms): for the tap rule.
    property double lastCharacterPress: 0

    signal activated(string tool, bool held)
    signal offerTaken()

    readonly property var _places: Tools.place(tools ? tools.length : 0, width, gap)
    // Shown and in use: listens to the keyboard only then (switch off: no
    // height, nothing to pay).
    readonly property bool _listening: current && visible && height > 0
    on_ListeningChanged: if (!_listening) _forgetAll()

    // Where each touch on the keyboard started and now is (pointId ->
    // { sx, sy, x, y }, in Jolla's touch area): Jolla takes the first key a
    // touch meets as the one it started on, also after a start on no key.
    // _touchSerial changes with them, for the keys' bindings.
    property Item _touchArea: null
    property var _touches: ({})
    property int _touchSerial: 0
    property var _ending: []
    Component.onCompleted: _touchArea = typeof keyboard !== "undefined" ? TouchArea.find(keyboard) : null

    Repeater {
        model: row.tools
        ToolKey {
            id: toolKeyItem
            tool: modelData
            x: row._places[index] ? row._places[index].x : 0
            width: row._places[index] ? row._places[index].width : 0
            height: row.height
            lit: tool === row.openTool
            enabled: !row.blocked || tool === row.exempt
            delay: row.delay
            offer: tool === "emoji" ? row.offer : ""
            lastCharacterPress: row.lastCharacterPress
            touchStartedHere: row.startedOn(toolKeyItem, row._touchSerial)
            fingerDown: row._touchArea ? row.downFrom(toolKeyItem, row._touchSerial) : pressed
            onActivated: row.activated(tool, held)
            onOfferTaken: row.offerTaken()
        }
    }

    Connections {
        target: row._listening && typeof keyboard !== "undefined" ? keyboard : null
        onLastPressedKeyChanged: {
            var key = keyboard.lastPressedKey
            if (key && key.keyType === KeyType.CharacterKey)
                row.lastCharacterPress = Clock.now()
        }
    }

    Connections {
        target: row._listening ? row._touchArea : null
        onPressed: row._touchesDown(touchPoints)
        onUpdated: row._touchesMoved(touchPoints, false)
        onReleased: row._touchesMoved(touchPoints, true)
        onCanceled: row._touchesMoved(touchPoints, true)
    }

    // A lifted touch is forgotten only after Jolla's handler of the same
    // lift, which may come after ours and click a key that asks for it.
    Timer {
        id: forget
        interval: 0
        onTriggered: row._forgetEnded()
    }

    function _touchesDown(points) {
        if (_ending.length > 0)
            _forgetEnded()   // their lift is handled by now; the same id may come back
        for (var i = 0; i < points.length; ++i) {
            var p = points[i]
            _touches[p.pointId] = { "sx": p.x, "sy": p.y, "x": p.x, "y": p.y }
        }
        _touchSerial++
    }

    function _touchesMoved(points, ended) {
        for (var i = 0; i < points.length; ++i) {
            var touch = _touches[points[i].pointId]
            if (!touch)
                continue
            touch.x = points[i].x
            touch.y = points[i].y
            if (ended)
                _ending.push({ "id": points[i].pointId, "touch": touch })
        }
        _touchSerial++
        if (ended)
            forget.restart()
    }

    function _forgetEnded() {
        for (var i = 0; i < _ending.length; ++i) {
            if (_touches[_ending[i].id] === _ending[i].touch)
                delete _touches[_ending[i].id]
        }
        _ending = []
        _touchSerial++
    }

    function _forgetAll() {
        _touches = {}
        _ending = []
        _touchSerial++
    }

    function _inside(key, x, y) {
        var p = key.mapFromItem(_touchArea, x, y)
        return p.x >= 0 && p.x < key.width && p.y >= 0 && p.y < key.height
    }

    // A touch that started on `key` is still down (wherever it is now).
    function downFrom(key, serial) {
        for (var pointId in _touches) {
            if (_inside(key, _touches[pointId].sx, _touches[pointId].sy))
                return true
        }
        return false
    }

    // A touch now on `key` started on it. Without Jolla's touch area: true
    // (the tap rule's other parts still hold). `serial`: for bindings.
    function startedOn(key, serial) {
        if (!_touchArea)
            return true
        for (var pointId in _touches) {
            var t = _touches[pointId]
            if (_inside(key, t.x, t.y) && _inside(key, t.sx, t.sy))
                return true
        }
        return false
    }
}
