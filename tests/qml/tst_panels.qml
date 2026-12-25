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

    Component { id: spyComponent; SignalSpy {} }

    // What the smart bar reads of its layout; runTool() records the calls
    // and opens or closes the tool's panel as the layout does.
    Component {
        id: barLayout
        Item {
            property var toolsLine: ["emoji", "clipboard", "edit", "voice", "translate"]
            property string openTool: ""
            property bool toolsLatched: false
            property bool toolsDismissed: false
            property bool toolsBlocked: false
            property bool toolsLeft: false
            property bool splitEmojiKey: true   // split's emoji key is there
            property bool stripOpen: false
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
            property var pasted: []
            function paste(text) { pasted = pasted.concat([text]) }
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

        function spy(target, signalName) {
            return createTemporaryObject(spyComponent, root, {"target": target, "signalName": signalName})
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

        // A panel open: its tool lit in the line with its own icon and a
        // highlight; the keyboard only on the close control.
        function test_barPanelClose() {
            var bar = smartBar({}, {"openTool": "clipboard"})
            barShows(bar, "panel")
            var lit = lineSlot(bar, "clipboard")
            compare(iconOf(lit), "icon-m-clipboard", "lit: its own icon")
            verify(control(lit, "litHighlight") !== null, "lit: highlighted")
            compare(iconOf(lineSlot(bar, "edit")), "icon-m-text-input")
            compare(control(lineSlot(bar, "edit"), "litHighlight"), null, "the others are not")
            var keyboards = findAll(bar, function(c) {
                return c.visible && String(c.source) === "image://theme/icon-m-keyboard"
            })
            compare(keyboards.length, 1, "one keyboard icon")
            compare(iconOf(control(bar, "endSlot")), "icon-m-keyboard", "on the close control")
            compare(control(control(bar, "endSlot"), "litHighlight"), null, "the close control is not lit")
            mouseClick(lit)
            compare(bar.layout.ran, [["clipboard", false]], "the lit tool closes its panel")
            barShows(bar, "typing")
            bar.layout.openTool = "clipboard"
            barShows(bar, "panel")
            mouseClick(control(bar, "endSlot"))
            compare(bar.layout.ran, [["clipboard", false], ["clipboard", false]])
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
            var translate = lineSlot(bar, "translate")
            compare(translate.iconName, "icon-m-language-choice", "lit: its own icon")
            verify(control(translate, "litHighlight") !== null, "lit: highlighted")
            verify(lineSlot(bar, "emoji").enabled)
            mouseClick(lineSlot(bar, "emoji"))
            compare(bar.layout.ran, [["emoji", false]])
        }

        // The strip open with the translate tool in the quick slot: lit there.
        function test_barQuickSlotLit() {
            var bar = smartBar({}, {"toolsLine": ["translate", "emoji"], "openTool": "translate"})
            barShows(bar, "typing")
            var quick = control(bar, "quickSlot")
            compare(quick.iconName, "icon-m-language-choice")
            verify(control(quick, "litHighlight") !== null)
        }

        // Ruling S4: the end control of the automatic line (an empty field)
        // dismisses it; the toggle opens it again, the keyboard control
        // returns to Typing.
        function test_barDismissAutoLine() {
            var bar = smartBar({"emptyField": true})
            barShows(bar, "tools")
            mouseClick(control(bar, "endSlot"))
            compare(bar.layout.toolsLatched, false)
            compare(bar.layout.toolsDismissed, true, "dismissed")
            barShows(bar, "typing")
            compare(iconOf(control(bar, "endSlot")), "icon-m-menu", "the toggle")
            compare(bar.layout.ran, [], "no tool ran")
            mouseClick(control(bar, "endSlot"))
            compare(bar.layout.toolsLatched, true)
            barShows(bar, "tools")
            mouseClick(control(bar, "endSlot"))
            barShows(bar, "typing")
            compare(bar.layout.toolsDismissed, true)
            bar.layout.toolsDismissed = false   // as the layout does when the field changes
            barShows(bar, "tools")
        }

        // The same in a field that never predicts (the plain handler).
        function test_barDismissNoPrediction() {
            var bar = smartBar({"predicts": false})
            barShows(bar, "tools")
            mouseClick(control(bar, "endSlot"))
            barShows(bar, "typing")
            compare(bar.layout.toolsDismissed, true)
        }

        // A layout without toolsDismissed: the end control still ends the
        // latch, without an error.
        function test_barDismissWithoutLayoutState() {
            var bar = smartBar()
            var layout = createTemporaryQmlObject('import QtQuick 2.15; Item {'
                + ' property var toolsLine: ["emoji", "edit"]; property string openTool: "";'
                + ' property bool toolsLatched: true; property double lastCharacterPress: 0;'
                + ' function runTool(tool, held) {} }', root)
            bar.layout = layout
            barShows(bar, "tools")
            mouseClick(control(bar, "endSlot"))
            compare(layout.toolsLatched, false)
            barShows(bar, "typing")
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

        // Ruling S6: the line starts with Paste while there is something to
        // paste: the clipboard's text beside the icon, as Jolla's button,
        // which tells it from the clipboard history (the same icon alone).
        function test_barPasteSlot() {
            Clipboard.text = "two\nlines"
            var bar = smartBar({"emptyField": true, "pasteEnabled": true})
            barShows(bar, "tools")
            var slot = control(bar, "pasteSlot"), list = control(bar, "toolLine")
            verify(slot !== null, "a Paste slot")
            compare(slot.x, 0, "first")
            verify(slot.width >= bar.height, "10 mm at least")
            compare(slot.height, bar.height)
            compare(list.x, slot.width, "then the tools")
            compare(list.x + list.width, control(bar, "endSlot").x)
            compare(iconOf(slot), "icon-m-clipboard")
            compare(iconOf(lineSlot(bar, "clipboard")), "icon-m-clipboard")
            compare(control(slot, "slotLabel").text, "two lines")
            compare(control(lineSlot(bar, "clipboard"), "slotLabel"), null, "the history: no text")
            compare(lineTools(bar), ["emoji", "clipboard", "edit", "voice", "translate"], "not a tool")
            compare(list.interactive, false, "the tools still fit")
            mouseClick(slot)
            compare(bar.handler.pasted, ["two\nlines"], "the text as it is")
            compare(bar.layout.ran, [], "no tool ran")
            bar.pasteEnabled = false
            compare(control(bar, "pasteSlot"), null, "nothing to paste")
            compare(list.x, 0)
        }

        // As the tools: refused right after a character key, a hold pastes
        // nothing, a tap ends the latch.
        function test_barPasteTap() {
            Clipboard.text = "text"
            var bar = smartBar({"pasteEnabled": true}, {"toolsLatched": true, "lastCharacterPress": Clock.now()})
            barShows(bar, "tools")
            mouseClick(control(bar, "pasteSlot"))
            compare(bar.handler.pasted, [], "a stray tap")
            Clock.advance(Tools.tapQuietMs)
            mousePress(control(bar, "pasteSlot"))
            wait(bar.layout.longPressDelay + 100)
            mouseRelease(control(bar, "pasteSlot"))
            compare(bar.handler.pasted, [], "held")
            compare(bar.layout.toolsLatched, true)
            mouseClick(control(bar, "pasteSlot"))
            compare(bar.handler.pasted, ["text"])
            compare(bar.layout.toolsLatched, false)
            barShows(bar, "typing")
            compare(control(bar, "pasteSlot"), null, "Typing: Jolla's button, in the suggestions")
        }

        // Paste doesn't count as a tool: with one tool there is no line, and
        // Jolla's button stays reachable.
        function test_barPasteIsNoTool() {
            var bar = smartBar({"emptyField": true, "predicts": false, "pasteEnabled": true}, {"toolsLine": ["edit"]})
            barShows(bar, "typing")
            compare(control(bar, "endSlot").tool, "edit")
            compare(bar.reserved, bar.height)
            compare(control(bar, "pasteSlot"), null)
            bar.layout.toolsLine = []
            barShows(bar, "typing")
            compare(control(bar, "endSlot"), null)
        }

        function test_barPasteLeft() {
            Clipboard.text = "text"
            var bar = smartBar({"emptyField": true, "pasteEnabled": true}, {"toolsLeft": true})
            var slot = control(bar, "pasteSlot"), list = control(bar, "toolLine")
            compare(slot.x, control(bar, "endSlot").width)
            compare(list.x, slot.x + slot.width)
            compare(list.x + list.width, bar.width)
        }

        // The column: Paste on top, the tools under it.
        function test_columnPasteSlot() {
            Clipboard.text = "text"
            var bar = toolColumn({"pasteEnabled": true}, {"toolsLatched": true}, 1200)
            bar.handler = createTemporaryObject(barHandler, root)
            barShows(bar, "tools")
            var slot = control(bar, "pasteSlot"), list = control(bar, "toolLine")
            verify(slot !== null, "a Paste slot")
            compare(slot.x, 0)
            compare(slot.y, 0)
            compare(slot.width, bar.width)
            compare(slot.height, Theme.itemSizeSmall)
            compare(list.y, slot.height)
            compare(list.y + list.height, control(bar, "endSlot").y)
            compare(control(slot, "slotLabel").text, "text")
            mouseClick(slot)
            compare(bar.handler.pasted, ["text"])
            barShows(bar, "typing")
            compare(control(bar, "pasteSlot"), null)
            bar.layout.toolsLatched = true
            bar.pasteEnabled = false
            barShows(bar, "tools")
            compare(control(bar, "pasteSlot"), null)
            compare(list.y, 0)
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

        // Split landscape's middle column (decision D1): the smart bar top
        // to bottom, 150 wide, on the fake layout. Made from text, as
        // smartBar().
        function toolColumn(props, layoutProps, height) {
            var layout = createTemporaryObject(barLayout, root, layoutProps || {})
            var bar = Qt.createQmlObject('import QtQuick 2.15; import Parrotfish.Keyboard 1.0;'
                + ' ToolsBar { vertical: true; width: 150; predicts: true }', root, "column")
            bar.height = height || 1000
            bar.layout = layout
            for (var key in props || {})
                bar[key] = props[key]
            madeBars.push(bar)
            tryCompare(bar, "typingOpacity", bar.mode === "typing" ? 1 : 0)
            return bar
        }
        // The column's shown slots, top to bottom.
        function columnSlots(bar) {
            return lineSlots(bar).sort(function(a, b) { return a.y - b.y })
        }

        // Typing: nothing of the column's own; the split's emoji key is the
        // quick slot and its hold the toggle.
        function test_columnTypingShowsNothing() {
            var bar = toolColumn()
            barShows(bar, "typing")
            compare(control(bar, "quickSlot"), null, "no quick slot")
            compare(control(bar, "endSlot"), null, "no toggle")
            compare(control(bar, "toolLine"), null, "no line")
            compare(bar.reserved, 0)
        }

        // Latched: the line top to bottom, each slot the column's width and
        // at least the bar's height (10 mm, Theme), the keyboard control at
        // its foot; a plain tap picks a tool.
        function test_columnLine() {
            var bar = toolColumn({}, {"toolsLatched": true})
            barShows(bar, "tools")
            var list = control(bar, "toolLine")
            compare(list.orientation, ListView.Vertical)
            var slots = columnSlots(bar)
            compare(slots.map(function(s) { return s.tool }), ["emoji", "clipboard", "edit", "voice", "translate"])
            for (var i = 0; i < slots.length; ++i) {
                compare(slots[i].width, bar.width, slots[i].tool + ": the column's width")
                verify(slots[i].height >= Theme.itemSizeSmall, slots[i].tool + ": 10 mm at least")
                verify(slots[i].height <= 1.15 * Theme.itemSizeSmall, slots[i].tool + ": at most 1.15")
            }
            var end = control(bar, "endSlot")
            compare(iconOf(end), "icon-m-keyboard")
            compare(end.x, 0)
            compare(end.width, bar.width)
            compare(end.height, Theme.itemSizeSmall)
            compare(end.y + end.height, bar.height, "at its foot")
            compare(list.y, 0)
            compare(list.height, end.y)
            compare(list.width, bar.width)
            compare(list.interactive, false, "five fit")
            mouseClick(lineSlot(bar, "clipboard"))
            compare(bar.layout.ran, [["clipboard", false]])
            compare(bar.layout.toolsLatched, false, "a tap on a tool ends the latch")
        }

        // The keyboard control at the foot: back to Typing, no tool run.
        function test_columnClose() {
            var bar = toolColumn({}, {"toolsLatched": true})
            barShows(bar, "tools")
            mouseClick(control(bar, "endSlot"))
            compare(bar.layout.toolsLatched, false)
            compare(bar.layout.ran, [])
            barShows(bar, "typing")
            compare(control(bar, "endSlot"), null)
        }

        // A short column: the line scrolls, the slots stay 10 mm.
        function test_columnLineScrolls() {
            var bar = toolColumn({}, {"toolsLatched": true}, 600)
            barShows(bar, "tools")
            var list = control(bar, "toolLine")
            compare(columnSlots(bar)[0].height, Theme.itemSizeSmall, "10 mm at least")
            tryVerify(function() { return list.contentHeight > list.height })
            compare(list.interactive, true)
        }

        // The bar's rules: the automatic line, app suggestions and the hint
        // win, Backspace drags and voice block it.
        function test_columnRules() {
            var bar = toolColumn({"emptyField": true})
            barShows(bar, "tools")
            bar.appSuggestions = true
            barShows(bar, "typing")
            bar.appSuggestions = false
            bar.hint = true
            barShows(bar, "typing")
            bar.hint = false
            bar.deleting = true
            barShows(bar, "typing")
            bar.deleting = false
            bar.layout.toolsBlocked = true
            barShows(bar, "typing")
            compare(control(bar, "endSlot"), null)
            bar.layout.toolsBlocked = false
            bar.emptyField = false
            bar.predicts = false
            barShows(bar, "tools")
        }

        // One tool (a password field: edit): no line, no control; the
        // column's own edit button is that tool.
        function test_columnPasswordSingleTool() {
            var bar = toolColumn({"emptyField": true}, {"toolsLine": ["edit"], "toolsLatched": true})
            barShows(bar, "typing")
            compare(control(bar, "endSlot"), null)
            compare(control(bar, "toolLine"), null)
            compare(bar.reserved, 0)
        }

        // The stray-tap guard and the long press delay hold in the column.
        function test_columnTapAfterCharacterRefused() {
            var bar = toolColumn({}, {"toolsLatched": true, "lastCharacterPress": Clock.now()})
            barShows(bar, "tools")
            mouseClick(lineSlot(bar, "edit"))
            mouseClick(control(bar, "endSlot"))
            compare(bar.layout.ran, [])
            compare(bar.layout.toolsLatched, true)
            Clock.advance(Tools.tapQuietMs)
            var slot = lineSlot(bar, "edit")
            mousePress(slot)
            wait(bar.layout.longPressDelay - 150)
            compare(bar.layout.ran, [], "not before the long press delay")
            mouseRelease(slot)
            compare(bar.layout.ran, [["edit", false]], "a plain tap")
        }

        // Ruling S5 in the column: while the translation strip is open the
        // automatic line never shows; a latch still does.
        function test_columnStripOpen() {
            var bar = toolColumn({"emptyField": true}, {"stripOpen": true})
            barShows(bar, "typing")
            bar.layout.toolsLatched = true
            barShows(bar, "tools")
            bar.layout.toolsLatched = false
            barShows(bar, "typing")
            bar.layout.stripOpen = false
            barShows(bar, "tools")
        }

        // Ruling S4 in the column: the keyboard control dismisses the
        // automatic line until the layout clears the dismissal.
        function test_columnDismissAutoLine() {
            var bar = toolColumn({"emptyField": true})
            barShows(bar, "tools")
            mouseClick(control(bar, "endSlot"))
            compare(bar.layout.toolsDismissed, true, "dismissed")
            barShows(bar, "typing")
            compare(control(bar, "endSlot"), null, "nothing left in the column")
            compare(bar.layout.ran, [], "no tool ran")
            bar.layout.toolsDismissed = false   // as the layout does when the field changes
            barShows(bar, "tools")
        }

        // Split without the emoji key (e-mail and address fields): the
        // toggle at the column's foot, where the close control is while the
        // line shows. The same place opens and closes.
        function test_columnToggleWithoutEmojiKey() {
            var bar = toolColumn({}, {"splitEmojiKey": false, "toolsLine": ["edit", "voice", "translate"]})
            barShows(bar, "typing")
            var end = control(bar, "endSlot")
            verify(end !== null, "the toggle")
            compare(iconOf(end), "icon-m-menu")
            compare(end.x, 0)
            compare(end.width, bar.width)
            compare(end.height, Theme.itemSizeSmall, "10 mm")
            compare(end.y + end.height, bar.height, "at the foot")
            compare(bar.reserved, end.height, "the length it takes")
            compare(control(bar, "quickSlot"), null, "no quick slot")
            compare(control(bar, "toolLine"), null, "no line")
            var y = end.y
            mouseClick(end)
            compare(bar.layout.toolsLatched, true)
            barShows(bar, "tools")
            end = control(bar, "endSlot")
            compare(iconOf(end), "icon-m-keyboard", "now it closes")
            compare(end.y, y, "the same place")
            compare(end.height, Theme.itemSizeSmall)
            compare(control(bar, "toolLine").height, end.y, "the line above it")
            compare(columnSlots(bar).map(function(s) { return s.tool }), ["edit", "voice", "translate"])
            mouseClick(end)
            compare(bar.layout.toolsLatched, false)
            compare(bar.layout.ran, [], "no tool ran")
            barShows(bar, "typing")
            compare(iconOf(control(bar, "endSlot")), "icon-m-menu")
        }

        // The automatic line dismissed, or held back by app suggestions, a
        // hint or the strip: the toggle still opens it.
        function test_columnToggleReachesTheTools() {
            var bar = toolColumn({"predicts": false}, {"splitEmojiKey": false})
            barShows(bar, "tools")
            mouseClick(control(bar, "endSlot"))
            compare(bar.layout.toolsDismissed, true)
            barShows(bar, "typing")
            verify(control(bar, "endSlot") !== null, "dismissed: the toggle")
            mouseClick(control(bar, "endSlot"))
            barShows(bar, "tools")
            mouseClick(control(bar, "endSlot"))
            barShows(bar, "typing")
            bar.layout.toolsDismissed = false
            barShows(bar, "tools")
            var holds = [[bar, "appSuggestions"], [bar, "hint"], [bar.layout, "stripOpen"]]
            for (var i = 0; i < holds.length; ++i) {
                holds[i][0][holds[i][1]] = true
                barShows(bar, "typing")
                verify(control(bar, "endSlot") !== null, holds[i][1] + ": the toggle")
                mouseClick(control(bar, "endSlot"))
                barShows(bar, "tools")
                bar.layout.toolsLatched = false
                holds[i][0][holds[i][1]] = false
            }
        }

        // No toggle: the emoji key is there, one tool or none, voice or
        // composing, a layout that doesn't say.
        function test_columnToggleOnlyWhereNeeded() {
            var bar = toolColumn({}, {"splitEmojiKey": false})
            compare(bar.reserved, Theme.itemSizeSmall)
            bar.layout.splitEmojiKey = true
            compare(control(bar, "endSlot"), null, "the emoji key opens the line")
            compare(bar.reserved, 0)
            bar.layout.splitEmojiKey = false
            verify(control(bar, "endSlot") !== null)
            bar.layout.toolsLine = ["edit"]
            compare(control(bar, "endSlot"), null, "a single tool")
            compare(bar.reserved, 0)
            bar.layout.toolsLine = []
            compare(control(bar, "endSlot"), null, "no tool")
            compare(bar.reserved, 0)
            bar.layout.toolsLine = ["edit", "voice"]
            bar.layout.toolsBlocked = true
            compare(control(bar, "endSlot"), null, "blocked")
            compare(bar.reserved, 0)
            bar.layout.toolsBlocked = false
            compare(bar.reserved, Theme.itemSizeSmall)
            bar.layout = createTemporaryQmlObject('import QtQuick 2.15; Item {'
                + ' property var toolsLine: ["edit", "voice"]; property string openTool: "" }', root)
            compare(control(bar, "endSlot"), null, "a layout that doesn't say")
            compare(bar.reserved, 0)
        }

        // The toggle refuses a stray tap while typing, as the bar's.
        function test_columnToggleAfterCharacterRefused() {
            var bar = toolColumn({}, {"splitEmojiKey": false, "lastCharacterPress": Clock.now()})
            verify(control(bar, "endSlot") !== null, "the toggle")
            mouseClick(control(bar, "endSlot"))
            compare(bar.layout.toolsLatched, false)
            Clock.advance(Tools.tapQuietMs)
            mouseClick(control(bar, "endSlot"))
            compare(bar.layout.toolsLatched, true)
        }

        // MiddleColumn tells the handler's column how much the toggle takes,
        // and hides it with itself under a panel.
        function test_middleColumnToggle() {
            var layout = createTemporaryQmlObject('import QtQuick 2.15; Item { property bool emojiView: false;'
                + ' property bool clipboardView: false; property bool editView: false; property bool pickerOpen: false;'
                + ' property bool voiceView: false;'
                + ' property var toolsLine: ["clipboard", "edit"]; property bool splitEmojiKey: false;'
                + ' property bool toolsLatched: false;'
                + ' property string openTool: clipboardView ? "clipboard" : editView ? "edit" : "" }', root)
            var column = createTemporaryQmlObject('import QtQuick 2.15; import Parrotfish.Keyboard 1.0;'
                + ' MiddleColumn { width: 150; height: 1000; predicts: true }', root)
            column.layout = layout
            verify(control(column, "endSlot") !== null, "the toggle")
            compare(column.reserved, Theme.itemSizeSmall)
            var panels = ["clipboardView", "editView", "voiceView", "pickerOpen"]   // the last: the strip's languages
            for (var i = 0; i < panels.length; ++i) {
                layout[panels[i]] = true
                compare(control(column, "endSlot"), null, panels[i] + ": hidden")
                layout[panels[i]] = false
                verify(control(column, "endSlot") !== null, panels[i] + ": back")
            }
            layout.splitEmojiKey = true
            compare(control(column, "endSlot"), null)
            compare(column.reserved, 0)
        }

        // MiddleColumn holds the column's ToolsBar and tells the handler's
        // column content when to step aside.
        function test_middleColumnHostsToolLine() {
            var layout = createTemporaryObject(barLayout, root)
            var column = createTemporaryQmlObject('import QtQuick 2.15; import Parrotfish.Keyboard 1.0;'
                + ' MiddleColumn { width: 150; height: 1000; predicts: true }', root)
            column.layout = layout
            var tools = control(column, "toolsColumn")
            verify(tools !== null, "a ToolsBar in the column")
            compare(tools.vertical, true)
            compare(tools.layout, layout)
            compare(tools.width, column.width)
            compare(tools.height, column.height)
            compare(column.toolsShown, false)
            compare(column.typingOpacity, 1)
            layout.toolsLatched = true
            compare(column.toolsShown, true)
            tryCompare(column, "typingOpacity", 0)
            layout.toolsLatched = false
            column.emptyField = true
            compare(column.toolsShown, true, "the automatic line")
            column.hint = true
            compare(column.toolsShown, false, "the hint wins")
            column.hint = false
            column.appSuggestions = true
            compare(column.toolsShown, false, "app suggestions win")
            column.appSuggestions = false
            column.deleting = true
            compare(column.toolsShown, false, "a Backspace drag")
            column.deleting = false
            column.predicts = false
            column.emptyField = false
            compare(column.toolsShown, true, "a field that never predicts")
            var handler = createTemporaryObject(barHandler, root)
            column.handler = handler
            compare(tools.handler, handler)
            compare(tools.pasteEnabled, false)
            column.pasteEnabled = true
            compare(tools.pasteEnabled, true)
        }

        // EmojiButtonKey, split landscape's emoji key, on a layout with the
        // smart bar's state.
        function splitKey(layoutProps) {
            var layout = createTemporaryQmlObject('import QtQuick 2.15; Item { property bool splitActive: true;'
                + ' property bool emojiAllowed: true; property bool emojiView: false;'
                + ' property bool toolsLatched: false; property int longPressDelay: 400;'
                + ' property bool toolsBlocked: false;'
                + ' property var toolsLine: ["emoji", "clipboard", "edit"] }', root)
            for (var k in layoutProps || {})
                layout[k] = layoutProps[k]
            var c = Qt.createComponent("com/jolla/layouts/parrotfish/emoji/EmojiButtonKey.qml")
            verify(c.status === Component.Ready, c.errorString())
            var key = createTemporaryObject(c, root, {"layout": layout, "width": 100, "height": 100})
            verify(key !== null, "the split emoji key")
            return key
        }

        // Decision D1: a tap opens emoji, a hold (the layout's long press
        // delay) latches the tool line, which the middle column shows.
        function test_splitKeyHoldLatches() {
            var key = splitKey()
            var layout = key.layout
            verify(key.active)
            tap(key)
            compare(layout.emojiView, true, "a tap: emoji")
            compare(layout.toolsLatched, false)
            layout.emojiView = false
            press(key)
            wait(layout.longPressDelay - 200)
            compare(layout.toolsLatched, false, "not before the long press delay")
            wait(300)
            compare(layout.toolsLatched, true, "a hold: the tool line")
            release(key)
            compare(layout.emojiView, false, "no emoji after the hold")
            compare(layout.toolsLatched, true, "still latched after the release")

            // Fewer than two tools: no line to show, the hold opens emoji.
            layout.toolsLatched = false
            layout.toolsLine = ["emoji"]
            hold(key, layout.longPressDelay + 100)
            compare(layout.toolsLatched, false)
            compare(layout.emojiView, true, "one tool: emoji")

            // No tool row to make way for any more.
            var x = new XMLHttpRequest()
            x.open("GET", Qt.resolvedUrl("com/jolla/layouts/parrotfish/emoji/EmojiButtonKey.qml"), false)
            x.send()
            verify(x.responseText.length > 0, "the key's text")
            compare(x.responseText.indexOf("toolRowOn"), -1, "no tool row")
        }

        // The offered emoji: a tap takes it, a hold still latches the line.
        function test_splitKeyOffer() {
            var offering = createTemporaryQmlObject('import QtQuick 2.15; QtObject {'
                + ' property var emoticonBefore: ({ "emoji": "\uD83D\uDE09" }); property int taken: 0;'
                + ' function replaceEmoticon() { taken++ } }', root)
            keyboard.inputHandler = offering
            try {
                var key = splitKey()
                compare(key.offer, "\uD83D\uDE09")
                tap(key)
                compare(offering.taken, 1, "a tap takes the offer")
                compare(key.layout.emojiView, false)
                hold(key, key.layout.longPressDelay + 100)
                compare(offering.taken, 1, "the hold takes nothing")
                compare(key.layout.toolsLatched, true)
            } finally {
                keyboard.inputHandler = null
            }
        }

        // A touch given up by the touch area, or slid off onto another key,
        // neither latches the line nor opens emoji.
        function test_splitKeyCancelled() {
            var key = splitKey()
            var layout = key.layout
            press(key)
            cancel(key)
            wait(layout.longPressDelay + 100)
            compare(layout.toolsLatched, false, "cancelled: no hold")
            compare(layout.emojiView, false, "cancelled: no tap")
            var other = createTemporaryQmlObject('import QtQuick 2.15; Item { property bool pressed: false }', root)
            press(key)
            slide(key, other)
            wait(layout.longPressDelay + 100)
            compare(layout.toolsLatched, false, "slid off: no hold")
            compare(layout.emojiView, false, "slid off: no tap")
            keyboard.lastPressedKey = null
            tap(key)
            compare(layout.emojiView, true, "the next tap as ever")
        }

        // Voice input or pinyin composing (toolsBlocked): a hold latches
        // nothing, which would show the line only after the candidate was
        // picked. The release is a tap, as before.
        function test_splitKeyBlocked() {
            var key = splitKey({"toolsBlocked": true})
            var layout = key.layout
            hold(key, layout.longPressDelay + 100)
            compare(layout.toolsLatched, false, "no latch while blocked")
            compare(layout.emojiView, true, "a tap")
            layout.toolsBlocked = false
            hold(key, layout.longPressDelay + 100)
            compare(layout.toolsLatched, true, "free again: the line")
        }

        // ParrotfishKeyboard.qml is never made here: its smart bar glue,
        // checked by its text (tst_strip makes it).
        function test_layoutHasNoToolRow() {
            var x = new XMLHttpRequest()
            x.open("GET", Qt.resolvedUrl("com/jolla/layouts/parrotfish/ParrotfishKeyboard.qml"), false)
            x.send()
            var text = x.responseText
            var numbers = text.search(/id: numberRow\s/)   // not numberRowConfig
            verify(numbers > 0, "the layout's text")
            compare(text.indexOf("import \"tools\""), -1, "no tool row files")
            compare(text.indexOf("ToolHeader"), -1, "no tool header")
            compare(text.indexOf("tool-row"), -1, "the tool-row setting is never read")
            compare(text.indexOf("toolRow"), -1, "nor its height")
            verify(text.indexOf("useTopItem: !splitActive\n") >= 0, "Jolla's bar loader on unless split")
            verify(text.indexOf("barBottom: splitActive ? 0 : Theme.itemSizeSmall") >= 0, "where the bar ends")
            var strip = text.indexOf("TranslateStrip {")
            verify(strip > 0 && strip < numbers, "the strip above the rows")
            var items = text.match(/\n    (?!ConfigurationValue|Connections|Timer)[A-Z][A-Za-z]* \{/)
            verify(items !== null && items[0] === "\n    TranslateStrip {", "the strip first of the layout's own children")
            verify(/KeySettings\.keyHeight\([^;]*_keyRows, strip\)/.test(text), "_scaleKeyHeight passes the strip only")
            verify(text.indexOf("KeySettings.stripCap") < 0, "the strip counted by KeySettings.keyHeight")
            // The smart bar's state, one source.
            var api = ["property var toolsLine: Tools.line(", "property bool toolsLatched",
                       "property bool toolsDismissed", "property double lastCharacterPress",
                       "property string openTool: Tools.openTool(", "property bool toolsLeft: _keysLeft",
                       "function runTool(tool, held)"]
            for (var a = 0; a < api.length; ++a)
                verify(text.indexOf(api[a]) >= 0, api[a])
            verify(/"translate": [^\n]*Translator\.available/.test(text), "translate only with a pack")
            verify(/toolsLine\.indexOf\("translate"\) >= 0/.test(text), "runTool opens the strip from the line")
            verify(/lastCharacterPress = Clock\.now\(\)/.test(text), "stamped with the bar's clock")
            verify(/Tools\.latchAfterKey\(/.test(text), "the next character key returns to Typing")
            verify(/if \(closed\.indexOf\("translate"\) >= 0[^)]*\)\s*translateSession\.end\(\)/.test(text),
                   "the strip closed by the panels")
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
        function test_clipboardAges() {
            ClipboardHistory.add("old", Clock.now() - 12 * 60000)
            showClipboard(["new"])
            compare(textKeys(clipboard)[0].age, "0 min")
            compare(textKeys(clipboard)[1].age, "12 min")
        }
    }
}
