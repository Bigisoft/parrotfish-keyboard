// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Swipe from letter to letter to type a word. Touches as in
// BackspaceDrag.qml: once the finger has left its first key the touch is
// cancelled in Jolla's keyboard (no key clicks, no accents, no swipe down
// that closes the keyboard). The handler gets the path at lift-off.
// Created only while the setting is on (ParrotfishKeyboard.qml).
import QtQuick 2.6
import Sailfish.Silica 1.0
import com.jolla.keyboard 1.0
import QtFeedback 5.0
import Parrotfish.Keyboard 1.0
import "toucharea.js" as TouchArea
import "swipeloop.js" as SwipeLoop

Item {
    id: swipeTyping

    property Item layout: null

    readonly property real _keyWidth: layout ? layout.width / 10 : 1
    // How far the finger goes before a touch is a swipe, in key widths.
    readonly property real _startDistance: 0.9
    // A first move longer than this between two events is two quick taps
    // that arrived as one touch.
    readonly property real _tapJump: 1.6

    property Item _touchArea: null
    property int _pointId: -1   // the touch that started on a letter; -1 if none
    property bool _swiping: false
    property real _startX
    property real _startY
    property Item _startKey: null
    property double _pressTime: 0
    property var _path: []      // x, y, x, y... in the layout's coordinates
    // Jolla's key-press buzz is muted after the touch's own until it ends:
    // no second buzz when the finger reaches the next key before the swipe
    // starts (the first move can already be there).
    property bool _muted: false
    property int _jollaEffect: 0
    property var _loops: []     // {x, y, letter}: the looped keys, x and y their dot's
    property int _loopFrom: 0   // the path's point after the last loop
    // For the debug log.
    property int _events: 0
    property double _lastTime: 0
    property int _longestGap: 0
    property real _longestJump: 0

    Component.onCompleted: _touchArea = TouchArea.find(keyboard)
    Component.onDestruction: _stop()

    KeyTouches {
        listening: swipeTyping._touchArea !== null && keyboard.layout === swipeTyping.layout
        area: swipeTyping._touchArea
        pager: keyboard
        onPressed: swipeTyping._pressed(points)
        onUpdated: swipeTyping._updated(points)
        onReleased: swipeTyping._released(points, canceled)
    }

    SwipeTrail {
        id: trail

        // Over the whole layout, wherever its column puts this item.
        x: -parent.x
        y: -parent.y
        width: swipeTyping.layout ? swipeTyping.layout.width : 0
        height: swipeTyping.layout ? swipeTyping.layout.height : 0
        color: Theme.highlightColor
        lineWidth: Theme.paddingMedium
        length: 4 * swipeTyping._keyWidth
        opacity: swipeTyping._swiping ? 0.8 : 0
        Behavior on opacity {
            enabled: !swipeTyping._swiping
            FadeAnimation { duration: 150 }
        }

        Repeater {
            model: swipeTyping._loops
            Rectangle {
                x: modelData.x - width / 2
                y: modelData.y - height / 2
                width: Theme.paddingMedium * 1.5
                height: width
                radius: width / 2
                color: Theme.highlightColor
            }
        }
    }

    function _handler() {
        var handler = keyboard.inputHandler
        return handler && typeof handler.swipeWord === "function" && handler.canSwipe() ? handler : null
    }

    function _letterAt(point) {
        var attributes = layout.attributes
        if (attributes.inSymView || attributes.inSymView2 || typeof keyboard.keyAt !== "function")
            return null
        var key = keyboard.keyAt(point.x, point.y)
        var handler = keyboard.inputHandler   // can change mid-swipe (focus, a password field)
        return key && key.keyType === KeyType.CharacterKey && typeof key.text === "string" && key.text.length === 1
                && handler && handler.engine && handler.engine.isLetter(key.text) ? key : null
    }

    function _pressed(points) {
        if (_pointId !== -1) {
            var muted = _muted
            if (_swiping)
                _finish()   // a second finger: the swipe is done
            _stop()
            if (muted && typeof buttonPressEffect !== "undefined")
                buttonPressEffect.play()   // its press, which Jolla's handler played muted
            return
        }
        if (points.length !== 1 || keyboard.languageSelectionPopupVisible || !_handler())
            return
        _mute(false)   // a touch whose end never came
        var key = _letterAt(points[0])
        if (!key)
            return
        _pointId = points[0].pointId
        _startKey = key
        _startX = points[0].x
        _startY = points[0].y
        _pressTime = Date.now()
        _lastTime = _pressTime
        _events = 0
        _longestGap = 0
        _longestJump = 0
        _path = []
        _loops = []
        _loopFrom = 0
        trail.clear()
        _add(points[0])
        _mute(true)   // Jolla's handler has played this press already
        // A touch that starts here never swipes to another layout; Jolla's
        // keyboard allows it again when all fingers lift.
        keyboard.interactive = false
    }

    function _updated(points) {
        var point = _pointId !== -1 ? TouchArea.point(points, _pointId) : null
        if (!point)
            return
        var now = Date.now()
        var n = _path.length
        var p = layout.mapFromItem(_touchArea, point.x, point.y)
        var jump = Math.sqrt(Math.pow(p.x - _path[n - 2], 2) + Math.pow(p.y - _path[n - 1], 2)) / _keyWidth
        ++_events
        _longestGap = Math.max(_longestGap, now - _lastTime)
        _longestJump = Math.max(_longestJump, jump)
        _lastTime = now
        if (!_swiping) {
            if (jump > _tapJump) {
                _log("not a swipe: a jump of " + jump.toFixed(1) + " keys after " + (now - _pressTime) + " ms")
                _stop()
                return
            }
            // A finger that rests opens the long-press menu.
            if (now - _pressTime > 0.9 * layout.longPressDelay) {
                _stop()
                return
            }
        }
        _add(point)
        if (!_swiping && _leftKey(point) && _handler()) {
            _swiping = true
            keyboard.cancelTouchPoint(_pointId)
        }
    }

    function _leftKey(point) {
        var dx = point.x - _startX, dy = point.y - _startY
        if (Math.sqrt(dx * dx + dy * dy) < _startDistance * _keyWidth)
            return false
        var p = _startKey.mapFromItem(_touchArea, point.x, point.y)
        return p.x < 0 || p.y < 0 || p.x >= _startKey.width || p.y >= _startKey.height
    }

    function _add(point) {
        var p = layout.mapFromItem(_touchArea, point.x, point.y)
        _path.push(p.x, p.y)
        trail.add(p.x, p.y)
        _takeLoop()
    }

    // A loop that ends at the newest point, on a letter: kept in _loops, and
    // its points become one at its middle.
    function _takeLoop() {
        var loop = SwipeLoop.find(_path, _loopFrom, _keyWidth)
        if (loop)
            _addLoop(loop.from, loop.to)
    }

    function _addLoop(from, to) {
        var cx = 0, cy = 0
        for (var i = from; i <= to; ++i) {
            cx += _path[2 * i]
            cy += _path[2 * i + 1]
        }
        cx /= to - from + 1
        cy /= to - from + 1
        var key = _letterAt(_touchArea.mapFromItem(layout, cx, cy))
        if (!key)
            return
        _path = _path.slice(0, 2 * from).concat([cx, cy])
        _loopFrom = from
        var dot = key.mapToItem(layout, key.width / 2, key.height * 0.2)
        var loops = _loops.slice()
        loops.push({"x": dot.x, "y": dot.y, "letter": key.text.toLowerCase()})
        _loops = loops
        _log("loop on a key after " + (Date.now() - _pressTime) + " ms")
    }

    function _released(points, canceled) {
        var point = _pointId !== -1 ? TouchArea.point(points, _pointId) : null
        if (!point)
            return
        if (_swiping && !canceled) {
            _add(point)
            _finish()
        }
        _stop()
        if (canceled)
            keyboard.interactive = true
    }

    function _finish() {
        var duration = Date.now() - _pressTime
        _log(_events + " moves in " + duration + " ms, longest gap " + _longestGap + " ms, longest step "
             + _longestJump.toFixed(2) + " keys")
        var handler = _handler()
        if (!handler)
            return
        try {
            var doubles = ""
            for (var i = 0; i < _loops.length; ++i)
                doubles += _loops[i].letter
            handler.swipeWord(_path, doubles)
        } catch (e) {
            console.warn("parrotfish: " + e)
        }
    }

    // jolla-keyboard.qml's buttonPressEffect: no effect while muted.
    function _mute(on) {
        if (typeof buttonPressEffect === "undefined" || on === _muted)
            return
        if (on) {
            _jollaEffect = buttonPressEffect.effect
            buttonPressEffect.effect = ThemeEffect.Undefined
        } else {
            buttonPressEffect.effect = _jollaEffect
        }
        _muted = on
    }

    function _stop() {
        _mute(false)
        _pointId = -1
        _swiping = false
        _startKey = null
        _path = []
    }

    // Logs only with the debug file; never letters.
    function _log(message) {
        var handler = keyboard.inputHandler
        if (handler && handler.engine && typeof handler.engine.log === "function")
            handler.engine.log("swipe: " + message)
    }
}
