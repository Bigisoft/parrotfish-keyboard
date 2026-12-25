// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later

import QtQuick 2.15
import QtTest 1.2
import Sailfish.Silica 1.0
import Parrotfish.Keyboard 1.0
import com.jolla.keyboard 1.0
import com.meego.maliitquick 1.0
import "com/jolla"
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
        property bool moving: false
        property bool hasHorizontalPadding: false
        function cancelTouchPoint() {}

        // Jolla's touch area, as TouchArea.find() knows it: the tests send
        // its signals with { pointId, x, y } in its coordinates.
        Item {
            id: touchArea
            width: root.width
            height: root.height
            property int maximumTouchPoints: 10
            property bool mouseEnabled: true
            signal pressed(var touchPoints)
            signal updated(var touchPoints)
            signal released(var touchPoints)
            signal canceled(var touchPoints)
        }
    }
    QtObject {
        id: geometry
        property real keyRadius: 8
    }
    Item {
        id: canvas
        property int activeIndex: 0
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

    // A letter key: its press stamps the tool row's last character press.
    CharacterKey { id: letter; visible: false; caption: "a"; text: "a" }

    // What the tool header reads of its layout, and two handlers' bars
    // (each sees the layout as keyboardLayout, as Jolla's loader gives it).
    Item {
        id: fakeLayout
        property bool toolRowOn: true
        property int toolRowHeight: 112
        property bool barHosted: true
        property int layoutIndex: 0
        property QtObject handler: handlerA
    }
    QtObject { id: handlerA; property Component topItem: barA }
    QtObject { id: handlerB; property Component topItem: barB }
    Component { id: barA; Item { objectName: "barA"; height: 140; property var seen: keyboardLayout } }
    Component { id: barB; Item { objectName: "barB"; height: 140 } }
    Component { id: spyComponent; SignalSpy {} }

    // What the smart bar reads of its layout; runTool() records the calls
    // and opens or closes the tool's panel as the layout does.
    Component {
        id: barLayout
        Item {
            property var toolsLine: ["emoji", "clipboard", "edit", "voice", "translate"]
            property string openTool: ""
            property bool toolsLatched: false
            property bool toolsBlocked: false
            property bool toolsLeft: false
            property double lastCharacterPress: 0
            property int longPressDelay: 400
            property var ran: []
            function runTool(tool, held) {
                ran = ran.concat([[tool, held === true]])
                openTool = openTool === tool ? "" : tool
            }
        }
    }
    Component {
        id: barHandler
        QtObject {
            property int taken: 0
            function replaceEmoticon() { taken++ }
        }
    }

    // The field the text editing panel sends to: its key events
    // ([key, modifiers, type]) and commits ([text, start, length]).
    QtObject {
        id: editField
        property var keys: []
        property var commits: []
        signal focusTargetChanged(bool activeEditor)
        function sendKey(key, modifiers, text, type) {
            keys = keys.concat([[key, modifiers, type]])
        }
        function sendCommit(text, start, length) {
            commits = commits.concat([[text, start, length]])
        }
        function clear() {
            keys = []
            commits = []
        }
    }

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
            keyboard.lastInitialKey = null
            fakeLayout.toolRowOn = true
            fakeLayout.toolRowHeight = 112
            fakeLayout.barHosted = true
            fakeLayout.layoutIndex = 0
            fakeLayout.handler = handlerA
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

        // The tool row's parts (layouts/parrotfish/tools/), made per test.
        function make(file, props) {
            var c = Qt.createComponent("com/jolla/layouts/parrotfish/tools/" + file)
            verify(c.status === Component.Ready, file + ": " + c.errorString())
            var o = createTemporaryObject(c, root, props || {})
            verify(o !== null, file)
            return o
        }

        function spy(target, signalName) {
            return createTemporaryObject(spyComponent, root, {"target": target, "signalName": signalName})
        }

        // The row's keys, left to right.
        function toolKeys(item) {
            var keys = findAll(item, function(c) { return c.toolKey === true })
            keys.sort(function(a, b) { return a.x - b.x })
            return keys
        }

        function toolKey(item, tool) {
            return find(item, function(c) { return c.objectName === "tool-" + tool })
        }

        // KeyboardBase.keyAt()'s walk from `top`, at x, y in its coordinates.
        function keyAt(top, x, y) {
            var item = top
            while ((item = item.childAt(x, y)) !== null) {
                if (typeof item.keyType !== "undefined" && item.enabled === true)
                    return item
                x -= item.x
                y -= item.y
            }
            return null
        }

        // Finger `id` on the touch area at x, y of `item` (default: its
        // middle).
        function touchPoint(id, item, x, y) {
            var p = touchArea.mapFromItem(item, x !== undefined ? x : item.width / 2,
                                          y !== undefined ? y : item.height / 2)
            return [{"pointId": id, "x": p.x, "y": p.y}]
        }

        // A touch that starts on `key` (KeyboardBase sets lastInitialKey
        // first). The touch area's signal reaches the row as it reaches
        // Jolla's handler, here after it.
        function toolTap(key) {
            touchArea.pressed(touchPoint(1, key))
            keyboard.lastInitialKey = key
            tap(key)
            touchArea.released(touchPoint(1, key))
        }

        // The same, held for `ms`.
        function toolHold(key, ms) {
            touchArea.pressed(touchPoint(1, key))
            keyboard.lastInitialKey = key
            hold(key, ms)
            touchArea.released(touchPoint(1, key))
        }

        function toolRow(tools, props) {
            var p = props || {}
            p.width = p.width !== undefined ? p.width : 1080
            p.height = 120
            p.tools = tools
            return make("ToolRow.qml", p)
        }

        function test_toolRowKeys() {
            var row = toolRow(["emoji", "clipboard", "voice"])
            var keys = toolKeys(row)
            compare(keys.map(function(k) { return k.objectName }), ["tool-emoji", "tool-clipboard", "tool-voice"])
            var sum = 0
            for (var i = 0; i < keys.length; ++i) {
                compare(keys[i].width, keys[0].width, "equal widths")
                compare(keys[i].height, row.height)
                compare(keys[i].keyType, KeyType.FunctionKey, "a key Jolla's touch area finds")
                sum += keys[i].width
            }
            compare(sum, row.width)
            row.tools = ["emoji"]
            compare(toolKeys(row).length, 1)
            row.tools = []
            compare(toolKeys(row).length, 0, "an empty strip")
        }

        function test_toolRowSplit() {
            var row = toolRow(["emoji", "clipboard", "voice"], {"width": 2000, "gap": 500})
            var keys = toolKeys(row), left = 0
            compare(keys.length, 3)
            for (var i = 0; i < keys.length; ++i) {
                verify(keys[i].x + keys[i].width <= 750 || keys[i].x >= 1250, "none in the middle strip")
                if (keys[i].x < 750)
                    left++
            }
            verify(left >= keys.length - left, "the fuller half on the left")
        }

        function test_toolKeyTap() {
            var row = toolRow(["emoji", "clipboard", "voice"])
            var activated = spy(row, "activated")
            toolTap(toolKey(row, "clipboard"))
            compare(activated.count, 1)
            compare(activated.signalArguments[0][0], "clipboard")
            compare(activated.signalArguments[0][1], false)
        }

        // A finger that comes from another key and lifts on a tool: nothing.
        function test_toolKeySlideRefused() {
            var row = toolRow(["emoji", "clipboard", "voice"])
            var activated = spy(row, "activated")
            var from = toolKey(row, "voice"), to = toolKey(row, "clipboard")
            keyboard.lastInitialKey = from
            press(from)
            slide(from, to)
            release(to)
            compare(activated.count, 0)
        }

        // Right after a character key a tool tap is a stray hit.
        function test_toolKeyAfterCharacter() {
            var row = toolRow(["emoji", "clipboard", "voice"])
            var activated = spy(row, "activated")
            tap(letter)
            Clock.advance(100)
            toolTap(toolKey(row, "clipboard"))
            compare(activated.count, 0, "100 ms after a letter")
            Clock.advance(200)
            toolTap(toolKey(row, "clipboard"))
            compare(activated.count, 1, "300 ms after it")
        }

        function test_toolKeyHold() {
            var row = toolRow(["emoji", "clipboard", "voice"], {"delay": 100})
            var activated = spy(row, "activated")
            var key = toolKey(row, "voice")
            var played = buttonPressEffect.played
            touchArea.pressed(touchPoint(1, key))
            keyboard.lastInitialKey = key
            press(key)
            wait(300)
            compare(activated.count, 1, "at the delay")
            compare(activated.signalArguments[0][0], "voice")
            compare(activated.signalArguments[0][1], true)
            compare(buttonPressEffect.played, played + 1, "felt as a long press")
            release(key)
            touchArea.released(touchPoint(1, key))
            compare(activated.count, 1, "the release adds nothing")
        }

        // A row not shown (switch off: no height, or hidden) listens to
        // nothing.
        function test_toolRowOffListensToNothing() {
            var row = toolRow(["emoji"])
            row.height = 0
            tap(letter)
            compare(row.lastCharacterPress, 0, "no height")
            row.height = 120
            row.visible = false
            tap(letter)
            compare(row.lastCharacterPress, 0, "hidden")
            row.visible = true
            tap(letter)
            verify(row.lastCharacterPress > 0, "shown")
        }

        // A touch that starts on no key (a gap, under a short list) and
        // slides onto a tool key: Jolla takes the tool key as the touch's
        // first key, the row knows better. Neither a tap nor a hold.
        function test_toolKeyFromNoKeyRefused() {
            var row = toolRow(["emoji", "clipboard", "voice"], {"delay": 100})
            var activated = spy(row, "activated")
            var key = toolKey(row, "clipboard")
            var played = buttonPressEffect.played
            touchArea.pressed(touchPoint(1, row, key.x + key.width / 2, row.height + 40))
            keyboard.lastInitialKey = null
            touchArea.updated(touchPoint(1, key))
            keyboard.lastInitialKey = key   // KeyboardBase: the first key the touch meets
            tap(key)
            touchArea.released(touchPoint(1, key))
            compare(activated.count, 0, "a slide from no key: no tap")
            wait(10)
            touchArea.pressed(touchPoint(2, row, key.x + key.width / 2, row.height + 40))
            keyboard.lastInitialKey = null
            touchArea.updated(touchPoint(2, key))
            keyboard.lastInitialKey = key
            hold(key, 300)
            touchArea.released(touchPoint(2, key))
            compare(activated.count, 0, "nor a hold")
            compare(buttonPressEffect.played, played, "not felt")
            wait(10)
            toolTap(key)
            compare(activated.count, 1, "a touch that starts on it counts")
        }

        // A long press stays one until the finger lifts: slid off the key
        // (onto no key or another key) and back, its lift is no tap.
        function test_toolKeyHeldUntilLift() {
            var row = toolRow(["emoji", "clipboard", "voice"], {"delay": 100})
            var activated = spy(row, "activated")
            var key = toolKey(row, "voice"), other = toolKey(row, "clipboard")
            touchArea.pressed(touchPoint(1, key))
            keyboard.lastInitialKey = key
            press(key)
            wait(300)
            compare(activated.count, 1, "the long press")
            touchArea.updated(touchPoint(1, row, key.x + key.width / 2, row.height + 40))
            key.pressed = false   // KeyboardBase: off onto no key
            keyboard.lastPressedKey = null
            touchArea.updated(touchPoint(1, key))
            press(key)
            release(key)
            touchArea.released(touchPoint(1, key))
            compare(activated.count, 1, "off onto no key and back: no tap")
            wait(10)

            touchArea.pressed(touchPoint(2, key))
            keyboard.lastInitialKey = key
            press(key)
            wait(300)
            compare(activated.count, 2, "another long press")
            touchArea.updated(touchPoint(2, other))
            slide(key, other)
            touchArea.updated(touchPoint(2, key))
            slide(other, key)
            touchArea.released(touchPoint(2, key))
            release(key)
            compare(activated.count, 2, "off onto another key and back: no tap")
            wait(10)

            touchArea.pressed(touchPoint(3, key))
            keyboard.lastInitialKey = key
            press(key)
            wait(300)
            compare(activated.count, 3)
            touchArea.updated(touchPoint(3, row, key.x + key.width / 2, row.height + 40))
            cancel(key)   // lifted over no key: nothing clicked
            touchArea.released(touchPoint(3, row, key.x + key.width / 2, row.height + 40))
            wait(10)
            toolTap(key)
            compare(activated.count, 4, "the next touch taps")
            compare(activated.signalArguments[3][1], false)
        }

        // The row may hear of the lift before Jolla's handler clicks the
        // key: the tap still counts.
        function test_toolKeyLiftHeardFirst() {
            var row = toolRow(["emoji", "clipboard", "voice"])
            var activated = spy(row, "activated")
            var key = toolKey(row, "voice")
            touchArea.pressed(touchPoint(3, key))
            keyboard.lastInitialKey = key
            press(key)
            touchArea.released(touchPoint(3, key))
            release(key)
            compare(activated.count, 1)
        }

        // A long press the tap rule refuses is not felt either.
        function test_toolKeyRefusedHoldSilent() {
            var row = toolRow(["emoji", "clipboard", "voice"], {"delay": 100})
            var activated = spy(row, "activated")
            var key = toolKey(row, "voice")
            var played = buttonPressEffect.played
            keyboard.lastInitialKey = toolKey(row, "emoji")
            press(key)
            wait(300)
            release(key)
            compare(activated.count, 0)
            compare(buttonPressEffect.played, played, "no long-press feel")
        }

        function test_toolRowLit() {
            var row = toolRow(["emoji", "clipboard", "voice"], {"openTool": "clipboard"})
            var activated = spy(row, "activated")
            var key = toolKey(row, "clipboard")
            verify(key.lit)
            verify(String(key.icon.source).indexOf("icon-m-keyboard") >= 0, String(key.icon.source))
            verify(!toolKey(row, "emoji").lit && !toolKey(row, "voice").lit)
            verify(String(toolKey(row, "voice").icon.source).indexOf("icon-m-mic") >= 0)
            toolTap(key)
            compare(activated.count, 1, "the lit key closes its panel")
            compare(activated.signalArguments[0][0], "clipboard")
        }

        function test_toolRowBlocked() {
            var row = toolRow(["emoji", "clipboard", "voice"], {"blocked": true})
            var keys = toolKeys(row)
            for (var i = 0; i < keys.length; ++i)
                compare(keys[i].enabled, false)
            compare(keyAt(row, keys[1].x + keys[1].width / 2, row.height / 2), null, "Jolla's lookup skips them")
            row.blocked = false
            compare(keyAt(row, keys[1].x + keys[1].width / 2, row.height / 2), keys[1])
        }

        // The translation strip open: the row is blocked but for the
        // translate key, which closes the strip.
        function test_toolRowBlockedButExempt() {
            var row = toolRow(["emoji", "translate", "edit"], {"blocked": true, "exempt": "translate",
                                                              "openTool": "translate"})
            var activated = spy(row, "activated")
            verify(!toolKey(row, "emoji").enabled && !toolKey(row, "edit").enabled)
            var key = toolKey(row, "translate")
            verify(key.enabled, "the translate key still taps")
            verify(String(key.icon.source).indexOf("icon-m-keyboard") >= 0, "lit: " + String(key.icon.source))
            toolTap(key)
            compare(activated.count, 1)
            compare(activated.signalArguments[0][0], "translate")
            row.exempt = ""
            verify(!key.enabled)
        }

        // Voice running: its key is lit but blocked, so it keeps the mic
        // (a keyboard icon would look tappable).
        function test_toolRowBlockedLitKeepsIcon() {
            var row = toolRow(["emoji", "clipboard", "voice"], {"blocked": true, "openTool": "voice"})
            var voice = toolKey(row, "voice")
            verify(voice.lit)
            verify(String(voice.icon.source).indexOf("icon-m-mic") >= 0, String(voice.icon.source))
            row.blocked = false
            verify(String(voice.icon.source).indexOf("icon-m-keyboard") >= 0, String(voice.icon.source))
        }

        // An emoticon typed: the emoji key offers its emoji; a tap takes it,
        // a long press opens the panel.
        function test_toolRowEmoticonOffer() {
            var row = toolRow(["emoji", "clipboard"], {"offer": "\uD83D\uDE00", "delay": 100})
            var activated = spy(row, "activated")
            var taken = spy(row, "offerTaken")
            var key = toolKey(row, "emoji")
            compare(key.offer, "\uD83D\uDE00")
            compare(toolKey(row, "clipboard").offer, "", "only the emoji key")
            toolTap(key)
            compare(taken.count, 1)
            compare(activated.count, 0)
            toolHold(key, 300)
            compare(activated.count, 1)
            compare(activated.signalArguments[0][0], "emoji")
            compare(activated.signalArguments[0][1], true)
            compare(taken.count, 1)
            row.openTool = "emoji"
            toolTap(key)
            compare(activated.count, 2, "lit: a tap closes the panel")
            compare(activated.signalArguments[1][1], false)
            compare(taken.count, 1)
        }

        function toolHeader() {
            return make("ToolHeader.qml", {"width": 1080, "layout": fakeLayout})
        }

        function loadedBar(header) {
            return find(header, function(c) { return c.objectName === "barA" || c.objectName === "barB" })
        }

        // The row over the bar the handler gives.
        function test_toolHeaderOrder() {
            var header = toolHeader()
            header.row.tools = ["emoji", "clipboard", "voice"]
            var bar = loadedBar(header)
            verify(bar !== null, "the handler's bar")
            compare(header.row.y, 0)
            compare(header.row.height, 112)
            compare(bar.mapToItem(header, 0, 0).y, 112, "the bar under the row")
            compare(bar.width, 1080)
            compare(header.height, 252)
        }

        // The tool keys are keys to Jolla's lookup; the bar is not.
        function test_toolHeaderKeysAreKeys() {
            var header = toolHeader()
            header.row.tools = ["emoji", "clipboard", "voice"]
            var key = keyAt(header, 540, 50)
            verify(key !== null, "a key in the row")
            compare(key.keyType, KeyType.FunctionKey)
            compare(key.toolKey, true)
            compare(key.objectName, "tool-clipboard")
            compare(keyAt(header, 540, 180), null, "none over the bar")
        }

        // Split: no bar, the header is the row.
        function test_toolHeaderSplit() {
            fakeLayout.barHosted = false
            var header = toolHeader()
            header.row.tools = ["emoji"]
            compare(loadedBar(header), null)
            compare(header.height, 112)
        }

        // The bar sees its layout as keyboardLayout, and nothing else of
        // ours on the loader (names a bar reads unqualified go there first).
        function test_toolHeaderBarSeesLayout() {
            var header = toolHeader()
            var bar = loadedBar(header)
            compare(bar.seen, fakeLayout)
            var loader = bar.parent
            verify(loader.keyboardLayout === fakeLayout, "the loader holds the layout")
            var names = ["layout", "row", "tools", "handler", "header"]
            for (var i = 0; i < names.length; ++i)
                compare(loader[names[i]], undefined, names[i])
        }

        function test_toolHeaderFollowsHandler() {
            var header = toolHeader()
            compare(loadedBar(header).objectName, "barA")
            fakeLayout.handler = handlerB
            compare(loadedBar(header).objectName, "barB")
        }

        // The split's emoji key goes while the tool row is on (the row has it).
        function test_emojiKeyLeavesForToolRow() {
            var c = Qt.createComponent("com/jolla/layouts/parrotfish/emoji/EmojiButtonKey.qml")
            verify(c.status === Component.Ready, c.errorString())
            var withRow = Qt.createQmlObject('import QtQuick 2.15; Item { property bool splitActive: true;'
                + ' property bool emojiAllowed: true; property bool toolRowOn: true; property int longPressDelay: 400 }', root)
            var key = createTemporaryObject(c, root, {"layout": withRow})
            compare(key.active, false, "the row has it")
            withRow.toolRowOn = false
            compare(key.active, true)
            key.layout = Qt.createQmlObject('import QtQuick 2.15; Item { property bool splitActive: true;'
                + ' property bool emojiAllowed: true; property int longPressDelay: 400 }', root)
            compare(key.active, true, "a layout without the row")
        }

        // The smart bar (ToolsBar) on a fake layout, 1080 wide and as tall
        // as the phone's bar. Made from text, so that only these tests need
        // the component.
        function smartBar(props, layoutProps) {
            var layout = createTemporaryObject(barLayout, root, layoutProps || {})
            var handler = createTemporaryObject(barHandler, root)
            var bar = Qt.createQmlObject('import QtQuick 2.15; import Parrotfish.Keyboard 1.0;'
                + ' ToolsBar { width: 1080; height: 140; predicts: true }', root, "bar")
            bar.layout = layout
            bar.handler = handler
            for (var key in props || {})
                bar[key] = props[key]
            madeBars.push(bar)
            tryCompare(bar, "typingOpacity", bar.mode === "typing" ? 1 : 0)
            return bar
        }
        property var madeBars: []
        function cleanup() {
            for (var i = 0; i < madeBars.length; ++i)
                madeBars[i].destroy()
            madeBars = []
        }

        // Waits for the crossfade to `mode`.
        function barShows(bar, mode) {
            compare(bar.mode, mode)
            tryCompare(bar, "typingOpacity", mode === "typing" ? 1 : 0)
        }

        // The line's shown slots, left to right.
        function lineSlots(bar) {
            var list = control(bar, "toolLine")
            if (list === null)
                return []
            var slots = findAll(list, function(c) { return c.visible && c.tool !== undefined })
            slots.sort(function(a, b) { return a.x - b.x })
            return slots
        }
        function lineTools(bar) {
            return lineSlots(bar).map(function(c) { return c.tool })
        }
        function lineSlot(bar, tool) {
            return control(control(bar, "toolLine"), "tool-" + tool)
        }

        function iconOf(slot) {
            var icon = find(slot, function(c) { return c.visible && String(c.source).indexOf("image://theme/") === 0 })
            return icon === null ? "" : String(icon.source).substring(14)
        }
        function emojiOf(slot) {
            var image = find(slot, function(c) {
                return c.visible && String(c.source).indexOf("image://parrotfish-emoji/") === 0
            })
            return image === null ? "" : String(image.source).substring(25)
        }

        function test_barTypingControls() {
            var bar = smartBar()
            barShows(bar, "typing")
            var quick = control(bar, "quickSlot"), end = control(bar, "endSlot")
            verify(quick !== null && end !== null, "the quick slot and the toggle")
            compare(quick.tool, "emoji", "the first of the line")
            compare(emojiOf(quick), "1f642")
            compare(iconOf(end), "icon-m-menu")
            compare(end.x + end.width, bar.width, "at the right end")
            compare(quick.x + quick.width, end.x)
            compare(quick.width, bar.height, "square")
            compare(end.width, bar.height)
            compare(bar.reserved, quick.width + end.width)
            compare(control(bar, "toolLine"), null, "no line")
        }

        function test_barToggleShowsLine() {
            var bar = smartBar()
            mouseClick(control(bar, "endSlot"))
            compare(bar.layout.toolsLatched, true)
            barShows(bar, "tools")
            compare(lineTools(bar), ["emoji", "clipboard", "edit", "voice", "translate"])
            compare(control(bar, "quickSlot"), null, "the line has it")
            var end = control(bar, "endSlot")
            compare(iconOf(end), "icon-m-keyboard")
            compare(control(bar, "toolLine").width, end.x)
            mouseClick(end)
            compare(bar.layout.toolsLatched, false)
            barShows(bar, "typing")
            compare(bar.layout.ran, [], "no tool ran")

            mouseClick(control(bar, "endSlot"))
            barShows(bar, "tools")
            mouseClick(lineSlot(bar, "clipboard"))
            compare(bar.layout.ran, [["clipboard", false]])
            compare(bar.layout.toolsLatched, false, "a tap on a tool ends the latch")
            barShows(bar, "panel")
        }

        function test_barNextCharacterReturns() {
            var bar = smartBar({}, {"toolsLatched": true})
            barShows(bar, "tools")
            // as the layout does on a character key
            bar.layout.toolsLatched = Tools.latchAfterKey(true, KeyType.CharacterKey, KeyType.CharacterKey)
            barShows(bar, "typing")
        }

        function test_barAutoLineEmptyField() {
            var bar = smartBar({"emptyField": true})
            barShows(bar, "tools")
            compare(lineTools(bar).length, 5)
            bar.emptyField = false
            barShows(bar, "typing")
        }

        function test_barAutoLineNoPrediction() {
            var bar = smartBar({"predicts": false})
            barShows(bar, "tools")
        }

        function test_barAppSuggestionsWin() {
            var bar = smartBar({"emptyField": true, "appSuggestions": true})
            barShows(bar, "typing")
            mouseClick(control(bar, "endSlot"))
            barShows(bar, "tools")
        }

        function test_barHintWins() {
            var bar = smartBar({"emptyField": true, "hint": true})
            barShows(bar, "typing")
        }

        // One tool (a password field: edit): it takes the toggle's place,
        // and no line comes.
        function test_barPasswordSingleTool() {
            var bar = smartBar({"emptyField": true, "predicts": false}, {"toolsLine": ["edit"]})
            barShows(bar, "typing")
            compare(control(bar, "quickSlot"), null)
            var end = control(bar, "endSlot")
            compare(iconOf(end), "icon-m-text-input")
            compare(bar.reserved, end.width)
            bar.layout.toolsLatched = true
            barShows(bar, "typing")
            mouseClick(end)
            compare(bar.layout.ran, [["edit", false]])
            barShows(bar, "panel")
            compare(lineTools(bar), ["edit"])
            compare(iconOf(control(bar, "endSlot")), "icon-m-keyboard")
        }

        function test_barNoToolsNoToggle() {
            var bar = smartBar({"emptyField": true}, {"toolsLine": []})
            barShows(bar, "typing")
            compare(control(bar, "quickSlot"), null)
            compare(control(bar, "endSlot"), null)
            compare(bar.reserved, 0)
        }

        // A layout without the smart bar (no toolsLine): suggestions only.
        function test_barLayoutWithoutTools() {
            var bar = smartBar({"emptyField": true})
            bar.layout = createTemporaryQmlObject('import QtQuick 2.15; Item {}', root)
            barShows(bar, "typing")
            compare(control(bar, "quickSlot"), null)
            compare(control(bar, "endSlot"), null)
            compare(bar.reserved, 0)
            bar.layout = null
            compare(bar.reserved, 0)
        }

        // Voice input or composing: nothing of the bar's own over the
        // handler's.
        function test_barBlocked() {
            var bar = smartBar({"emptyField": true}, {"toolsBlocked": true, "openTool": "emoji"})
            barShows(bar, "typing")
            compare(control(bar, "quickSlot"), null)
            compare(control(bar, "endSlot"), null)
            compare(bar.reserved, 0)
        }

        function test_barDeleting() {
            var bar = smartBar({"emptyField": true, "deleting": true})
            barShows(bar, "typing")
            verify(control(bar, "endSlot") !== null)
        }

        // The offered emoji shows on the quick slot whatever its tool: a tap
        // takes it, a hold runs the tool.
        function test_barEmoticonOffer() {
            var bar = smartBar({"offer": "\uD83D\uDE09"}, {"toolsLine": ["clipboard", "emoji"]})
            var quick = control(bar, "quickSlot")
            compare(emojiOf(quick), "1f609")
            compare(iconOf(quick), "")
            mouseClick(quick)
            compare(bar.handler.taken, 1)
            compare(bar.layout.ran, [])
            mousePress(quick)
            wait(bar.layout.longPressDelay + 100)
            compare(bar.layout.ran, [["clipboard", true]])
            mouseRelease(quick)
            compare(bar.handler.taken, 1, "the hold takes no emoji")
            compare(bar.layout.ran.length, 1, "nor taps after it")
            barShows(bar, "panel")
        }

        function test_barPanelClose() {
            var bar = smartBar({}, {"openTool": "clipboard"})
            barShows(bar, "panel")
            compare(iconOf(lineSlot(bar, "clipboard")), "icon-m-keyboard", "lit")
            compare(iconOf(lineSlot(bar, "edit")), "icon-m-text-input")
            mouseClick(control(bar, "endSlot"))
            compare(bar.layout.ran, [["clipboard", false]])
            compare(bar.layout.openTool, "")
            barShows(bar, "typing")
        }

        // The translation strip is no panel: the bar goes on, translate lit,
        // emoji still there.
        function test_barStripOpen() {
            var bar = smartBar({}, {"openTool": "translate"})
            barShows(bar, "typing")
            compare(iconOf(control(bar, "endSlot")), "icon-m-menu")
            mouseClick(control(bar, "endSlot"))
            barShows(bar, "tools")
            compare(iconOf(lineSlot(bar, "translate")), "icon-m-keyboard")
            verify(lineSlot(bar, "emoji").enabled)
            mouseClick(lineSlot(bar, "emoji"))
            compare(bar.layout.ran, [["emoji", false]])
        }

        // No tap right after a character key: the toggle, the quick slot and
        // the line's.
        function test_barTapAfterCharacterRefused() {
            var bar = smartBar({}, {"lastCharacterPress": Clock.now()})
            mouseClick(control(bar, "endSlot"))
            mouseClick(control(bar, "quickSlot"))
            compare(bar.layout.toolsLatched, false)
            compare(bar.layout.ran, [])
            mousePress(control(bar, "quickSlot"))
            wait(bar.layout.longPressDelay + 100)
            mouseRelease(control(bar, "quickSlot"))
            compare(bar.layout.ran, [], "no hold either")
            Clock.advance(Tools.tapQuietMs)
            mouseClick(control(bar, "endSlot"))
            compare(bar.layout.toolsLatched, true)
            barShows(bar, "tools")
            bar.layout.lastCharacterPress = Clock.now()
            mouseClick(lineSlot(bar, "edit"))
            compare(bar.layout.ran, [])
        }

        function test_barLineScrolls() {
            var bar = smartBar({"emptyField": true})
            var list = control(bar, "toolLine")
            compare(list.interactive, false, "five fit")
            bar.width = 600
            compare(lineSlots(bar)[0].width, bar.height, "square at least")
            tryVerify(function() { return list.contentWidth > list.width })
            compare(list.interactive, true)
        }

        function test_barNoHeightChange() {
            var bar = smartBar()
            compare(bar.height, 140)
            bar.emptyField = true
            barShows(bar, "tools")
            compare(bar.height, 140)
            compare(control(bar, "toolLine").height, 140)
            bar.layout.openTool = "emoji"
            barShows(bar, "panel")
            compare(bar.height, 140)
            compare(control(bar, "endSlot").height, 140)
        }

        // Added keys on the left: the quick slot and the end control too.
        function test_barLeft() {
            var bar = smartBar({}, {"toolsLeft": true})
            var quick = control(bar, "quickSlot"), end = control(bar, "endSlot")
            compare(bar.mirrored, true)
            compare(end.x, 0)
            compare(quick.x, end.width)
            bar.emptyField = true
            barShows(bar, "tools")
            compare(control(bar, "toolLine").x, control(bar, "endSlot").width)
        }

        // ParrotfishKeyboard.qml is never made here: its tool row glue,
        // checked by its text.
        function test_layoutPutsToolHeaderFirst() {
            var x = new XMLHttpRequest()
            x.open("GET", Qt.resolvedUrl("com/jolla/layouts/parrotfish/ParrotfishKeyboard.qml"), false)
            x.send()
            var text = x.responseText
            var numbers = text.search(/id: numberRow\s/)   // not numberRowConfig
            verify(numbers > 0, "the layout's text")
            verify(text.indexOf("import \"tools\"") >= 0, "the tool row's files")
            var header = text.indexOf("ToolHeader {")
            verify(header >= 0, "a tool header")
            verify(header < numbers, "first of the layout's own children")
            verify(text.indexOf("useTopItem: !splitActive && !toolRowOn") >= 0, "Jolla's bar loader off with the row")
            // One panel at a time, by Tools.panelsClosedBy: voice too (two
            // panels would make the keyboard twice as tall).
            var panels = ["emoji", "clipboard", "edit", "voice"]
            for (var i = 0; i < panels.length; ++i) {
                var handler = new RegExp("on" + panels[i].charAt(0).toUpperCase() + panels[i].slice(1)
                                         + "ViewChanged: \\{?\\s*if \\(" + panels[i] + "View\\)[^}]*"
                                         + "_closePanelsFor\\(\"" + panels[i] + "\"\\)")
                verify(handler.test(text), panels[i] + " closes the other panels")
            }
            verify(/function _closePanelsFor\(opened\)[^}]*Tools\.panelsClosedBy\(opened\)/.test(text),
                   "the rule is Tools.panelsClosedBy")
        }

        // The text editing panel (layouts/parrotfish/edit/), made per test.
        function makeEdit(file, props) {
            var c = Qt.createComponent("com/jolla/layouts/parrotfish/edit/" + file)
            verify(c.status === Component.Ready, file + ": " + c.errorString())
            var o = createTemporaryObject(c, root, props || {})
            verify(o !== null, file)
            return o
        }

        function editPanel(props) {
            editField.clear()
            var p = props || {}
            p.width = 1000
            p.height = 400
            p.keyHeight = 100
            p.field = editField
            if (p.pasteEnabled === undefined)
                p.pasteEnabled = true
            return makeEdit("EditPanel.qml", p)
        }

        function editKey(panel, action) {
            return find(panel, function(c) { return c.objectName === "edit-" + action })
        }

        function keyOf(panel, code) {
            return find(panel, function(c) { return c.key === code && c.keyType !== undefined })
        }

        function test_editSender() {
            editField.clear()
            var sender = makeEdit("EditSender.qml", {"field": editField})
            verify(sender.send("textEnd", true))
            compare(editField.keys, [[Qt.Key_End, Qt.ControlModifier | Qt.ShiftModifier, Maliit.KeyClick],
                                     [Qt.Key_End, Qt.ShiftModifier, Maliit.KeyClick]], "Ctrl+End, then End")
            verify(sender.send("copy", true))
            compare(editField.keys[2], [Qt.Key_C, Qt.ControlModifier, Maliit.KeyClick], "no Shift on Copy")
            verify(!sender.send("select", false), "Select sends nothing")
            compare(editField.keys.length, 3)
            compare(editField.commits, [])
            editField.clear()
            sender.android = true
            verify(!sender.send("left", false), "no cursor keys in an Android app")
            verify(sender.send("delete", false))
            compare(editField.keys, [], "no key events there")
            compare(editField.commits, [["", 0, 1]], "Delete: a deleting commit")
            sender.field = null
            verify(!sender.send("delete", false), "no field")
        }

        // Every key is a Jolla key, inside the panel, found by Jolla's lookup.
        function test_editPanelKeys() {
            var panel = editPanel()
            var actions = ["textStart", "up", "textEnd", "selectAll", "left", "select", "right", "copy", "cut",
                           "lineStart", "down", "lineEnd", "paste", "delete", "keyboard"]
            panel.hasSelection = true
            for (var i = 0; i < actions.length; ++i) {
                var k = editKey(panel, actions[i])
                verify(k !== null, actions[i])
                compare(k.keyType, KeyType.FunctionKey, actions[i])
                compare(k.toolKey, true, actions[i] + ": the handlers leave it alone")
                verify(k.width > 0 && k.height > 0, actions[i])
                var at = k.mapToItem(panel, k.width / 2, k.height / 2)
                verify(at.x > 0 && at.x < panel.width && at.y > 0 && at.y < panel.height, actions[i] + " inside")
                compare(keyAt(panel, at.x, at.y), k, actions[i] + ": keyAt finds it")
            }
            var jolla = [Qt.Key_Backspace, Qt.Key_Return, Qt.Key_Space]
            for (i = 0; i < jolla.length; ++i) {
                var j = keyOf(panel, jolla[i])
                verify(j !== null, "Jolla's key " + jolla[i])
                verify(j.toolKey !== true, "typed through the handler")
                var p = j.mapToItem(panel, j.width / 2, j.height / 2)
                compare(keyAt(panel, p.x, p.y), j)
            }
            compare(find(panel, function(c) { return c.objectName === "edit-undo" }), null, "no undo for now")
            verify(!find(panel, function(c) { return c.objectName === "note" }).visible, "no note in native apps")
        }

        function test_editArrowTap() {
            var panel = editPanel()
            tap(editKey(panel, "left"))
            compare(editField.keys, [[Qt.Key_Left, 0, Maliit.KeyClick]], "once")
            tap(editKey(panel, "lineEnd"))
            compare(editField.keys[1], [Qt.Key_End, 0, Maliit.KeyClick])
        }

        // Held: once at the long press, then every repeatInterval until
        // the lift, which adds nothing.
        function test_editArrowHold() {
            var panel = editPanel({"longPressDelay": 100, "repeatInterval": 30})
            var key = editKey(panel, "right")
            press(key)
            wait(50)
            compare(editField.keys.length, 0, "nothing before the long press")
            wait(250)
            verify(editField.keys.length >= 3, "repeating: " + editField.keys.length)
            release(key)
            var count = editField.keys.length
            wait(150)
            compare(editField.keys.length, count, "the release adds nothing, the repeat stops")
            for (var i = 0; i < count; ++i)
                compare(editField.keys[i], [Qt.Key_Right, 0, Maliit.KeyClick])
        }

        function test_editSelectSticky() {
            var panel = editPanel()
            var select = editKey(panel, "select")
            verify(!select.lit)
            tap(select)
            verify(panel.selecting, "on")
            verify(select.lit, "and lit")
            compare(editField.keys, [], "Select sends nothing")
            tap(editKey(panel, "right"))
            tap(editKey(panel, "textEnd"))
            compare(editField.keys, [[Qt.Key_Right, Qt.ShiftModifier, Maliit.KeyClick],
                                     [Qt.Key_End, Qt.ControlModifier | Qt.ShiftModifier, Maliit.KeyClick],
                                     [Qt.Key_End, Qt.ShiftModifier, Maliit.KeyClick]])
            verify(panel.selecting, "moving keeps it on")
            tap(select)
            verify(!panel.selecting && !select.lit, "off again")
            tap(editKey(panel, "textStart"))
            compare(editField.keys.slice(3), [[Qt.Key_Home, Qt.ControlModifier, Maliit.KeyClick],
                                              [Qt.Key_Home, 0, Maliit.KeyClick]], "Ctrl+Home, then Home")
            tap(editKey(panel, "left"))
            compare(editField.keys[5], [Qt.Key_Left, 0, Maliit.KeyClick])
        }

        function test_editCopyNeedsSelection() {
            var panel = editPanel()
            var copy = editKey(panel, "copy"), cut = editKey(panel, "cut")
            verify(!copy.enabled && !cut.enabled, "nothing selected")
            var at = copy.mapToItem(panel, copy.width / 2, copy.height / 2)
            compare(keyAt(panel, at.x, at.y), null, "Jolla's lookup skips it")
            panel.hasSelection = true
            verify(copy.enabled && cut.enabled)
            tap(editKey(panel, "select"))
            tap(copy)
            compare(editField.keys, [[Qt.Key_C, Qt.ControlModifier, Maliit.KeyClick]])
            verify(!panel.selecting, "Copy ends selecting")
            panel.hasSelection = false
            tap(editKey(panel, "left"))
            verify(!copy.enabled)
            // Selected from the panel: Copy before the app reports it.
            tap(editKey(panel, "select"))
            tap(editKey(panel, "right"))
            verify(copy.enabled, "a selection made here")
            tap(cut)
            compare(editField.keys[editField.keys.length - 1], [Qt.Key_X, Qt.ControlModifier, Maliit.KeyClick])
            verify(!copy.enabled, "cut: nothing selected")
            tap(editKey(panel, "selectAll"))
            compare(editField.keys[editField.keys.length - 1], [Qt.Key_A, Qt.ControlModifier, Maliit.KeyClick])
            verify(copy.enabled, "after Select all")
        }

        function test_editHidden() {
            var panel = editPanel({"hidden": true, "hasSelection": true})
            verify(!editKey(panel, "copy").enabled, "no copying from a password field")
            verify(!editKey(panel, "cut").enabled)
            verify(editKey(panel, "left").enabled, "moving is harmless")
            verify(editKey(panel, "delete").enabled)
        }

        // Android apps take no cursor keys: those are dimmed, a note says why.
        function test_editAndroid() {
            var panel = editPanel({"android": true, "hasSelection": true})
            var dead = ["textStart", "up", "textEnd", "selectAll", "left", "select", "right", "copy", "cut",
                        "lineStart", "down", "lineEnd"]
            for (var i = 0; i < dead.length; ++i) {
                var k = editKey(panel, dead[i])
                compare(k.enabled, false, dead[i])
                var at = k.mapToItem(panel, k.width / 2, k.height / 2)
                compare(keyAt(panel, at.x, at.y), null, dead[i] + ": not found")
            }
            var live = ["paste", "delete", "keyboard"]
            for (i = 0; i < live.length; ++i)
                verify(editKey(panel, live[i]).enabled, live[i])
            var note = find(panel, function(c) { return c.objectName === "note" })
            verify(note.visible && note.height > 0, "the note")
            compare(note.text, "This app takes no cursor keys")
            compare(note.textFormat, Text.PlainText)
            verify(editKey(panel, "textStart").mapToItem(panel, 0, 0).y >= note.height, "the keys under it")
            tap(editKey(panel, "delete"))
            compare(editField.commits, [["", 0, 1]], "Delete deletes after the cursor")
            compare(editField.keys, [])
            panel.android = false
            verify(editKey(panel, "left").enabled)
            verify(!note.visible)
        }

        // The Android guess (FieldText.android) may flip while the panel
        // is in use, which would move keys under the finger: the panel reads
        // it as it opens and, for androidSettle ms, after another field takes
        // the focus (its first reports), and holds it otherwise.
        function test_editAndroidLatched() {
            var panel = editPanel({"visible": false, "androidSettle": 100})
            panel.androidField = true
            verify(panel.android, "closed: follows the field")
            panel.androidField = false
            verify(!panel.android)
            panel.androidField = true
            panel.visible = true
            verify(panel.android, "read as it opens")
            panel.androidField = false
            verify(panel.android, "held while open")
            verify(!editKey(panel, "left").enabled, "the keys don't move under the finger")
            editField.focusTargetChanged(true)
            verify(!panel.android, "read again for another field")
            panel.androidField = true
            verify(panel.android, "followed while the new field reports")
            wait(250)
            panel.androidField = false
            verify(panel.android, "held again once it settled")
            panel.visible = false
            verify(!panel.android, "closed: follows the field again")
            panel.androidField = true
            panel.visible = true
            verify(panel.android, "read on the next open")
        }

        // A long press felt after the panel hid (the hold timer was running)
        // or on a key that turned off sends nothing.
        function test_editHoldAfterHide() {
            var panel = editPanel({"longPressDelay": 100, "repeatInterval": 30})
            var key = editKey(panel, "right")
            press(key)
            panel.visible = false
            wait(250)
            compare(editField.keys, [], "hidden before the long press")
            cancel(key)
            panel.visible = true
            key = editKey(panel, "delete")
            press(key)
            key.enabled = false
            wait(250)
            compare(editField.keys, [], "the key turned off")
            cancel(key)
            panel.visible = false
            panel.run("delete")
            compare(editField.keys, [], "the panel runs nothing while hidden")
        }

        // The layout's text: a long press on the panel's space opens no
        // layout or voice menu, and a finger drifting on a held arrow starts
        // no layout swipe.
        function test_editPanelGestures() {
            var x = new XMLHttpRequest()
            x.open("GET", Qt.resolvedUrl("com/jolla/layouts/parrotfish/voice/LayoutMenu.qml"), false)
            x.send()
            verify(/if \(_open \|\| hold\.running[^)]*\|\| layout\.editView\)\s*return/.test(x.responseText),
                   "the space menu skips the edit panel")
            x = new XMLHttpRequest()
            x.open("GET", Qt.resolvedUrl("com/jolla/layouts/parrotfish/ParrotfishKeyboard.qml"), false)
            x.send()
            var text = x.responseText
            var threshold = text.indexOf("readonly property real _dragThreshold: {")
            verify(threshold > 0, "the drag threshold")
            var block = text.slice(threshold, text.indexOf("\n    }\n", threshold))
            verify(block.indexOf("keyboard.layout.editView === true") > 0, "no layout swipe on the edit panel: " + block)
            verify(block.indexOf("keyboard.layout.swipeOpen !== true") > 0, "no layout swipe before the gate opens")
        }

        function test_editPaste() {
            var panel = editPanel()
            var pasted = spy(panel, "pasteRequested")
            tap(editKey(panel, "select"))
            tap(editKey(panel, "paste"))
            compare(pasted.count, 1)
            verify(!panel.selecting, "Paste ends selecting")
            compare(editField.keys, [], "pasting is the handler's")
            panel.pasteEnabled = false
            verify(!editKey(panel, "paste").enabled, "an empty clipboard")
        }

        function test_editKeyboardKey() {
            var panel = editPanel()
            var closed = spy(panel, "closeRequested")
            tap(editKey(panel, "keyboard"))
            compare(closed.count, 1)
            compare(editField.keys, [])
        }

        // Jolla's keys type through the handler; the panel only ends selecting.
        function test_editJollaKeysEndSelecting() {
            var panel = editPanel()
            var codes = [Qt.Key_Space, Qt.Key_Backspace, Qt.Key_Return]
            for (var i = 0; i < codes.length; ++i) {
                tap(editKey(panel, "select"))
                verify(panel.selecting)
                tap(keyOf(panel, codes[i]))
                verify(!panel.selecting, "key " + codes[i] + " ends selecting")
            }
            compare(editField.keys, [], "sent nothing itself")
            compare(editField.commits, [])
        }

        function test_editCloseResets() {
            var panel = editPanel()
            tap(editKey(panel, "select"))
            panel.visible = false
            verify(!panel.selecting, "closing ends selecting")
            panel.visible = true
            tap(editKey(panel, "select"))
            editField.focusTargetChanged(true)
            verify(!panel.selecting, "another field ends it")
        }

        // A handler as the edit session sees it: begun and ended count its
        // cursorSlideBegin and cursorSlideEnd calls.
        function editHandler() {
            return createTemporaryQmlObject('import QtQuick 2.15; QtObject {'
                + ' property bool allows: true; property string preedit: ""; property int begun: 0;'
                + ' property int ended: 0; function canSlideCursor() { return allows }'
                + ' function cursorSlideBegin() { begun++; preedit = "" }'
                + ' function cursorSlideEnd() { ended++ } }', root)
        }

        // The panel's session with the handler (EditSession): told as the
        // panel opens and closes, refused by it, and a word in preedit sent
        // in before the panel's keys.
        function test_editSession() {
            var session = makeEdit("EditSession.qml")
            var h = editHandler()
            verify(session.begin(h), "opens")
            compare(h.begun, 1, "the handler told")
            session.beforeKeys()
            compare(h.begun, 1, "nothing in preedit: nothing to do")
            h.preedit = "tha"
            session.beforeKeys()
            compare(h.begun, 2, "a word in preedit goes in before the keys")
            compare(h.preedit, "")
            session.end()
            compare(h.ended, 1, "told as it closes")
            session.end()
            compare(h.ended, 1, "only once")
            h.preedit = "tha"
            session.beforeKeys()
            compare(h.begun, 2, "closed: not its business")
            h.allows = false
            verify(!session.begin(h), "the handler refuses (a Chinese composition)")
            compare(h.begun, 2, "refused: not told")
            session.end()
            compare(h.ended, 1, "nor told of the close")
            verify(session.begin(null), "no handler: opens")
            session.end()
            var plain = createTemporaryQmlObject('import QtQuick 2.15; QtObject { property string preedit: "x" }', root)
            verify(session.begin(plain), "a handler without the calls (the plain one): opens")
            session.beforeKeys()
            session.end()
        }

        // The panel asks for the preedit to go in before every key it sends.
        function test_editKeysAboutToSend() {
            var panel = editPanel()
            var seen = []
            panel.keysAboutToSend.connect(function() { seen.push(editField.keys.length + editField.commits.length) })
            tap(editKey(panel, "left"))
            compare(seen, [0], "before the arrow's key")
            tap(editKey(panel, "select"))
            compare(seen, [0], "Select sends nothing")
            tap(editKey(panel, "paste"))
            compare(seen, [0], "Paste is the handler's")
            tap(editKey(panel, "delete"))
            compare(seen, [0, 1], "before Delete's key")
            panel.android = true
            tap(editKey(panel, "delete"))
            compare(seen, [0, 1, 2], "before the deleting commit")
        }

        // The text editing panel's glue in ParrotfishKeyboard.qml, checked
        // by its text: in place of the rows, closed with the others, the
        // handler told as it opens and closes.
        function test_layoutHostsEditPanel() {
            var x = new XMLHttpRequest()
            x.open("GET", Qt.resolvedUrl("com/jolla/layouts/parrotfish/ParrotfishKeyboard.qml"), false)
            x.send()
            var text = x.responseText
            verify(text.indexOf("import \"edit\"") >= 0, "the panel's files")
            var panel = text.indexOf("EditPanel {")
            verify(panel > text.search(/id: numberRow\s/), "after the rows")
            verify(/EditPanel \{\s*visible: parrotfishLayout\.editView/.test(text), "shown by editView")
            verify(text.indexOf("height: parrotfishLayout._numberRowHeight + 4 * parrotfishLayout.keyHeight", panel) > panel,
                   "as tall as the other panels")
            verify(text.indexOf("_rowsShown: !emojiView && !voiceView && !clipboardView && !editView") >= 0,
                   "the rows hide")
            verify(/if \(closed\.indexOf\("edit"\) >= 0\)\s*editView = false/.test(text), "closed by the others")
            verify(/property QtObject editSession: EditSession \{\s*\}/.test(text), "the session")
            var changed = text.indexOf("onEditViewChanged: {")
            var begin = text.indexOf("if (editSession.begin(_handlerInUse))", changed)
            var close = text.indexOf("_closePanelsFor(\"edit\")", changed)
            var refused = text.indexOf("editView = false", changed)
            var end = text.indexOf("editSession.end()", changed)
            verify(changed > 0 && begin > changed, "opening asks the handler")
            verify(close > begin && refused > close && end > refused,
                   "only once it agrees are the other panels closed; refused, the panel stays shut")
            verify(text.indexOf("cursorSlideBegin") < 0, "the handler told through the session only")
            verify(/onKeysAboutToSend: parrotfishLayout\.editSession\.beforeKeys\(\)/.test(text),
                   "a word in preedit goes in before the panel's keys")
            verify(/onInputHandlerChanged: \{[^}]*editView = false/.test(text), "closed with another handler")
            var block = text.slice(panel, text.indexOf("\n    }\n", panel))
            verify(/\n        androidField: FieldText\.android\(MInputMethodQuick\)\n/.test(block),
                   "the Android guess, latched by the panel")
            verify(!/\n        android:/.test(block), "not bound live")
            verify(/\n        hidden: MInputMethodQuick\.hiddenText \|\| parrotfishLayout\.passwordField\n/.test(block),
                   "no Copy or Cut in a password field, also once shown")
            verify(text.indexOf("\"edit\": editPanelOn") >= 0, "the tool row's edit key with the switch")
            verify(text.indexOf("key: \"/apps/parrotfish-keyboard/edit-panel\"") >= 0, "the switch")
        }

        // The translation strip's tool row glue in ParrotfishKeyboard.qml,
        // checked by its text (tst_strip.qml runs it in the real layout).
        function test_layoutHostsTranslateTool() {
            var x = new XMLHttpRequest()
            x.open("GET", Qt.resolvedUrl("com/jolla/layouts/parrotfish/ParrotfishKeyboard.qml"), false)
            x.send()
            var text = x.responseText
            var header = text.indexOf("ToolHeader {")
            var strip = text.indexOf("TranslateStrip {")
            verify(header > 0 && strip > header, "the strip under the tool row and its bar")
            verify(strip < text.search(/id: numberRow\s/), "above the rows")
            verify(/"translate": [^\n]*Translator\.available/.test(text), "the key only with a pack")
            verify(/tool === "translate"/.test(text), "runTool knows it")
            verify(/row\.exempt: /.test(text), "the translate key taps while the strip blocks the row")
            verify(/if \(closed\.indexOf\("translate"\) >= 0[^)]*\)\s*translateSession\.end\(\)/.test(text),
                   "closed by the panels")
            verify(text.indexOf("KeySettings.stripCap") < 0, "the strip counted by KeySettings.keyHeight")
            verify(/toolRowHeight \+ strip\)/.test(text), "with the tool row")
        }

        function test_clipboardAges() {
            ClipboardHistory.add("old", Clock.now() - 12 * 60000)
            showClipboard(["new"])
            compare(textKeys(clipboard)[0].age, "0 min")
            compare(textKeys(clipboard)[1].age, "12 min")
        }
    }
}
