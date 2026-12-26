// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The touches of Jolla's keyboard, listened to without taking them, for the
// drags that start on a key. Jolla's touch area isn't told when a layout
// swipe takes a touch: it goes on with the finger's next one as the same
// touch and reports no press. That press is made up here.
import QtQuick 2.6

Item {
    id: touches

    property bool listening: true
    property QtObject area: null    // toucharea.js: find()
    property QtObject pager: null   // Jolla's keyboard: takes touches while interactive, then is moving

    signal pressed(var points)
    signal updated(var points)
    signal released(var points, bool canceled)

    // Fingers down now: not those a layout swipe took (their release isn't reported).
    readonly property int held: _down.length - _taken.length

    property var _down: []    // ids of the touches Jolla's area has
    property var _taken: []   // those of them a layout swipe may have taken
    function reset() {
        _down = []
        _taken = []
    }

    function _ids(points) {
        var ids = []
        for (var i = 0; i < points.length; ++i)
            ids.push(points[i].pointId)
        return ids
    }

    function _without(list, ids) {
        return list.filter(function(id) { return ids.indexOf(id) < 0 })
    }

    function _press(points) {
        var ids = _ids(points)
        _down = _without(_down, ids).concat(ids)
        _taken = _without(_taken, ids)
        pressed(points)
    }

    function _end(points, canceled) {
        var ids = _ids(points)
        _down = _without(_down, ids)
        _taken = _without(_taken, ids)
        released(points, canceled)
    }

    Connections {
        target: touches.pager
        // At the end too: a quick second swipe is taken while it still moves.
        onMovingChanged: if (touches.pager.interactive) touches._taken = touches._down
    }

    Connections {
        target: touches.listening ? touches.area : null
        onPressed: touches._press(touchPoints)
        onUpdated: {
            var again = []
            for (var i = 0; i < touchPoints.length; ++i) {
                if (touches._taken.indexOf(touchPoints[i].pointId) >= 0)
                    again.push(touchPoints[i])
            }
            if (again.length > 0)
                touches._press(again)
            touches.updated(touchPoints)
        }
        onReleased: touches._end(touchPoints, false)
        onCanceled: touches._end(touchPoints, true)
    }
}
