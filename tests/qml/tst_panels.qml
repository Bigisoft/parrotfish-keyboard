// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later

import QtQuick 2.15
import QtTest 1.2
import Sailfish.Silica 1.0
import Parrotfish.Keyboard 1.0
import com.jolla.keyboard 1.0
import "com/jolla/layouts/parrotfish/clipboard"

// The layout's panels (ctest: qml-panels), with the plugin and stand-ins
// for Jolla's keys (stubs-jolla/). Keys are tapped as Jolla's touch area
// (KeyboardBase) does: lastPressedKey and pressed set while the finger is
// down; on lifting clicked(), then pressed and lastPressedKey cleared.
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
        property Item lastPressedKey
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

    // The shown key with this objectName.
    function control(panel, name) {
        return find(panel, function(c) { return c.visible && c.objectName === name })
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
            clipboard.longPressDelay = 500
            keyboard.lastPressedKey = null
            picked.clear()
            closed.clear()
        }

        // The finger comes down on `key`.
        function press(key) {
            verify(key !== null, "a key to press")
            keyboard.lastPressedKey = key
            key.pressed = true
        }

        // The finger lifts from `key`: KeyboardBase's triggerKey().
        function release(key) {
            key.clicked()
            key.pressed = false
            if (keyboard.lastPressedKey === key)
                keyboard.lastPressedKey = null
        }

        // The touch area gives up the finger (cancelTouchPoint()): no click.
        function cancel(key) {
            key.pressed = false
            if (keyboard.lastPressedKey === key)
                keyboard.lastPressedKey = null
        }

        // The finger slides from `from` onto `to` (updatePressedKey()).
        function slide(from, to) {
            verify(to !== null, "a key to slide to")
            from.pressed = false
            keyboard.lastPressedKey = to
            to.pressed = true
        }

        function tap(key) {
            press(key)
            release(key)
        }

        // Held for `ms` before lifting.
        function hold(key, ms) {
            press(key)
            wait(ms)
            release(key)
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

        // Select mode: a long press on a text, or the Select key, starts it;
        // then taps tick texts and Delete removes the ticked ones.
        function selectClipboard(texts) {
            clipboard.longPressDelay = 100
            showClipboard(texts)
        }

        function test_clipboardHoldSelects() {
            selectClipboard(["one", "two", "three"])
            var played = buttonPressEffect.played
            var sounds = SampleCache.played
            hold(textKeys(clipboard)[1], 300)
            verify(clipboard.selecting, "a long press starts selecting")
            compare(clipboard.ticks, ["two"], "with the text held ticked")
            verify(textKeys(clipboard)[1].ticked)
            verify(!textKeys(clipboard)[0].ticked)
            compare(picked.count, 0, "and types nothing")
            compare(buttonPressEffect.played, played + 1, "felt as the long press")
            compare(SampleCache.played, sounds + 1, "and heard")
            compare(SampleCache.lastSound, "/usr/share/sounds/jolla-ambient/stereo/keyboard_letter.wav")
        }

        function test_clipboardShortPressPicks() {
            selectClipboard(["one", "two"])
            clipboard.longPressDelay = 10000
            hold(textKeys(clipboard)[0], 10)
            compare(picked.count, 1, "lifted before the delay: a tap")
            compare(picked.signalArguments[0][0], "two")
            verify(!clipboard.selecting)
        }

        // A press the touch area cancels is neither a tap nor a long press.
        function test_clipboardPressCancelled() {
            selectClipboard(["one", "two"])
            var key = textKeys(clipboard)[0]
            press(key)
            cancel(key)
            wait(300)
            compare(picked.count, 0, "nothing typed")
            verify(!clipboard.selecting, "no long press after the cancel")
            tap(key)
            compare(picked.count, 1, "the next tap types")
            compare(picked.signalArguments[0][0], "two")
        }

        // Without a long press, the key under the finger when it lifts counts.
        function test_clipboardSlidePicksLast() {
            selectClipboard(["one", "two"])
            var keys = textKeys(clipboard)
            press(keys[0])
            slide(keys[0], keys[1])
            release(keys[1])
            compare(picked.count, 1)
            compare(picked.signalArguments[0][0], "one", "the text lifted from")
            verify(!clipboard.selecting)
        }

        // After a long press nothing else counts until the finger lifts:
        // sliding on and lifting from another text or key does nothing.
        function test_clipboardSlideAfterHold() {
            selectClipboard(["one", "two", "three"])
            var keys = textKeys(clipboard)
            press(keys[0])
            wait(300)
            verify(clipboard.selecting)
            slide(keys[0], keys[1])
            wait(300)
            release(keys[1])
            compare(clipboard.ticks, ["three"], "the neighbour stays unticked")
            tap(keys[1])
            compare(clipboard.ticks, ["three", "two"], "once lifted, taps tick again")
            press(keys[2])
            wait(300)
            compare(clipboard.ticks, ["three", "two", "one"])
            var del = control(clipboard, "delete")
            slide(keys[2], del)
            release(del)
            compare(ClipboardHistory.texts(Clock.now()), ["three", "two", "one"], "lifted on Delete: nothing deleted")
            verify(clipboard.selecting)
            compare(picked.count, 0)
        }

        function test_clipboardSelectKey() {
            selectClipboard(["one", "two"])
            verify(keyWithCaption(clipboard, "Clear") !== null)
            tap(control(clipboard, "select"))
            verify(clipboard.selecting)
            compare(clipboard.ticks, [], "nothing ticked")
            verify(!control(clipboard, "delete").enabled, "nothing to delete")
            compare(keyWithCaption(clipboard, "Clear"), null, "no Clear while selecting")
            compare(control(clipboard, "select"), null)
            verify(control(clipboard, "cancel") !== null && control(clipboard, "all") !== null)
        }

        // All takes Select's place: a second tap on Select must look different.
        function test_clipboardAllLooksApart() {
            selectClipboard(["one", "two"])
            var select = control(clipboard, "select")
            var selectIcon = String(select.icon.source)
            tap(select)
            var all = control(clipboard, "all")
            compare(all.x, select.x, "in Select's place")
            verify(String(all.icon.source) !== selectIcon, "with an icon of its own")
            verify(String(all.icon.source) !== "", "an icon")
        }

        function test_clipboardTapTicks() {
            selectClipboard(["one", "two"])
            tap(control(clipboard, "select"))
            tap(textKeys(clipboard)[0])
            compare(clipboard.ticks, ["two"])
            verify(control(clipboard, "delete").enabled)
            tap(textKeys(clipboard)[1])
            compare(clipboard.ticks, ["two", "one"])
            tap(textKeys(clipboard)[0])
            compare(clipboard.ticks, ["one"], "a second tap unticks")
            hold(textKeys(clipboard)[0], 300)
            compare(clipboard.ticks, ["one", "two"], "a long press ticks too")
            compare(picked.count, 0, "nothing typed while selecting")
        }

        function test_clipboardAll() {
            selectClipboard(["1", "2", "3", "4", "5", "6"])
            tap(control(clipboard, "select"))
            tap(control(clipboard, "all"))
            compare(clipboard.ticks.slice().sort(), ["1", "2", "3", "4", "5", "6"], "on every page")
            tap(control(clipboard, "all"))
            compare(clipboard.ticks, [], "again: none")
        }

        function test_clipboardDelete() {
            selectClipboard(["1", "2", "3", "4", "5", "6"])
            hold(textKeys(clipboard)[1], 300)   // "5"
            tap(keyWithCaption(clipboard, "›"))
            compare(shown(clipboard), ["2", "1"])
            tap(textKeys(clipboard)[1])   // "1"
            tap(keyWithCaption(clipboard, "‹"))
            compare(clipboard.ticks, ["5", "1"], "ticks stay across pages")
            tap(keyWithCaption(clipboard, "›"))
            tap(control(clipboard, "delete"))
            compare(ClipboardHistory.texts(Clock.now()), ["6", "4", "3", "2"], "only the ticked ones go")
            verify(!clipboard.selecting, "back to picking")
            compare(clipboard.ticks, [])
            compare(clipboard.page, 0, "one page left")
            compare(shown(clipboard), ["6", "4", "3", "2"])
            compare(picked.count, 0)
        }

        function test_clipboardCancel() {
            selectClipboard(["one", "two", "three"])
            hold(textKeys(clipboard)[0], 300)
            tap(control(clipboard, "cancel"))
            verify(!clipboard.selecting)
            compare(clipboard.ticks, [])
            compare(ClipboardHistory.texts(Clock.now()), ["three", "two", "one"], "nothing deleted")
            tap(textKeys(clipboard)[2])
            compare(picked.count, 1, "picking again")
            compare(picked.signalArguments[0][0], "one")
        }

        function test_clipboardHideEndsSelecting() {
            selectClipboard(["one", "two"])
            hold(textKeys(clipboard)[0], 300)
            clipboard.visible = false
            clipboard.visible = true
            verify(!clipboard.selecting)
            compare(clipboard.ticks, [])
            compare(ClipboardHistory.texts(Clock.now()), ["two", "one"])
        }

        function test_clipboardTickExpires() {
            selectClipboard(["old"])
            Clock.advance(30 * 60000)
            ClipboardHistory.add("new", Clock.now())
            clipboard.refresh()
            tap(control(clipboard, "select"))
            tap(control(clipboard, "all"))
            compare(clipboard.ticks.length, 2)
            Clock.advance(31 * 60000)
            clipboard.refresh()
            compare(clipboard.ticks, ["new"], "an expired text's tick goes with it")
            compare(shown(clipboard), ["new"])
            tap(control(clipboard, "delete"))
            compare(ClipboardHistory.texts(Clock.now()), [])
            compare(shown(clipboard), [])
        }

        // A copied text is shown as it is: no markup, no images fetched.
        function test_clipboardPlainText() {
            showClipboard(["<b>x</b><img src=\"http://example.invalid/a.png\">"])
            var label = find(textKeys(clipboard)[0], function(c) { return c.objectName === "text" })
            verify(label !== null, "the text's label")
            compare(label.textFormat, Text.PlainText)
            compare(label.text, "<b>x</b><img src=\"http://example.invalid/a.png\">")
        }

        // The panel's own timer (no other Timer in it).
        function refreshTimer() {
            for (var i = 0; i < clipboard.data.length; ++i) {
                var o = clipboard.data[i]
                if (o && o.interval !== undefined && o.triggered !== undefined)
                    return o
            }
            return null
        }

        // Left open, the panel keeps ages and the hour up to date.
        function test_clipboardRefreshesWhileOpen() {
            showClipboard(["old"])
            var timer = refreshTimer()
            verify(timer !== null, "a timer refreshes the open panel")
            verify(timer.running && timer.repeat, "while it is open")
            compare(timer.interval, 60000, "every minute")
            Clock.advance(5 * 60000)
            timer.triggered()
            compare(textKeys(clipboard)[0].age, "5 min", "the age moves on")
            Clock.advance(56 * 60000)
            timer.triggered()
            compare(shown(clipboard), [], "an expired text goes without a refresh()")
            clipboard.visible = false
            verify(!timer.running, "not while hidden")
        }

        function test_clipboardAges() {
            ClipboardHistory.add("old", Clock.now() - 12 * 60000)
            showClipboard(["new"])
            compare(textKeys(clipboard)[0].age, "0 min")
            compare(textKeys(clipboard)[1].age, "12 min")
        }
    }
}
