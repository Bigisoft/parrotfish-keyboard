// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Two quick taps the touch panel reports as one touch: the finger seems to
// jump from the first key to the second between two updates. Jolla's
// keyboard moves the press to the second key and drops the first. Here the
// first key is typed at the jump, as a tap of its own, and the second
// becomes the touch's landing key, so the slide correction (a slide from a
// neighbour types the letter that fits better) leaves it alone.
// Only from a letter to a letter, and only when Jolla's keyboard did move the
// press: not while a long press menu is open or the layouts follow the finger.
// Jolla's handler runs first: its area connected before this listener.
import QtQuick 2.6
import "toucharea.js" as TouchArea

Item {
    id: split

    property bool active: true        // this layout is the one shown
    property QtObject keyboard: null  // Jolla's keyboard
    property QtObject area: null      // toucharea.js: find()
    property real jump: 100           // a move this long in one update is a new tap
    property int characterKey: 1      // KeyType.CharacterKey
    property var _points: ({})        // pointId: { x, y, key }

    Component.onCompleted: if (!area && keyboard) area = TouchArea.find(keyboard)
    onActiveChanged: reset()

    function reset() {
        _points = ({})
    }

    KeyTouches {
        listening: split.active
        area: split.area
        pager: split.keyboard
        onPressed: split._pressed(points)
        onUpdated: split._updated(points)
        onReleased: split._released(points)
    }

    function _letter(key) {
        return key !== null && key !== undefined && key.keyType === characterKey
                && typeof key.text === "string" && key.text.length > 0 && key.text !== " "
    }

    function _pressed(points) {
        for (var i = 0; i < points.length; ++i) {
            var p = points[i]
            _points[p.pointId] = { "x": p.x, "y": p.y, "key": keyboard ? keyboard.keyAt(p.x, p.y) : null }
        }
    }

    function _updated(points) {
        if (!keyboard)
            return
        for (var i = 0; i < points.length; ++i) {
            var p = points[i]
            var was = _points[p.pointId]
            var key = keyboard.keyAt(p.x, p.y)
            _points[p.pointId] = { "x": p.x, "y": p.y, "key": key }
            if (!was || keyboard.dragging || keyboard.moving)
                continue
            var dx = p.x - was.x, dy = p.y - was.y
            if (dx * dx + dy * dy < jump * jump || was.key === key || !_letter(was.key) || !_letter(key)
                    || keyboard.lastPressedKey !== key)
                continue
            keyboard.triggerKey(was.key)
            keyboard.lastInitialKey = key
            if (keyboard.inputHandler && !keyboard.inputHandler.pressedKey)
                keyboard.inputHandler.pressedKey = key
        }
    }

    function _released(points) {
        for (var i = 0; i < points.length; ++i)
            delete _points[points[i].pointId]
    }
}
