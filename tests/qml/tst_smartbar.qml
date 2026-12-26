// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
import QtQuick 2.15
import QtTest 1.2
import com.meego.maliitquick 1.0
import com.jolla.keyboard 1.0
import Nemo.Configuration 1.0
import Parrotfish.Keyboard 1.0
import "com/jolla/layouts/parrotfish"

// The smart bar's state in the real layout (ParrotfishKeyboard.qml),
// jolla-keyboard's types replaced by the stand-ins in stubs-jolla/.
// run-panels.sh puts a speech model, so that voice is one of the tools.
Item {
    id: root
    width: 1080; height: 2000

    // The smart bar on the real layout.
    Component {
        id: barComponent
        ToolsBar { y: 1800; width: 1080; height: 140; predicts: true }
    }
    // Split landscape's middle column on it, as the plain handler's.
    Component {
        id: columnComponent
        MiddleColumn { width: 150; height: 1000; predicts: false }
    }
    // Keys as Jolla's touch area gives them in lastPressedKey.
    Item { id: characterKey; property int keyType: KeyType.CharacterKey }
    Item { id: shiftKey; property int keyType: KeyType.ShiftKey }

    QtObject {
        id: geometry
        property real keyHeightPortrait: 150
        property real keyHeightLandscape: 130
        property real keyRadius: 8
        property real accentPopperCellWidth: 80
        property real accentPopperMargin: 8
        property real popperFontSize: 40
        property real popperHeight: 120
        property real popperMargin: 8
        property real popperRadius: 8
    }

    // A handler with the empty-field fact, false while something was sent
    // and not reported (`unreported`), and one that tells nothing.
    QtObject {
        id: barHandler
        property string preedit: ""
        property bool unreported: false
        readonly property bool fieldEmpty: MInputMethodQuick.surroundingTextValid
                                           && MInputMethodQuick.surroundingText === ""
                                           && preedit === "" && !unreported
        property int voices: 0
        function startVoice() { ++voices }
    }
    QtObject { id: otherHandler }

    QtObject {
        id: canvas
        property var layoutModel: ({ "inputHandlers": { "PARROTFISH": barHandler } })
    }

    Item {
        id: keyboard
        width: parent.width; height: parent.height
        property Item layout: parrotfish
        property var inputHandler: barHandler
        property var pasteInputHandler: null
        property string mode: "common"
        property int shiftState: ShiftState.NoShift
        property bool autocaps: false
        property real dragThreshold: 50
        property bool interactive: true
        property bool moving: false
        property bool hasHorizontalPadding: false
        property bool dragging: false
        property string deadKeyAccent: ""
        property Item lastInitialKey
        property Item lastPressedKey
        property bool layoutChangeAllowed: true
        property bool allowLayoutChanges: false
        property bool languageSelectionPopupVisible: false
        property color popperBackgroundColor: "black"
        function cancelTouchPoint(id) {}
        function keyAt(x, y) { return null }
        function triggerKey(key) {}
        function applyAutocaps() {}
        function updateInputHandler() {}

        Item {
            id: touchArea
            anchors.fill: parent
            property int maximumTouchPoints: 10
            property bool mouseEnabled: true
            signal pressed(var touchPoints)
            signal updated(var touchPoints)
            signal released(var touchPoints)
            signal canceled(var touchPoints)
        }

        ParrotfishKeyboard { id: parrotfish; width: 1080 }
    }

    function find(item, name) {
        if (item.objectName === name)
            return item
        for (var i = 0; i < item.children.length; ++i) {
            var found = find(item.children[i], name)
            if (found)
                return found
        }
        return null
    }

    TestCase {
        name: "SmartBar"
        when: windowShown

        function init() {
            Dconf.values = { "/apps/parrotfish-keyboard/languages": "en" }
            MInputMethodQuick.active = true
            MInputMethodQuick.hiddenText = false
            MInputMethodQuick.extensions = ({})
            // Another field: the layout forgets a password field seen before.
            MInputMethodQuick.focusTargetChanged(true)
            MInputMethodQuick.contentType = Maliit.FreeTextContentType
            MInputMethodQuick.surroundingText = ""
            MInputMethodQuick.cursorPosition = 0
            MInputMethodQuick.anchorPosition = -1
            MInputMethodQuick.surroundingTextValid = false
            barHandler.preedit = ""
            barHandler.unreported = false
            barHandler.voices = 0
            keyboard.inputHandler = barHandler
            keyboard.lastPressedKey = null
            parrotfish.emojiView = false
            parrotfish.editView = false
            parrotfish.toolsLatched = false
            parrotfish.toolsDismissed = false
            parrotfish.lastCharacterPress = 0
        }

        // What the smart bar reads of the layout.
        function test_layoutSmartBarState() {
            compare(parrotfish.toolsLine, ["emoji", "edit", "voice"], "the available tools of the default order")
            compare(parrotfish.openTool, "")
            parrotfish.emojiView = true
            compare(parrotfish.openTool, "emoji")
            parrotfish.emojiView = false
            compare(parrotfish.toolsLeft, parrotfish._keysLeft, "the added keys' side")
            compare(parrotfish.toolsBlocked, false)
            verify(parrotfish.longPressDelay > 0)
            MInputMethodQuick.hiddenText = true
            keyboard.inputHandler = otherHandler   // the plain one serves them: no voice
            compare(parrotfish.toolsLine, ["edit"], "a password field: edit only")
            MInputMethodQuick.hiddenText = false
        }

        function smartBar(props) {
            var bar = createTemporaryObject(barComponent, root, props || {})
            bar.layout = parrotfish
            tryCompare(bar, "typingOpacity", bar.mode === "typing" ? 1 : 0)
            return bar
        }

        // The next character key returns the latched line to Typing; Shift
        // doesn't. The press is stamped with the bar's clock.
        function test_nextCharacterReturns() {
            var bar = smartBar()
            compare(bar.mode, "typing")
            mouseClick(find(bar, "endSlot"))
            compare(parrotfish.toolsLatched, true, "the toggle latches")
            compare(bar.mode, "tools")
            keyboard.lastPressedKey = shiftKey
            keyboard.lastPressedKey = null
            compare(parrotfish.toolsLatched, true, "Shift keeps the line")
            compare(parrotfish.lastCharacterPress, 0, "not stamped by Shift")
            keyboard.lastPressedKey = characterKey
            keyboard.lastPressedKey = null
            compare(parrotfish.toolsLatched, false, "a character key returns")
            compare(bar.mode, "typing")
            verify(Math.abs(parrotfish.lastCharacterPress - Clock.now()) < 1000, "stamped: "
                   + parrotfish.lastCharacterPress)
            Clock.advance(-60000)   // the bar's clock, not Date.now()
            keyboard.lastPressedKey = characterKey
            keyboard.lastPressedKey = null
            verify(Math.abs(parrotfish.lastCharacterPress - Clock.now()) < 1000, "Clock.now()")
            Clock.advance(60000)
        }

        // Not while another layout is shown.
        function test_nextCharacterOnlyInUse() {
            parrotfish.toolsLatched = true
            keyboard.layout = null
            keyboard.lastPressedKey = characterKey
            keyboard.lastPressedKey = null
            keyboard.layout = parrotfish
            compare(parrotfish.lastCharacterPress, 0)
        }

        // The automatic line (an empty field) dismissed by its
        // end control; the toggle opens it again, the keyboard control
        // returns to Typing.
        function test_dismissedAutoLine() {
            var bar = smartBar({"emptyField": true})
            compare(bar.mode, "tools", "the automatic line")
            mouseClick(find(bar, "endSlot"))
            compare(parrotfish.toolsDismissed, true)
            compare(bar.mode, "typing")
            mouseClick(find(bar, "endSlot"))
            compare(bar.mode, "tools", "the toggle opens it again")
            mouseClick(find(bar, "endSlot"))
            compare(bar.mode, "typing", "the keyboard control returns to Typing")
            compare(parrotfish.toolsLatched, false)
        }

        function test_dismissedClearedByFieldChange() {
            var bar = smartBar({"emptyField": true})
            mouseClick(find(bar, "endSlot"))
            compare(bar.mode, "typing")
            MInputMethodQuick.focusTargetChanged(true)
            compare(parrotfish.toolsDismissed, false, "another field")
            compare(bar.mode, "tools")
        }

        function test_dismissedClearedByEmptyingTheField() {
            MInputMethodQuick.surroundingTextValid = true
            var bar = smartBar({"emptyField": true})
            mouseClick(find(bar, "endSlot"))
            MInputMethodQuick.surroundingText = "a"
            bar.emptyField = false
            compare(parrotfish.toolsDismissed, true, "not on every key")
            MInputMethodQuick.surroundingText = "ab"
            compare(parrotfish.toolsDismissed, true)
            MInputMethodQuick.surroundingText = ""
            bar.emptyField = true
            compare(parrotfish.toolsDismissed, false, "the field emptied")
            compare(bar.mode, "tools")
            // A field that doesn't report its text is not known to be empty.
            MInputMethodQuick.surroundingText = "a"
            parrotfish.toolsDismissed = true
            MInputMethodQuick.surroundingTextValid = false
            MInputMethodQuick.surroundingText = ""
            compare(parrotfish.toolsDismissed, true, "no text reported")
            MInputMethodQuick.surroundingTextValid = true
            compare(parrotfish.toolsDismissed, false, "reported empty")
        }

        // The layout has no empty-field check of its own: a word
        // sent and not reported yet keeps the dismissal.
        function test_dismissedKeptUntilTheReport() {
            MInputMethodQuick.surroundingTextValid = true
            parrotfish.toolsDismissed = true
            barHandler.preedit = "a"
            barHandler.unreported = true
            barHandler.preedit = ""
            compare(MInputMethodQuick.surroundingText, "")
            compare(parrotfish.toolsDismissed, true, "a word sent: not empty")
            barHandler.unreported = false
            compare(parrotfish.toolsDismissed, false, "reported empty")
            // A handler that tells nothing (another layout's).
            parrotfish.toolsDismissed = true
            keyboard.inputHandler = otherHandler
            compare(parrotfish.toolsDismissed, true)
        }

        // Another layout: the latch and the dismissal go.
        function test_dismissedClearedWhenLayoutLeaves() {
            parrotfish.toolsDismissed = true
            parrotfish.toolsLatched = true
            keyboard.layout = null
            keyboard.layout = parrotfish
            compare(parrotfish.toolsDismissed, false)
            compare(parrotfish.toolsLatched, false)
        }

        function test_dismissedAndLatchClearedOnHide() {
            var bar = smartBar({"emptyField": true})
            mouseClick(find(bar, "endSlot"))
            parrotfish.toolsLatched = true
            MInputMethodQuick.active = false
            compare(parrotfish.toolsDismissed, false, "the keyboard hidden")
            compare(parrotfish.toolsLatched, false)
            MInputMethodQuick.active = true
            parrotfish.toolsLatched = true
            MInputMethodQuick.focusTargetChanged(true)
            compare(parrotfish.toolsLatched, false, "another field")
        }

        function emojiKeyIn(item) {
            for (var i = 0; i < item.children.length; ++i) {
                var c = item.children[i]
                if (c.offer !== undefined && c.active !== undefined && c.layout === parrotfish)
                    return c
                var found = emojiKeyIn(c)
                if (found)
                    return found
            }
            return null
        }

        // Split landscape's e-mail and address fields have no emoji key: the
        // layout says so, and the column has the toggle, once the automatic
        // line is dismissed and while the app's suggestions show.
        function test_splitToolsWithoutEmojiKey() {
            parrotfish.toolsLatched = false
            parrotfish.toolsDismissed = false
            parrotfish.portraitMode = false
            parrotfish.splitActive = true
            var column = createTemporaryObject(columnComponent, root, { "layout": parrotfish })
            try {
                var tools = find(column, "toolsColumn"), end = find(column, "endSlot")
                var kinds = [Maliit.EmailContentType, Maliit.UrlContentType]
                for (var i = 0; i < kinds.length; ++i) {
                    MInputMethodQuick.contentType = kinds[i]
                    var key = emojiKeyIn(parrotfish)
                    verify(key !== null, "split's emoji key")
                    compare(key.active, false, i + ": none in such a field")
                    compare(parrotfish.splitEmojiKey, false, i + ": the layout says so")
                    verify(parrotfish.toolsLine.length > 1, "tools: " + parrotfish.toolsLine)
                    compare(tools.mode, "tools", i + ": the automatic line")
                    mouseClick(end)
                    compare(parrotfish.toolsDismissed, true)
                    compare(tools.mode, "typing", i + ": dismissed")
                    verify(end.visible, i + ": the toggle")
                    mouseClick(end)
                    compare(tools.mode, "tools", i + ": opened again")
                    mouseClick(end)
                    compare(tools.mode, "typing", i + ": and closed")
                    parrotfish.toolsDismissed = false
                    column.appSuggestions = true
                    compare(tools.mode, "typing", i + ": the app's suggestions")
                    verify(end.visible)
                    mouseClick(end)
                    compare(tools.mode, "tools", i + ": over them")
                    parrotfish.toolsLatched = false
                    column.appSuggestions = false
                }
                // Free text: the emoji key is there, no toggle.
                MInputMethodQuick.contentType = Maliit.FreeTextContentType
                compare(emojiKeyIn(parrotfish).active, true)
                compare(parrotfish.splitEmojiKey, true)
                parrotfish.toolsDismissed = true
                compare(tools.mode, "typing")
                verify(!end.visible, "free text: the emoji key does it")
                // A password field: edit alone, no toggle.
                MInputMethodQuick.hiddenText = true
                keyboard.inputHandler = otherHandler
                compare(parrotfish.splitEmojiKey, false)
                compare(parrotfish.toolsLine.length, 1, "tools: " + parrotfish.toolsLine)
                verify(!end.visible, "a password field")
            } finally {
                MInputMethodQuick.hiddenText = false
                MInputMethodQuick.focusTargetChanged(true)   // forget the password field
                MInputMethodQuick.contentType = Maliit.FreeTextContentType
                parrotfish.toolsLatched = false
                parrotfish.toolsDismissed = false
                parrotfish.splitActive = false
                parrotfish.portraitMode = true
            }
        }

        // A tool runs in the layout: its panel opens and closes, another's
        // closes first, voice goes to the handler.
        function test_runTool() {
            parrotfish.runTool("emoji")
            compare(parrotfish.emojiView, true)
            parrotfish.runTool("edit")
            compare(parrotfish.editView, true)
            compare(parrotfish.emojiView, false, "one panel at a time")
            compare(parrotfish.openTool, "edit")
            parrotfish.runTool("edit")
            compare(parrotfish.editView, false)
            compare(parrotfish.openTool, "")
            parrotfish.runTool("voice")
            compare(barHandler.voices, 1)
        }

        // The tools setting orders the line and leaves tools out of it.
        function test_toolsSetting() {
            Dconf.values = { "/apps/parrotfish-keyboard/languages": "en",
                             "/apps/parrotfish-keyboard/tools": "voice emoji" }
            compare(parrotfish.toolsLine, ["voice", "emoji"])
            Dconf.values = { "/apps/parrotfish-keyboard/languages": "en",
                             "/apps/parrotfish-keyboard/edit-panel": false }
            compare(parrotfish.toolsLine, ["emoji", "voice"], "the editing keys switched off")
            keyboard.inputHandler = otherHandler
            compare(parrotfish.toolsLine, ["emoji"], "a handler without voice")
        }
    }
}
