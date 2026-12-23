// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Layout swipes only for a deliberate swipe. Jolla's keyboard, a PagedView,
// takes a touch once it moves past its drag threshold, which it reads on
// every move: the layout keeps that threshold out of reach until `open`.
// A touch opens it when it landed alone after a pause, no other finger
// landed since, no update jumped a key or more (two taps the panel reports
// as one touch) and it went `distance` sideways, twice as far as up or down.
// Closed is the default: a missed event or a late timer costs a swipe, never
// a key. The pause is counted in timer ticks, so a stall can't fake one.
import QtQuick 2.6
import "toucharea.js" as TouchArea

Item {
    id: gate

    property bool active: true        // this layout is the one shown
    property QtObject area: null      // toucharea.js: find()
    property QtObject pager: null     // Jolla's keyboard
    property real distance: 100       // sideways travel before the layouts follow the finger
    property int quietTime: 300       // ms without a press or release before a touch may swipe
    property bool debug: false        // TypingDiag: the typing diagnostics
    property bool shown: true         // the keyboard is up (TypingDiag's lag timer)
    property real themeDragDistance: 0
    readonly property Item diag: typingDiag
    readonly property bool open: _open
    property bool _open: false
    property int _id: -1              // the touch that may become a swipe
    property real _x0: 0
    property real _y0: 0
    property real _x: 0
    property real _y: 0
    property bool _quiet: true
    property int _ticks: 0

    Component.onCompleted: if (!area && pager) area = TouchArea.find(pager)
    // Hidden: closed, but KeyTouches keeps the fingers a swipe took, whose next
    // touch on the layout shown again may swipe. Only reset() (the keyboard
    // closing) forgets them.
    onActiveChanged: if (!active) _drop()

    // After a stall the timer fires once, and the touches that waited are
    // handled before its next tick.
    Timer {
        id: tick
        interval: Math.max(1, gate.quietTime / 3)
        repeat: true
        onTriggered: gate._tick()
    }
    function _tick() {
        if (++_ticks >= 3) {
            _quiet = true
            tick.stop()
        }
    }
    function _activity() {
        _quiet = false
        _ticks = 0
        tick.restart()
    }

    KeyTouches {
        id: touches
        area: gate.area
        pager: gate.pager
        onPressed: {
            var quiet = gate._quiet
            gate._pressed(points)
            if (typingDiag.recording)
                typingDiag.touch("press", points, quiet, touches.held)
        }
        onUpdated: {
            var quiet = gate._quiet
            gate._updated(points)
            if (typingDiag.recording)
                typingDiag.touch("update", points, quiet, touches.held)
        }
        onReleased: {
            var quiet = gate._quiet
            gate._released(points)
            if (typingDiag.recording)
                typingDiag.touch(canceled ? "cancel" : "release", points, quiet, touches.held)
        }
    }

    TypingDiag {
        id: typingDiag
        debug: gate.debug
        active: gate.active
        shown: gate.shown
        pager: gate.pager
        owner: gate
        themeDragDistance: gate.themeDragDistance
    }

    Connections {
        target: gate.pager
        // a swipe, not typing
        onMovingChanged: {
            if (gate.pager.moving) {
                gate._quiet = true
                tick.stop()
            }
        }
        // the swipe's finger lifted: Jolla's area reports no release
        onDraggingChanged: if (!gate.pager.dragging) gate._drop()
    }

    function reset() {
        touches.reset()
        _drop()
        _quiet = true
        _ticks = 0
        tick.stop()
    }

    function _drop() {
        _id = -1
        _open = false
    }

    function _pressed(points) {
        var quiet = _quiet
        _activity()
        if (!active || !pager || pager.dragging)
            return
        if (touches.held === 1 && points.length === 1 && quiet) {
            _id = points[0].pointId
            _x0 = _x = points[0].x
            _y0 = _y = points[0].y
            _open = false
        } else {
            _drop()   // another finger, or typing
        }
    }

    function _updated(points) {
        if (_id === -1 || _open)
            return
        var p = TouchArea.point(points, _id)
        if (!p)
            return
        var sx = p.x - _x, sy = p.y - _y
        _x = p.x
        _y = p.y
        if (sx * sx + sy * sy >= distance * distance) {
            _id = -1   // two taps read as one touch
            return
        }
        var dx = Math.abs(p.x - _x0), dy = Math.abs(p.y - _y0)
        if (dx >= distance && dx >= 2 * dy) {
            _open = true
            if (typingDiag.recording)
                typingDiag.gateOpened(_id, p.x - _x0, p.y - _y0)
        }
    }

    function _released(points) {
        _activity()
        if (pager && pager.dragging)
            return
        if (touches.held === 0 || TouchArea.point(points, _id))
            _drop()
    }
}
