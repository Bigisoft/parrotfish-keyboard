// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Slide on the spacebar to move the cursor (spacecursor.js has the
// numbers); touches as in BackspaceDrag.qml. Cancelling Jolla's touch also
// stops its long-press timer. How far the cursor may go: CursorRoom.qml. Not
// in Android apps: they ignore every cursor move a keyboard can send.
import QtQuick 2.6
import QtFeedback 5.0
import Sailfish.Silica 1.0
import com.meego.maliitquick 1.0
import Nemo.Configuration 1.0
import Parrotfish.Keyboard 1.0
import "toucharea.js" as TouchArea
import "spacecursor.js" as Slide

Item {
    id: spaceCursor

    property Item key: parent
    // The Parrotfish layout: its spacebar menu (voice) may hold the touch.
    property Item layout: null
    readonly property bool active: _on(config.value) && _touchArea !== null
    readonly property bool _repeatOn: _on(repeatConfig.value)

    readonly property real _keyWidth: keyboard.layout ? keyboard.layout.width / 10 : width / 4
    // Characters closer together than this (ms) count as fast: one stronger
    // pulse, then quiet.
    readonly property int _fastInterval: 166

    property Item _touchArea: null
    property int _pointId: -1   // the touch that started on this key; -1 if none
    property real _startX
    property real _startY
    property bool _sliding: false
    property QtObject _handler: null   // the handler told of the slide
    // The field the cursor moves in: the keyboard's handler's (the
    // translation strip's while it is open), else the app's.
    readonly property QtObject _field: keyboard.inputHandler && keyboard.inputHandler.field ? keyboard.inputHandler.field : MInputMethodQuick
    property int _way: 0               // the way it last went: -1 or 1; 0 not yet
    // Finger movement not yet turned into characters; where and when the
    // finger was last seen; its smoothed speed.
    property real _pending: 0
    property real _lastX
    property double _lastTime: 0
    property real _speed: 0
    // Past an end (edge repeat): -1 or 1, else 0.
    property int _dir: 0
    property double _lastMove: 0
    property bool _fast: false
    // For the debug log.
    property int _sent: 0
    property int _refused: 0

    anchors.fill: parent

    Component.onCompleted: _touchArea = TouchArea.find(keyboard)

    function _on(value) {
        return value === true || value === "true"
    }

    ConfigurationValue {
        id: config
        key: "/apps/parrotfish-keyboard/space-cursor"   // false, true (experimental)
        defaultValue: false
    }
    ConfigurationValue {
        id: repeatConfig
        key: "/apps/parrotfish-keyboard/space-cursor-repeat"   // false, true
        defaultValue: false
    }

    KeyTouches {
        listening: spaceCursor.active
        area: spaceCursor._touchArea
        pager: keyboard
        onPressed: spaceCursor._pressed(points)
        onUpdated: spaceCursor._updated(points)
        onReleased: spaceCursor._released(points, canceled)
    }

    // Maliit's focus changes, not the field's: the translation strip
    // never tells one.
    Connections {
        target: spaceCursor._pointId !== -1 ? MInputMethodQuick : null
        onFocusTargetChanged: spaceCursor._stop()
    }

    CursorRoom {
        id: room
        field: spaceCursor._field
        onArrow: {
            ++spaceCursor._sent
            spaceCursor._field.sendKey(way < 0 ? Qt.Key_Left : Qt.Key_Right, 0, "", Maliit.KeyClick)
        }
        onReady: spaceCursor._moveSteps()
        onNote: spaceCursor._log(message)
    }

    Timer {
        id: repeatTimer
        repeat: true
        onTriggered: spaceCursor._repeat()
    }

    ThemeEffect {
        id: tickEffect
        effect: ThemeEffect.PressWeak   // as Jolla's key presses
    }

    ThemeEffect {
        id: fastEffect
        effect: ThemeEffect.PressStrong
    }

    // The room an arrow takes at each end of the spacebar.
    readonly property real arrowRoom: _inset + arrowMetrics.advanceWidth
    readonly property real _inset: (keyboard.layout && keyboard.layout.keyGap !== undefined
                                    ? keyboard.layout.keyGap : Theme.paddingMedium) + Theme.paddingSmall
    TextMetrics {
        id: arrowMetrics
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeLarge
        font.bold: true
        text: "‹"
    }

    Repeater {
        model: [-1, 1]

        Label {
            readonly property bool repeating: spaceCursor._dir === modelData

            text: modelData < 0 ? "‹" : "›"
            x: modelData < 0 ? spaceCursor._inset : spaceCursor.width - spaceCursor._inset - width
            anchors.verticalCenter: parent.verticalCenter
            font.pixelSize: Theme.fontSizeLarge
            font.bold: repeating
            color: repeating ? spaceCursor.key.palette.highlightColor : spaceCursor.key.palette.primaryColor
            opacity: spaceCursor._pointId === -1 || spaceCursor._way === -modelData ? 0
                     : (repeating ? 1 : (spaceCursor._way === modelData ? 0.7 : 0.4))
            Behavior on opacity { NumberAnimation { duration: 150 } }
        }
    }

    function _menuOpen() {
        return keyboard.languageSelectionPopupVisible === true || (layout !== null && layout.spaceMenuOpen === true)
    }

    function _allowed() {
        if (FieldText.android(_field))
            return false
        var handler = keyboard.inputHandler
        return !handler || typeof handler.canSlideCursor !== "function" || handler.canSlideCursor()
    }

    function _pressed(points) {
        if (_pointId !== -1) {
            _stop()   // a second finger types: no slide goes on, or starts, under it
            return
        }
        if (!key.visible || key.width <= 0 || !TouchArea.within(key, keyboard.layout)
                || _menuOpen() || !_allowed())
            return
        for (var i = 0; i < points.length; ++i) {
            var p = mapFromItem(_touchArea, points[i].x, points[i].y)
            if (p.x >= 0 && p.x < width && p.y >= 0 && p.y < height) {
                _pointId = points[i].pointId
                _startX = p.x
                _startY = p.y
                _lastX = p.x
                _lastTime = Date.now()
                _way = 0
                _sliding = false
                _lastMove = 0
                // A touch that starts here never swipes to another layout;
                // Jolla's keyboard allows it again when all fingers lift.
                keyboard.interactive = false
                return
            }
        }
    }

    function _updated(points) {
        var point = _pointId !== -1 ? TouchArea.point(points, _pointId) : null
        if (!point)
            return
        if (_menuOpen()) {
            _stop()   // a long press opened a menu: the touch is the menu's
            return
        }
        var p = mapFromItem(_touchArea, point.x, point.y)
        var dx = p.x - _startX
        var now = Date.now()
        var moved = (p.x - _lastX) / _keyWidth
        if (!_sliding) {
            if (!_start(p, dx))
                return
            moved = 0
        } else {
            _speed = Slide.smoothSpeed(_speed, moved, now - _lastTime)
        }
        _lastX = p.x
        _lastTime = now
        if (_repeatOn && _edgeRepeat(p, dx))
            return
        _pending += moved / Slide.charDistance * Slide.gain(_speed)
        _moveSteps()
    }

    // The whole characters in _pending; those that must wait stay there, so
    // that moving back meanwhile cancels them.
    function _moveSteps() {
        var steps = Slide.whole(_pending)
        var way = steps < 0 ? -1 : 1
        while (steps !== 0 && _moveOne(way)) {
            steps -= way
            _pending -= way
        }
    }

    // Whether the slide has started (at `p`, `dx` from the touch's start).
    function _start(p, dx) {
        var up = Math.abs(p.y - _startY)
        if (up > Slide.startDistance * _keyWidth && up > Math.abs(dx)) {
            _pointId = -1   // a swipe down to close the keyboard, or a slip
            return false
        }
        if (Math.abs(dx) < Slide.startDistance * _keyWidth || Math.abs(dx) < up)
            return false
        if (!_begin()) {
            _pointId = -1
            return false
        }
        _sliding = true
        keyboard.cancelTouchPoint(_pointId)   // releases the key without a space
        key.pressed = true                    // still held: keep it lit
        _speed = 0
        _pending = dx < 0 ? -1 : 1            // the first character, however fast
        _moveSteps()
        return true
    }

    // Past an end, towards where the finger went, the cursor keeps moving at
    // the rate it came with. Whether the finger is past an end or just came
    // back from there.
    function _edgeRepeat(p, dx) {
        var dir = p.x < 0 && dx < 0 ? -1 : (p.x > width && dx > 0 ? 1 : 0)
        if (dir !== 0) {
            if (dir !== _dir) {
                _stopRepeat()
                _dir = dir
                repeatTimer.interval = Slide.edgeInterval(_speed)
                repeatTimer.start()
            }
            return true
        }
        if (_dir === 0)
            return false
        _stopRepeat()   // back on the spacebar: step by step again
        _pending = 0
        return true
    }

    function _begin() {
        if (!_allowed())
            return false
        var handler = keyboard.inputHandler
        _handler = handler && typeof handler.cursorSlideBegin === "function" ? handler : null
        _sent = 0
        _refused = 0
        if (_handler)
            _handler.cursorSlideBegin()
        room.begin()
        return true
    }

    // One character past an end, at the rate the finger came with.
    function _repeat() {
        _moveOne(_dir)
    }

    function _stopRepeat() {
        repeatTimer.stop()
        _dir = 0
    }

    // Whether the move is done with; false: it must wait (room.ready()).
    function _moveOne(dir) {
        _way = dir
        var result = room.move(dir)
        if (result === "moved")
            _haptics()
        else if (result === "end")
            ++_refused
        return result !== "wait"
    }

    // A tick per character; one stronger pulse where they come fast.
    function _haptics() {
        var now = Date.now()
        var fast = now - _lastMove < _fastInterval
        if (!fast)
            tickEffect.play()
        else if (!_fast)
            fastEffect.play()
        _fast = fast
        _lastMove = now
    }

    // Through the handler's engine, which logs only with the debug file.
    function _log(message) {
        var handler = keyboard.inputHandler
        if (handler && handler.engine && typeof handler.engine.log === "function")
            handler.engine.log("space cursor: " + message)
    }

    function _released(points, canceled) {
        if (_pointId === -1 || !TouchArea.point(points, _pointId))
            return
        _stop()
        if (canceled)
            keyboard.interactive = true
    }

    function _stop() {
        _stopRepeat()
        room.stop()
        _fast = false
        var sliding = _sliding
        _pointId = -1
        _sliding = false
        if (!sliding)
            return
        key.pressed = false
        _log(_sent + " moves sent, " + _refused + " refused at an end of the text")
        var handler = _handler
        _handler = null
        if (handler && typeof handler.cursorSlideEnd === "function") {
            try {
                handler.cursorSlideEnd()
            } catch (e) {
                console.warn("parrotfish: " + e)
            }
        }
    }
}
