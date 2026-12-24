// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Two quick taps the touch panel reports as one touch: the finger seems to
// jump from the first key to the second between two updates. Jolla's
// keyboard moves the press to the second key and drops the first. Here the
// first key is typed at the jump, as a tap of its own, and the second
// becomes the touch's landing key, so the slide correction (a slide from a
// neighbour types the letter that fits better) leaves it alone.
// Only from a letter to a letter or the spacebar, and only when Jolla's
// keyboard did move the press: not while a long press menu is open or the
// layouts follow the finger. Not straight down either: a flick down may be
// closing the keyboard. Not after a stall: then one update carries a slide.
// The overdue tick of a stall fires before the batched update, so a late
// tick marks the stall for the next 100 ms.
// Jolla's handler runs first: its area connected before this listener.
import QtQuick 2.6
import "toucharea.js" as TouchArea

Item {
    id: split

    property bool active: true        // this layout is the one shown
    property QtObject pager: null     // Jolla's keyboard (not "keyboard": the layout's binding would read itself)
    property QtObject area: null      // toucharea.js: find()
    property real jump: 100           // a move this long in one update is a new tap
    property int characterKey: 1      // KeyType.CharacterKey
    property int stallLimit: 48       // ms without a timer tick: the keyboard was stalled
    property var _points: ({})        // pointId: { x, y, key, done }
    readonly property bool ticking: tick.running
    property double _lastTick: 0
    property double _stallAt: 0       // when a late tick came
    property double _lastActivity: 0  // the last press or update

    Component.onCompleted: if (!area && pager) area = TouchArea.find(pager)
    // A touch a layout swipe took reports no release: stop here.
    onActiveChanged: {
        _points = ({})
        tick.stop()
    }

    // The keyboard closed.
    function reset() {
        touches.reset()
        _points = ({})
        tick.stop()
    }

    // Ticks while fingers move: a late tick means the updates waited. A
    // second without a press or update stops it.
    Timer {
        id: tick
        interval: 16
        repeat: true
        onTriggered: split._tick()
    }
    function _tick() {
        var now = Date.now()
        if (now - _lastTick > stallLimit)
            _stallAt = now
        _lastTick = now
        if (now - _lastActivity > 1000)
            tick.stop()
    }

    KeyTouches {
        id: touches
        listening: split.active
        area: split.area
        pager: split.pager
        onPressed: split._pressed(points)
        onUpdated: split._updated(points)
        onReleased: split._released(points)
    }

    function _letter(key) {
        return key !== null && key !== undefined && key.keyType === characterKey
                && typeof key.text === "string" && key.text.length > 0 && key.text !== " "
    }
    function _space(key) {
        return key !== null && key !== undefined && key.text === " "
    }

    // Jolla's keyboard types and forgets another finger's held letter when a
    // finger presses a new key: that finger's touch types nothing more.
    function _othersDone(pointId) {
        for (var id in _points) {
            var other = _points[id]
            if (Number(id) !== pointId && other.key && other.key.keyType === characterKey)
                other.done = true
        }
    }

    function _pressed(points) {
        _lastTick = _lastActivity = Date.now()
        tick.start()
        for (var i = 0; i < points.length; ++i) {
            var p = points[i]
            var key = pager ? pager.keyAt(p.x, p.y) : null
            if (key)
                _othersDone(p.pointId)
            _points[p.pointId] = { "x": p.x, "y": p.y, "key": key, "done": false }
        }
    }

    function _updated(points) {
        if (!pager)
            return
        var now = Date.now()
        _lastActivity = now
        if (!tick.running) {   // stopped while a finger stayed still: no record of the wait
            tick.start()
            _lastTick = _stallAt = now
        }
        var stalled = now - _lastTick > stallLimit || now - _stallAt < 100
        for (var i = 0; i < points.length; ++i) {
            var p = points[i]
            var was = _points[p.pointId]
            var key = pager.keyAt(p.x, p.y)
            if (!was) {
                _points[p.pointId] = { "x": p.x, "y": p.y, "key": key, "done": false }
                continue
            }
            var dx = p.x - was.x, dy = p.y - was.y
            var moved = key !== was.key
            var splits = moved && !was.done && !stalled && !pager.dragging && !pager.moving
                    && dx * dx + dy * dy >= jump * jump && dy <= Math.abs(dx)
                    && _letter(was.key) && (_letter(key) || _space(key)) && pager.lastPressedKey === key
            if (moved && key && !was.done && pager.lastPressedKey === key)
                _othersDone(p.pointId)
            _points[p.pointId] = { "x": p.x, "y": p.y, "key": key, "done": was.done }
            if (!splits)
                continue
            pager.triggerKey(was.key)
            if (typeof pager.deadKeyAccent === "string")
                pager.deadKeyAccent = ""   // as a release does
            pager.lastInitialKey = key
            if (pager.inputHandler)
                pager.inputHandler.pressedKey = key
        }
    }

    function _released(points) {
        for (var i = 0; i < points.length; ++i)
            delete _points[points[i].pointId]
        var any = false
        for (var id in _points)
            any = true
        if (!any)
            tick.stop()
    }
}
