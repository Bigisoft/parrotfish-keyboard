// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Typing diagnostics for test builds, off unless the dconf key
// /apps/parrotfish-keyboard/debug-swipe is true. They log to the journal,
// every line starting "pf-swipe: ", and keep the last `size` events (touches
// as SwipeGate hears them, keys pressed and clicked, the text the field got,
// stalls of the event loop) to dump when something worth a look happens: a
// single update that jumps half a key or more (two taps read as one touch,
// a lost letter), Backspace soon after one, a layout swipe starting, the
// layout shown changing (and by which way). Off, nothing is recorded: every
// entry point returns at once and no binding or timer runs.
import QtQuick 2.6

Item {
    id: diag

    property bool debug: false        // the dconf key
    property bool active: true        // this layout is the one shown
    property bool shown: true         // the keyboard is up
    property QtObject pager: null     // Jolla's keyboard
    property QtObject owner: null     // SwipeGate: distance, open, _quiet, _id
    property real themeDragDistance: 0
    property int size: 40             // events kept
    property bool toConsole: true     // tests listen to logged() only
    readonly property bool recording: debug && active

    signal logged(string text)

    property var _buf: []
    property var _last: ({})          // per touch: { x, y, t0 }
    property int _seq: 0
    property real _thr: 0
    property real _dragAt: 0
    property real _menuAt: 0
    property real _popupAt: 0
    property real _jumpAt: 0
    property real _tickAt: 0
    property string _dragSnap: ""
    property string _way: ""
    property real _wayAt: 0

    // The event loop's pulse: a tick late by more than 120 ms is a stall.
    readonly property Timer _lag: Timer {
        interval: 50
        repeat: true
        running: diag.recording && diag.shown
        onTriggered: diag.lagCheck(Date.now())
        onRunningChanged: diag._tickAt = 0
    }

    Component.onCompleted: if (recording) env("loaded")
    onDebugChanged: {
        if (debug) {
            if (active)
                env("debug on")
        } else {
            _forget()
        }
    }
    onActiveChanged: {
        if (!debug)
            return
        if (active) {
            env("layout shown")
        } else {
            dump("layout left")
            _forget()
        }
    }

    function _halfKey() {
        return (owner ? owner.distance : 100) / 2
    }

    function _forget() {
        _buf = []
        _last = ({})
        _jumpAt = 0
    }

    function log(text) {
        var line = "pf-swipe: " + text
        if (toConsole)
            console.warn(line)   // console.log is debug level, which Sailfish's logging rules may hide
        logged(line)
    }

    function _rec(entry) {
        entry.t = Date.now()
        _buf.push(entry)
        while (_buf.length > size)
            _buf.shift()
        return entry
    }

    function _keyName(key) {
        if (!key)
            return "(none)"
        if (typeof key.text === "string" && key.text.length > 0)
            return key.text
        if (typeof key.caption === "string" && key.caption.length > 0)
            return key.caption
        if (key.key === Qt.Key_Backspace)
            return "Backspace"
        if (key.key === Qt.Key_Shift)
            return "Shift"
        return "key " + key.key
    }

    function _format(e, now) {
        var s = (e.t - now) + "ms " + (e.kind === "touch" ? e.type : e.kind)
        if (e.kind === "touch") {
            s += " id=" + e.id + " x=" + e.x + " y=" + e.y + " held=" + e.held
                    + " quiet=" + (e.quiet ? 1 : 0) + " open=" + (e.open ? 1 : 0)
                    + " cand=" + e.cand + " int=" + (e.inter ? 1 : 0)
            if (e.jump)
                s += " JUMP=" + e.jump
            if (e.v)
                s += " v=" + e.v
        } else if (e.text !== undefined) {
            s += " " + JSON.stringify(e.text)
        }
        return s
    }

    function env(reason) {
        if (!pager)
            return
        _thr = pager.dragThreshold
        log("env (" + reason + ") startDrag=" + themeDragDistance + " threshold=" + pager.dragThreshold
            + " jolla=" + (themeDragDistance * 2) + " width=" + pager.width + " height=" + pager.height
            + " distance=" + (owner ? owner.distance : "?") + " quietTime=" + (owner ? owner.quietTime : "?")
            + " tick=" + (owner ? Math.max(1, owner.quietTime / 3) : "?") + " halfKey=" + _halfKey())
    }

    // SwipeGate, after it handled `points`; `quiet` as it was before.
    function touch(type, points, quiet, held) {
        if (!recording)
            return
        var half = _halfKey()
        for (var i = 0; i < points.length; ++i) {
            var p = points[i]
            var e = { "kind": "touch", "type": type, "id": p.pointId, "x": Math.round(p.x), "y": Math.round(p.y),
                      "held": held, "quiet": quiet, "open": owner ? owner.open : false,
                      "cand": owner ? owner._id : -1, "inter": pager ? pager.interactive : false }
            if (p.velocity && (p.velocity.x || p.velocity.y))
                e.v = Math.round(p.velocity.x) + "," + Math.round(p.velocity.y)
            var last = _last[p.pointId]
            if (type === "update" && last) {
                var dx = p.x - last.x, dy = p.y - last.y
                var d = Math.sqrt(dx * dx + dy * dy)
                if (d >= half)
                    e.jump = Math.round(d)
            }
            _rec(e)
            if (type === "press")
                _last[p.pointId] = { "x": p.x, "y": p.y, "t0": e.t }
            else if (type === "update" && last)
                _last[p.pointId] = { "x": p.x, "y": p.y, "t0": last.t0 }
            else if (type !== "update")
                delete _last[p.pointId]
            if (e.jump)
                _jump(e)
        }
    }

    function _jump(e) {
        _jumpAt = e.t
        log("jump " + e.jump + "px id=" + e.id + " held=" + e.held + " (half a key: " + _halfKey() + "px)")
        var now = Date.now()
        for (var i = Math.max(0, _buf.length - 8); i < _buf.length; ++i)
            log("  last " + _format(_buf[i], now))
    }

    function gateOpened(id, dx, dy) {
        if (!recording)
            return
        var last = _last[id]
        _rec({ "kind": "gate-open" })
        log("gate open dx=" + Math.round(dx) + " dy=" + Math.round(dy) + " distance=" + (owner ? owner.distance : "?")
            + (last ? " after=" + (Date.now() - last.t0) + "ms" : ""))
    }

    // Jolla's lastPressedKey: the key under a finger, null once it lifts.
    function keyPressed(key) {
        if (!recording)
            return
        _rec({ "kind": "key", "text": _keyName(key) })
        if (key && key.key === Qt.Key_Backspace && _jumpAt > 0) {
            var soon = Date.now() - _jumpAt <= 1500
            _jumpAt = 0
            if (soon)
                dump("backspace after jump")
        }
    }

    function click(text) {
        if (recording)
            _rec({ "kind": "click", "text": text })
    }

    // What the field got: "commit" (the text before the cursor), "preedit".
    function fieldText(kind, value) {
        if (recording)
            _rec({ "kind": kind, "text": value })
    }

    function note(kind, detail) {
        if (!recording)
            return
        if (kind === "layout-menu")
            _menuAt = _sawWay("layout-menu")
        log(kind + (detail ? " " + detail : ""))
    }

    function lagCheck(now) {
        if (!recording)
            return
        var gap = now - _tickAt
        if (_tickAt > 0 && gap > 120 && gap < 60000) {
            _rec({ "kind": "lag", "text": gap + "ms" })
            log("lag " + gap + "ms")
        }
        _tickAt = now
    }

    // The way the layout last changed hands: the latest of a swipe, the
    // layout menu and Jolla's popup within 3 s, else "other".
    function _path(now) {
        if (pager && pager.dragging)
            return "swipe"
        if (pager && pager.languageSelectionPopupVisible === true)
            return "jolla-popup"
        return _wayAt > 0 && now - _wayAt <= 3000 ? _way : "other"
    }
    function _sawWay(way) {
        _way = way
        _wayAt = Date.now()
        return _wayAt
    }

    function _state() {
        if (!pager)
            return ""
        var closed = pager.dragThreshold >= Math.max(pager.width, pager.height)
        return "threshold=" + pager.dragThreshold + (closed ? " (closed)" : " (open)")
                + " swipeOpen=" + (owner && owner.open ? 1 : 0) + " interactive=" + (pager.interactive ? 1 : 0)
    }

    function dump(reason) {
        var now = Date.now()
        var n = ++_seq
        var ago = function(t) { return t > 0 ? (now - t) + "ms" : "never" }
        log("#" + n + " DUMP " + reason + " path=" + _path(now) + " " + _state()
            + " dragging=" + (pager && pager.dragging ? 1 : 0) + " moving=" + (pager && pager.moving ? 1 : 0)
            + " index=" + (pager ? pager.currentIndex : "?") + " mode=" + (pager ? pager.mode : "?")
            + " ago: drag=" + ago(_dragAt) + " menu=" + ago(_menuAt) + " popup=" + ago(_popupAt)
            + " at=" + now)
        if (reason !== "drag start" && _dragSnap.length > 0 && now - _dragAt < 3000)
            log("#" + n + " at drag start: " + _dragSnap)
        for (var i = 0; i < _buf.length; ++i)
            log("#" + n + " ring " + _format(_buf[i], now))
        log("#" + n + " end")
    }

    Connections {
        target: diag.recording ? diag.pager : null
        ignoreUnknownSignals: true
        onDraggingChanged: {
            if (diag.pager.dragging) {
                diag._dragAt = diag._sawWay("swipe")
                diag._dragSnap = diag._state()
                diag.dump("drag start")
            } else {
                diag.log("drag end")
            }
        }
        onMovingChanged: diag.log("moving=" + (diag.pager.moving ? 1 : 0) + " index=" + diag.pager.currentIndex)
        onCurrentIndexChanged: diag.log("index " + diag.pager.currentIndex + " moving=" + (diag.pager.moving ? 1 : 0)
                                        + " dragging=" + (diag.pager.dragging ? 1 : 0))
        onDragThresholdChanged: {
            diag.log("threshold " + diag._thr + " -> " + diag.pager.dragThreshold
                     + " swipeOpen=" + (diag.owner && diag.owner.open ? 1 : 0))
            diag._thr = diag.pager.dragThreshold
        }
        onWidthChanged: diag.env("size")
        onHeightChanged: diag.env("size")
        onLanguageSelectionPopupVisibleChanged: {
            diag._popupAt = diag._sawWay("jolla-popup")
            diag.log("jolla popup " + (diag.pager.languageSelectionPopupVisible ? "shown" : "hidden"))
        }
        onLastPressedKeyChanged: diag.keyPressed(diag.pager.lastPressedKey)
    }
}
