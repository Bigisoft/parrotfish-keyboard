// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later

import QtQuick 2.15
import QtTest 1.2
import Sailfish.Silica 1.0
import Parrotfish.Keyboard 1.0
import com.jolla.keyboard 1.0
import com.meego.maliitquick 1.0
import "com/jolla"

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

    Component { id: spyComponent; SignalSpy {} }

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

    TestCase {
        name: "Panels"
        when: windowShown

        function init() {
            keyboard.lastPressedKey = null
            keyboard.lastInitialKey = null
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
            verify(text.indexOf("_rowsShown: !emojiView && !voiceView && !editView") >= 0,
                   "the rows hide")
            verify(/if \(opened !== "edit"\)\s*editView = false/.test(text), "closed by the others")
            verify(/onEmojiViewChanged: \{\s*if \(emojiView\) \{[^}]*_closePanelsFor\("emoji"\)/.test(text), "by the emoji panel")
            verify(/onVoiceViewChanged: if \(voiceView\) _closePanelsFor\("voice"\)/.test(text), "by voice input")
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
            verify(text.indexOf("editAllowed: editPanelOn && !toolsBlocked") >= 0, "with the switch, not while blocked")
            verify(text.indexOf("key: \"/apps/parrotfish-keyboard/edit-panel\"") >= 0, "the switch")
        }
    }
}
