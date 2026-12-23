// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later

import QtQuick 2.15
import QtTest 1.2
import Sailfish.Silica 1.0
import Parrotfish.Keyboard 1.0
import "com/jolla/layouts/parrotfish/clipboard"

// The layout's panels (ctest: qml-panels), with the plugin and stand-ins
// for Jolla's keys (stubs-jolla/). Keys are tapped as Jolla's touch area
// does: pressed while the finger is down, clicked() when it lifts.
// run-panels.sh puts layouts/parrotfish in com/jolla/layouts.
Item {
    id: root
    width: 1080; height: 1000

    // What jolla-keyboard.qml gives the layouts: the keyboard, its geometry,
    // the canvas and the key press feedback (played: how often).
    Item {
        id: keyboard
        property Item layout
        property QtObject inputHandler
        property bool interactive: true
        property Item lastInitialKey
        function cancelTouchPoint() {}
    }
    QtObject {
        id: geometry
        property real keyRadius: 8
    }
    Item {
        id: canvas
    }
    QtObject {
        id: buttonPressEffect
        property int played: 0
        function play() { played++ }
    }

    // 4 rows of texts above the controls (8 in landscape).
    ClipboardPanel {
        id: clipboard
        width: 1080
        height: 500
        keyHeight: 100
        visible: false
    }
    SignalSpy { id: picked; target: clipboard; signalName: "picked" }
    SignalSpy { id: closed; target: clipboard; signalName: "closeRequested" }

    // Every item under `item` that `match` accepts, depth first.
    function findAll(item, match) {
        var out = []
        for (var i = 0; i < item.children.length; ++i) {
            var c = item.children[i]
            if (match(c))
                out.push(c)
            out = out.concat(findAll(c, match))
        }
        return out
    }

    function find(item, match) {
        var all = findAll(item, match)
        return all.length > 0 ? all[0] : null
    }

    // The shown key with this caption, or whose icon is `name`.
    function keyWithCaption(panel, caption) {
        return find(panel, function(c) { return c.visible && c.caption === caption })
    }
    function keyWithIcon(panel, name) {
        return find(panel, function(c) {
            return c.visible && c.icon !== undefined && c.icon !== null
                    && String(c.icon.source).indexOf(name) >= 0
        })
    }

    // The clipboard panel's shown text keys in the order of the list.
    function textKeys(panel) {
        var keys = findAll(panel, function(c) { return c.visible && c.value !== undefined && c.item !== undefined })
        keys.sort(function(a, b) { return a.item - b.item })
        return keys
    }
    function shown(panel) {
        return textKeys(panel).map(function(k) { return k.value })
    }

    TestCase {
        name: "Panels"
        when: windowShown

        function init() {
            ClipboardHistory.clear()
            clipboard.visible = false
            clipboard.landscape = false
            picked.clear()
            closed.clear()
        }

        function tap(key) {
            verify(key !== null, "a key to tap")
            key.pressed = true
            key.pressed = false
            key.clicked()
        }

        // Held for `ms` before lifting.
        function hold(key, ms) {
            verify(key !== null, "a key to hold")
            key.pressed = true
            wait(ms)
            key.pressed = false
            key.clicked()
        }

        // Shows the clipboard panel with `texts`, the first copied first.
        function showClipboard(texts) {
            for (var i = 0; i < texts.length; ++i)
                ClipboardHistory.add(texts[i], Clock.now())
            clipboard.visible = true
        }

        function test_clipboardNewestFirst() {
            showClipboard(["one", "two", "three"])
            compare(shown(clipboard), ["three", "two", "one"])
            var keys = textKeys(clipboard)
            compare(keys[1].x, keys[0].x, "one column in portrait")
            verify(keys[1].y > keys[0].y)
        }

        function test_clipboardColumns() {
            clipboard.landscape = true
            showClipboard(["one", "two", "three"])
            compare(shown(clipboard), ["three", "two", "one"])
            var keys = textKeys(clipboard)
            compare(keys[1].y, keys[0].y, "two columns in landscape")
            verify(keys[1].x > keys[0].x)
            compare(keys[2].x, keys[0].x)
            verify(keys[2].y > keys[0].y)
        }

        function test_clipboardPages() {
            showClipboard(["1", "2", "3", "4", "5", "6"])
            compare(clipboard.perPage, 4)
            compare(clipboard.pages, 2)
            compare(shown(clipboard), ["6", "5", "4", "3"])
            var previous = keyWithCaption(clipboard, "‹")
            var next = keyWithCaption(clipboard, "›")
            verify(!previous.enabled && next.enabled)
            tap(next)
            compare(shown(clipboard), ["2", "1"])
            verify(previous.enabled && !next.enabled)
            tap(previous)
            compare(shown(clipboard), ["6", "5", "4", "3"])
            tap(next)
            clipboard.visible = false
            clipboard.visible = true
            compare(clipboard.page, 0, "opens on the first page")
        }

        function test_clipboardPick() {
            showClipboard(["one", "two"])
            tap(textKeys(clipboard)[1])
            compare(picked.count, 1)
            compare(picked.signalArguments[0][0], "one")
            compare(closed.count, 0)
        }

        function test_clipboardClear() {
            showClipboard(["one", "two"])
            var clear = keyWithCaption(clipboard, "Clear")
            verify(clear.enabled)
            tap(clear)
            compare(ClipboardHistory.texts(Clock.now()), [])
            compare(shown(clipboard), [])
            verify(!clear.enabled)
            compare(picked.count, 0)
        }

        function test_clipboardClose() {
            showClipboard(["one"])
            tap(keyWithIcon(clipboard, "icon-m-keyboard"))
            compare(closed.count, 1)
            compare(picked.count, 0)
        }

        function test_clipboardHidden() {
            showClipboard(["one"])
            clipboard.visible = false
            compare(clipboard.texts, [], "nothing kept in the panel once hidden")
            compare(ClipboardHistory.texts(Clock.now()), ["one"])
        }
    }
}
