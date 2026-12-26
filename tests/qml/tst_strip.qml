// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
import QtQuick 2.15
import QtTest 1.2
import com.meego.maliitquick 1.0
import com.jolla.keyboard 1.0
import Nemo.Configuration 1.0
import Sailfish.Silica 1.0
import Parrotfish.Keyboard 1.0
import "jk/layouts/parrotfish"

// The translation strip (layouts/parrotfish/translate) in the real layout
// (ParrotfishKeyboard.qml), jolla-keyboard's types replaced by the
// stand-ins in stubs-jolla/. Controls are tapped through a stand-in for
// Jolla's touch area, as VoicePanel hears them.
Item {
    id: root
    width: 2520; height: 2000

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

    // A handler that can type into the strip, and one that can't (pinyin).
    QtObject {
        id: translatingHandler
        property string typingLanguage: ""
        // The field typed into, as ParrotfishHandler's: the strip's while it
        // is open (the layout's empty-field check goes through it).
        readonly property QtObject field: root.session && root.session.open ? root.session.field : MInputMethodQuick
        // The word being typed, shown in the strip as ParrotfishHandler
        // shows it; a cursor slide puts it in as typed (its hooks counted).
        property string preedit: ""
        // The handler's empty-field fact, false while something was sent
        // and not reported (`unreported`).
        property bool unreported: false
        readonly property bool fieldEmpty: field.surroundingTextValid && field.surroundingText === ""
                                           && preedit === "" && !unreported
        property int slideBegins: 0
        property int slideEnds: 0
        function translateBegin() {}
        function translateFlush() {}
        function translateEnd() { preedit = "" }
        function typeWord(letters) {
            preedit += letters
            root.session.field.sendPreedit(preedit)
        }
        function cursorSlideBegin() {
            ++slideBegins
            if (preedit !== "") {
                var word = preedit
                preedit = ""
                root.session.field.sendCommit(word)
            }
        }
        function cursorSlideEnd() { ++slideEnds }
    }
    QtObject { id: otherHandler }

    QtObject {
        id: canvas
        property var layoutModel: ({ "inputHandlers": { "PARROTFISH": translatingHandler } })
    }

    Item {
        id: keyboard
        width: parent.width; height: parent.height
        property Item layout: parrotfish
        property var inputHandler: null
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

    readonly property QtObject session: parrotfish.translateSession

    function find(item, name) {
        if (!item)
            return null
        if (item.objectName === name)
            return item
        var children = item.children
        for (var i = 0; i < children.length; ++i) {
            var found = find(children[i], name)
            if (found)
                return found
        }
        return null
    }
    function strip() { return find(parrotfish, "translateStrip") }
    function grid() { return find(parrotfish, "languageGrid") }
    // The smart bar on the real layout, beside it (clicks reach it).
    Component {
        id: barComponent
        ToolsBar { x: 1200; y: 1800; width: 1080; height: 140; predicts: true }
    }
    // Keys as Jolla's touch area gives them in lastPressedKey.
    Item { id: characterKey; property int keyType: KeyType.CharacterKey }
    Item { id: shiftKey; property int keyType: KeyType.ShiftKey }
    function firstKeyRow() {
        var rows = parrotfish.children
        for (var i = 0; i < rows.length; ++i)
            if (rows[i].followRowHeight === true)
                return rows[i]
        return null
    }

    TestCase {
        name: "Strip"
        when: windowShown

        function initTestCase() {
            Dconf.values = { "/apps/parrotfish-keyboard/languages": "en" }
        }

        function init() {
            session.drop()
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
            MInputMethodQuick.committedText = ""
            MInputMethodQuick.preedit = ""
            MInputMethodQuick.preedits = []
            MInputMethodQuick.insertsCommits = false
            canvas.layoutModel = { "inputHandlers": { "PARROTFISH": translatingHandler } }
            translatingHandler.preedit = ""
            translatingHandler.unreported = false
            translatingHandler.slideBegins = 0
            translatingHandler.slideEnds = 0
            keyboard.interactive = true
            parrotfish.portraitMode = true
            parrotfish.width = 1080
            parrotfish.emojiView = false
            parrotfish.editView = false
            parrotfish.clipboardView = false
            parrotfish.toolsLatched = false
            parrotfish.toolsDismissed = false
            parrotfish.lastCharacterPress = 0
            keyboard.inputHandler = null
            keyboard.lastPressedKey = null
            Clipboard.text = ""
            Dconf.values = { "/apps/parrotfish-keyboard/languages": "en",
                             "/apps/parrotfish-keyboard/translate-from": "de",
                             "/apps/parrotfish-keyboard/translate-to": "en" }
        }

        function landscape() {
            parrotfish.portraitMode = false
            parrotfish.width = 2520
        }
        function portrait() {
            parrotfish.portraitMode = true
            parrotfish.width = 1080
        }

        function openStrip() {
            Translator.refresh()   // a test before may have made the helper crash
            verify(session.begin(translatingHandler), "the strip opens")
            wait(50)   // the column is laid out
        }

        function touch(item) {
            verify(item, "the control is there")
            verify(item.visible, item.objectName + " is shown")
            var p = item.mapToItem(touchArea, item.width / 2, item.height / 2)
            var points = [{ "pointId": 1, "x": p.x, "y": p.y }]
            touchArea.pressed(points)
            touchArea.released(points)
            wait(50)
        }
        function tapControl(name) { touch(find(strip(), name)) }
        function tapLanguage(code) { touch(find(grid(), "lang_" + code)) }

        function waitResult(text) {
            tryCompare(Translator, "result", text, 3000)
        }

        // First of the layout's own children, under Jolla's bar.
        function test_stripFirstChild() {
            openStrip()
            verify(strip().visible)
            compare(parrotfish.children[0], strip(), "above the number row")
            verify(strip().y < firstKeyRow().y)
            compare(strip().y, 0)
            verify(parrotfish.useTopItem, "Jolla's bar above it")
            compare(parrotfish.barBottom, Theme.itemSizeSmall)
        }

        function test_stripClosedTakesNoRoom() {
            verify(!strip().visible)
        }

        // Where a part of the strip is, in the strip.
        function rect(name) {
            var item = find(strip(), name)
            verify(item, name + " is there")
            var p = item.mapToItem(strip(), 0, 0)
            return { "left": p.x, "right": p.x + item.width, "top": p.y, "bottom": p.y + item.height }
        }
        function shownParts() {
            return ["from", "swap", "to", "copy", "cut", "paste", "selectAll", "close", "source", "ok",
                    "translation", "message"].filter(shown)
        }
        // The parts shown are inside the strip, each in one row, none over
        // another.
        function verifyApart() {
            var parts = shownParts()
            var row = Theme.itemSizeExtraSmall
            for (var i = 0; i < parts.length; ++i) {
                var a = rect(parts[i])
                verify(a.left >= 0 && a.right <= strip().width + 0.5 && a.right > a.left, parts[i] + " across")
                verify(a.top >= 0 && a.bottom <= strip().height, parts[i] + " down")
                compare(a.top % row, 0, parts[i] + " starts a row")
                compare(a.bottom - a.top, row, parts[i] + " is one row high")
                for (var j = 0; j < i; ++j) {
                    var b = rect(parts[j])
                    verify(a.left >= b.right - 0.5 || b.left >= a.right - 0.5 || a.top >= b.bottom || b.top >= a.bottom,
                           parts[i] + " over " + parts[j])
                }
            }
        }
        function rowOf(name) { return Math.round(rect(name).top / Theme.itemSizeExtraSmall) + 1 }
        // A tap at a point of the strip, whatever is there.
        function tapStrip(x, y) {
            var p = strip().mapToItem(touchArea, x, y)
            pressAt(p)
            releaseAt(p)
            wait(50)
        }
        // The Label under `item` that shows `text`.
        function labelOf(item, text) {
            if (item.truncated !== undefined && item.text === text)
                return item
            for (var i = 0; i < item.children.length; ++i) {
                var found = labelOf(item.children[i], text)
                if (found)
                    return found
            }
            return null
        }
        readonly property real row: Theme.itemSizeExtraSmall

        function test_stripPortraitTwoRows() {
            openStrip()
            compare(strip().height, parrotfish.stripHeight)
            compare(parrotfish.stripHeight, 2 * Theme.itemSizeExtraSmall)
            compare(strip().width, 1080)
            verify(strip().landscapeForm === false)
            compare(parrotfish.keyHeight, Math.round(150 * 0.85), "portrait: no cap")
        }

        function test_stripLandscapeOneRow() {
            landscape()
            openStrip()
            verify(strip().landscapeForm)
            compare(strip().height, Theme.itemSizeExtraSmall)
        }

        function test_stripLandscapeHeightCap() {
            landscape()
            compare(parrotfish.keyHeight, 130)
            openStrip()
            verify(parrotfish.keyHeight < 130, "lower keys: " + parrotfish.keyHeight)
            tryVerify(function() {
                return parrotfish.height + Theme.itemSizeSmall <= Math.ceil(0.75 * Screen.width) + 1 }, 1000,
                "keyboard " + parrotfish.height)
            session.end()
            compare(parrotfish.keyHeight, 130, "closed: as before")
        }

        function test_stripOpenThroughRotation() {
            openStrip()
            landscape()
            var cap = Math.floor((0.75 * Screen.width - Theme.itemSizeSmall - Theme.itemSizeExtraSmall) / 4.75)
            compare(parrotfish.keyHeight, Math.max(cap, Math.round(130 * 0.8)))
            parrotfish.portraitMode = true
            compare(parrotfish.keyHeight, Math.round(150 * 0.85))
        }

        // The strip, the only row besides the bar, is counted by KeySettings.keyHeight.
        function test_stripCountedByKeyHeight() {
            landscape()
            openStrip()
            compare(parrotfish.keyHeight,
                    KeySettings.keyHeight(130, 100, false, 1080, Theme.itemSizeSmall, parrotfish._keyRows,
                                          Theme.itemSizeExtraSmall))
        }

        // The translate tool in the line (the tools setting unset: every
        // tool) opens and closes the strip through runTool; lit meanwhile.
        function test_translateToolOpensStrip() {
            keyboard.inputHandler = translatingHandler
            verify(parrotfish.toolsLine.indexOf("translate") >= 0, "in the line: " + parrotfish.toolsLine)
            parrotfish.runTool("translate")
            verify(session.open, "the tool opens the strip")
            compare(parrotfish.openTool, "translate", "lit")
            parrotfish.runTool("translate")
            verify(!session.open, "and closes it")
            compare(parrotfish.openTool, "")
            Dconf.values = { "/apps/parrotfish-keyboard/languages": "en",
                             "/apps/parrotfish-keyboard/tools": "emoji edit" }
            compare(parrotfish.toolsLine.indexOf("translate"), -1, "not in a set tools value: hidden")
            parrotfish.runTool("translate")
            verify(!session.open, "not opened from outside the line")
        }

        // What the smart bar reads of the layout.
        function test_layoutSmartBarState() {
            compare(parrotfish.toolsLine, ["emoji", "edit"], "the available tools of the default order")
            compare(parrotfish.openTool, "")
            parrotfish.emojiView = true
            compare(parrotfish.openTool, "emoji")
            parrotfish.emojiView = false
            compare(parrotfish.toolsLeft, parrotfish._keysLeft, "the added keys' side")
            compare(parrotfish.toolsBlocked, false)
            verify(parrotfish.longPressDelay > 0)
            MInputMethodQuick.hiddenText = true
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

        // Ruling S4: the automatic line (an empty field) dismissed by its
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
            keyboard.inputHandler = translatingHandler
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

        // Ruling S7: the layout has no empty-field check of its own: a word
        // sent and not reported yet keeps the dismissal.
        function test_dismissedKeptUntilTheReport() {
            keyboard.inputHandler = translatingHandler
            MInputMethodQuick.surroundingTextValid = true
            parrotfish.toolsDismissed = true
            translatingHandler.preedit = "a"
            translatingHandler.unreported = true
            translatingHandler.preedit = ""
            compare(MInputMethodQuick.surroundingText, "")
            compare(parrotfish.toolsDismissed, true, "a word sent: not empty")
            translatingHandler.unreported = false
            compare(parrotfish.toolsDismissed, false, "reported empty")
            // A handler that tells nothing (another layout's).
            parrotfish.toolsDismissed = true
            keyboard.inputHandler = otherHandler
            compare(parrotfish.toolsDismissed, true)
        }

        // Ruling S8: the clipboard and editing panels close the strip and
        // drop its text: neither is in the line while it is open.
        function test_stripLeavesOutClipboardAndEdit() {
            Dconf.values = { "/apps/parrotfish-keyboard/clipboard-history": true,
                             "/apps/parrotfish-keyboard/translate-from": "de",
                             "/apps/parrotfish-keyboard/translate-to": "en" }
            keyboard.inputHandler = translatingHandler
            compare(parrotfish.toolsLine, ["emoji", "clipboard", "edit", "translate"], "before")
            openStrip()
            compare(parrotfish.toolsLine, ["emoji", "translate"], "while the strip is open")
            session.end()
            compare(parrotfish.toolsLine, ["emoji", "clipboard", "edit", "translate"], "after")
        }

        // The empty-field check follows the handler's field (the seam): the
        // strip's while it is open, whatever the app's field holds. Opening
        // and closing the strip clear the dismissal too; typing doesn't.
        function test_dismissedFollowsTheStripField() {
            keyboard.inputHandler = translatingHandler
            MInputMethodQuick.surroundingTextValid = true
            MInputMethodQuick.surroundingText = "hello"
            MInputMethodQuick.cursorPosition = 5
            parrotfish.toolsDismissed = true
            openStrip()
            compare(parrotfish.toolsDismissed, false, "the strip opened")
            parrotfish.toolsDismissed = true
            session.field.sendCommit("a")
            compare(parrotfish.toolsDismissed, true, "not on every key")
            session.field.sendCommit("b")
            compare(parrotfish.toolsDismissed, true)
            session.field.clear()
            compare(MInputMethodQuick.surroundingText, "hello", "the app's field untouched")
            compare(parrotfish.toolsDismissed, false, "the strip's field emptied")
            parrotfish.toolsDismissed = true
            session.end()
            compare(parrotfish.toolsDismissed, false, "the strip closed")
            parrotfish.toolsDismissed = true
            MInputMethodQuick.surroundingText = "hello!"
            compare(parrotfish.toolsDismissed, true, "back on the app's field: not on every key")
        }

        // Ruling S5: while the strip is open the automatic line never shows;
        // the toggle still opens the line.
        function test_stripOpenNoAutoLine() {
            keyboard.inputHandler = translatingHandler
            var bar = smartBar({"emptyField": true})
            compare(bar.mode, "tools", "an empty field")
            openStrip()
            compare(bar.mode, "typing", "the strip open: suggestions")
            bar.predicts = false
            compare(bar.mode, "typing", "also for a handler that never predicts")
            mouseClick(find(bar, "endSlot"))
            compare(bar.mode, "tools", "the toggle")
            parrotfish.toolsLatched = false
            session.end()
            compare(bar.mode, "tools", "closed: the automatic line again")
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

        function test_stripClosesEditPanel() {
            keyboard.inputHandler = translatingHandler
            parrotfish.editView = true
            verify(parrotfish.editView)
            openStrip()
            verify(!parrotfish.editView, "one panel at a time")
            verify(firstKeyRow().visible)
            parrotfish.runTool("translate")
            Dconf.values = { "/apps/parrotfish-keyboard/clipboard-history": true,
                             "/apps/parrotfish-keyboard/translate-from": "de",
                             "/apps/parrotfish-keyboard/translate-to": "en" }
            parrotfish.clipboardView = true
            verify(parrotfish.clipboardView)
            openStrip()
            verify(!parrotfish.clipboardView, "the clipboard history too")
        }

        function test_editPanelClosesStrip() {
            keyboard.inputHandler = translatingHandler
            openStrip()
            tapControl("from")
            parrotfish.editView = true
            verify(parrotfish.editView)
            verify(!session.open, "one panel at a time")
            verify(!parrotfish.pickerOpen)
            parrotfish.editView = false
            Dconf.values = { "/apps/parrotfish-keyboard/clipboard-history": true,
                             "/apps/parrotfish-keyboard/translate-from": "de",
                             "/apps/parrotfish-keyboard/translate-to": "en" }
            openStrip()
            parrotfish.clipboardView = true
            verify(!session.open, "the clipboard history too")
        }

        // The edit and clipboard buttons hide while the strip is open.
        function test_stripHidesEditAndClipboardButtons() {
            Dconf.values = { "/apps/parrotfish-keyboard/clipboard-history": true,
                             "/apps/parrotfish-keyboard/translate-from": "de",
                             "/apps/parrotfish-keyboard/translate-to": "en" }
            var edit = Qt.createQmlObject('import QtQuick 2.15; import Parrotfish.Keyboard 1.0;'
                                          + ' EditBarButton { height: 100 }', root)
            var clip = Qt.createQmlObject('import QtQuick 2.15; import Parrotfish.Keyboard 1.0;'
                                          + ' ClipboardBarButton { height: 100 }', root)
            edit.layout = parrotfish
            clip.layout = parrotfish
            verify(edit.visible && clip.visible, "before")
            openStrip()
            verify(!edit.visible && !clip.visible, "while the strip is open")
            session.end()
            verify(edit.visible && clip.visible, "after")
            edit.destroy()
            clip.destroy()
        }

        function test_names() {
            openStrip()
            compare(find(strip(), "from").label, "DE")
            compare(find(strip(), "to").label, "EN")
            landscape()
            tryCompare(find(strip(), "from"), "label", "DE")
            compare(find(strip(), "to").label, "EN")
        }

        function test_sourceAndTranslationShown() {
            openStrip()
            session.field.sendCommit("Hallo ")
            waitResult("en:Hallo ")
            compare(find(strip(), "sourceText").text, "Hallo ")
            compare(find(strip(), "translation").text, "en:Hallo ")
        }

        function test_pickerReplacesRows() {
            openStrip()
            tapControl("from")
            verify(parrotfish.pickerOpen)
            verify(!firstKeyRow().visible)
            verify(grid().visible)
            tapLanguage("es")
            compare(Translator.from, "es")
            compare(String(session._fromConfig.value), "es", "remembered")
            verify(!parrotfish.pickerOpen)
            verify(firstKeyRow().visible)
        }

        function test_pickerListsInstalledPlusEnglish() {
            openStrip()
            tapControl("to")
            // By their own names (Deutsch, Eesti, English, Español,
            // Nederlands), not by code.
            compare(grid().codes, ["de", "et", "en", "es", "nl"])
            tapControl("to")
            verify(!parrotfish.pickerOpen, "the same control closes it")
        }

        function test_pickerShowsEnglishNames() {
            openStrip()
            tapControl("from")
            var spanish = find(grid(), "lang_es")
            compare(spanish.label, "Espa\u00f1ol")
            var english = find(spanish, "secondary")
            verify(english && english.visible)
            compare(english.text, "Spanish")
            verify(!find(find(grid(), "lang_en"), "secondary").visible, "not twice")
        }

        // A touch Jolla takes back leaves layout swiping on.
        function test_canceledTouchKeepsSwiping() {
            openStrip()
            var close = find(strip(), "close")
            var p = close.mapToItem(touchArea, close.width / 2, close.height / 2)
            var points = [{ "pointId": 1, "x": p.x, "y": p.y }]
            touchArea.pressed(points)
            verify(!keyboard.interactive)
            touchArea.canceled(points)
            verify(keyboard.interactive, "strip")
            verify(session.open)
            tapControl("from")
            keyboard.interactive = true
            var cell = find(grid(), "lang_es")
            p = cell.mapToItem(touchArea, cell.width / 2, cell.height / 2)
            points = [{ "pointId": 1, "x": p.x, "y": p.y }]
            touchArea.pressed(points)
            verify(!keyboard.interactive)
            touchArea.canceled(points)
            verify(keyboard.interactive, "picker")
        }

        function test_pickerTranslatesAgain() {
            openStrip()
            session.field.sendCommit("Hallo ")
            waitResult("en:Hallo ")
            tapControl("to")
            tapLanguage("es")
            waitResult("es:en:Hallo ")
        }

        function test_pickerTakingTheOtherSideSwaps() {
            openStrip()
            tapControl("to")
            tapLanguage("de")
            compare(Translator.from, "en")
            compare(Translator.to, "de")
        }

        function test_pickerClosesWithStrip() {
            openStrip()
            tapControl("from")
            tapControl("close")
            verify(!session.open)
            verify(!parrotfish.pickerOpen)
            verify(firstKeyRow().visible)
        }

        function test_emojiPanelKeepsStrip() {
            parrotfish.emojiView = true
            openStrip()
            verify(!parrotfish.emojiView, "opening the strip closes the panel")
            tapControl("from")
            parrotfish.emojiView = true
            verify(!parrotfish.pickerOpen)
            verify(session.open)
        }

        function test_swapControl() {
            openStrip()
            compare(Translator.from, "de")
            tapControl("swap")
            compare(Translator.from, "en")
            compare(Translator.to, "de")
        }

        function test_okControl() {
            MInputMethodQuick.surroundingTextValid = true
            MInputMethodQuick.anchorPosition = 0
            openStrip()
            session.field.sendCommit("Hallo ")
            waitResult("en:Hallo ")
            tapControl("ok")
            compare(MInputMethodQuick.committedText, "en:Hallo ")
            verify(session.open)
            compare(session.field.text, "")
        }

        function test_closeControlKeepsField() {
            MInputMethodQuick.surroundingTextValid = true
            MInputMethodQuick.anchorPosition = 0
            openStrip()
            session.field.sendCommit("Hallo ")
            waitResult("en:Hallo ")
            compare(MInputMethodQuick.preedit, "en:Hallo ")
            tapControl("close")
            verify(!session.open)
            compare(MInputMethodQuick.committedText, "en:Hallo ")
            compare(session.field.text, "")
        }

        function test_slidOffControlDoesNothing() {
            openStrip()
            var close = find(strip(), "close")
            var p = close.mapToItem(touchArea, close.width / 2, close.height / 2)
            touchArea.pressed([{ "pointId": 1, "x": p.x, "y": p.y }])
            touchArea.updated([{ "pointId": 1, "x": 10, "y": p.y }])
            touchArea.released([{ "pointId": 1, "x": 10, "y": p.y }])
            verify(session.open)
        }

        function test_messageStopped() {
            openStrip()
            session.field.sendCommit("!crash ")
            tryCompare(strip(), "message", "Translation stopped. Tap to try again", 3000)
        }

        // After 3 crashes the helper is given up for a while: the tap on the
        // message has to start it again.
        function test_messageTapTriesAgain() {
            openStrip()
            for (var i = 0; i < 3; ++i) {
                session.field.sendCommit("!crash ")
                tryCompare(Translator, "state", "failed", 3000)
            }
            session.field.clear()
            session.field.sendCommit("ok ")
            tryCompare(strip(), "message", "Translation stopped. Tap to try again", 3000)
            compare(Translator.result, "")
            tapControl("message")
            waitResult("en:ok ")
            compare(strip().message, "")
        }

        function test_messageDamaged() {
            openStrip()
            Translator.from = "nl"
            session.field.sendCommit("x ")
            tryCompare(strip(), "message", "Nederlands needs to be downloaded again", 3000)
        }

        function test_messageCap() {
            openStrip()
            session.field.sendCommit(Array(1002).join("x"))
            compare(strip().message, "That is as long as a translation can be")
        }

        // Editing in the strip (Task 15). Points on the source line: at
        // character `index` (just right of its left edge), `dy` from the
        // line's middle, in the touch area.
        function source() { return find(strip(), "source") }
        function sourcePoint(index, dy) {
            var s = source()
            var x = strip().sourceX(index) + 1
            verify(x > 0 && x < s.width, "character " + index + " shown: " + x)
            return s.mapToItem(touchArea, x, s.height / 2 + (dy || 0))
        }
        function centre(item) {
            verify(item && item.visible, (item ? item.objectName : "item") + " is shown")
            return item.mapToItem(touchArea, item.width / 2, item.height / 2)
        }
        function pressAt(p) { touchArea.pressed([{ "pointId": 1, "x": p.x, "y": p.y }]) }
        function moveTo(p) { touchArea.updated([{ "pointId": 1, "x": p.x, "y": p.y }]) }
        function releaseAt(p) { touchArea.released([{ "pointId": 1, "x": p.x, "y": p.y }]) }
        function tapSource(index) {
            var p = sourcePoint(index)
            pressAt(p)
            releaseAt(p)
            wait(20)
        }
        function longPress(p) {
            pressAt(p)
            wait(parrotfish.longPressDelay + 200)
            releaseAt(p)
            wait(20)
        }
        // Drags `item` (a handle) to character `index`, in steps.
        function dragTo(item, index) {
            var from = centre(item)
            var to = sourcePoint(index)
            to.y = from.y
            pressAt(from)
            for (var i = 1; i <= 8; ++i) {
                moveTo(Qt.point(from.x + (to.x - from.x) * i / 8, from.y))
                wait(10)
            }
            releaseAt(to)
            wait(20)
        }
        function shown(name) {
            var item = find(strip(), name)
            return item !== null && item.visible
        }
        // A long press on the cursor's handle: Paste and Select all.
        function openPasteControls() {
            longPress(centre(find(strip(), "cursorHandle")))
            verify(shown("paste"), "paste offered")
        }

        function test_tapPlacesCursor() {
            openStrip()
            session.field.sendCommit("Hallo Welt")
            tapSource(3)
            compare(session.field.cursorPosition, 3)
            compare(session.field.text, "Hallo Welt", "nothing typed")
            compare(MInputMethodQuick.committedText, "")
            verify(keyboard.interactive, "layout swiping back on")
            verify(session.open)
        }

        function test_tapOnScrolledLine() {
            openStrip()
            session.field.sendCommit(Array(9).join("abcdefghij "))
            wait(20)
            verify(strip().sourceScroll > 0, "scrolled to the cursor")
            tapSource(80)
            compare(session.field.cursorPosition, 80)
        }

        function test_handleMovesCursor() {
            openStrip()
            session.field.sendCommit("Hallo Welt")
            compare(session.field.cursorPosition, 10)
            dragTo(find(strip(), "cursorHandle"), 2)
            compare(session.field.cursorPosition, 2)
            compare(session.field.text, "Hallo Welt")
            verify(keyboard.interactive)
        }

        function test_handleScrollsAtEdge() {
            openStrip()
            session.field.sendCommit(Array(9).join("abcdefghij "))
            wait(20)
            var scrolled = strip().sourceScroll
            verify(scrolled > 0)
            var from = centre(find(strip(), "cursorHandle"))
            var edge = source().mapToItem(touchArea, 2, 0)
            pressAt(from)
            moveTo(Qt.point(from.x - 100, from.y))
            moveTo(Qt.point(edge.x, from.y))
            wait(1500)
            releaseAt(Qt.point(edge.x, from.y))
            verify(strip().sourceScroll < scrolled, "scrolled back: " + strip().sourceScroll)
            verify(session.field.cursorPosition < 40, "cursor " + session.field.cursorPosition)
        }

        function test_doubleTapSelectsWord() {
            openStrip()
            session.field.sendCommit("Hallo Welt")
            tapSource(7)
            tapSource(7)
            compare(session.field.selectedText, "Welt")
            verify(shown("startHandle"))
            verify(shown("endHandle"))
            verify(!shown("cursorHandle"))
            verify(keyboard.interactive)
        }

        function test_longPressSelectsWord() {
            openStrip()
            session.field.sendCommit("Hallo Welt")
            longPress(sourcePoint(1))
            compare(session.field.selectedText, "Hallo")
        }

        function test_selectionHandlesExtend() {
            openStrip()
            session.field.sendCommit("Hallo Welt heute")
            tapSource(7)
            tapSource(7)
            compare(session.field.selectedText, "Welt")
            dragTo(find(strip(), "endHandle"), 16)
            compare(session.field.selectedText, "Welt heute")
            dragTo(find(strip(), "startHandle"), 0)
            compare(session.field.selectedText, "Hallo Welt heute")
        }

        function test_editControlsReplaceLanguages() {
            openStrip()
            session.field.sendCommit("Hallo Welt")
            verify(shown("from"))
            verify(!shown("copy"))
            Clipboard.text = "x"
            tapSource(7)
            tapSource(7)
            verify(shown("copy"))
            verify(shown("cut"))
            verify(shown("paste"))
            verify(shown("selectAll"))
            verify(!shown("from"))
            verify(!shown("swap"))
            verify(!shown("to"))
            verify(shown("close"))
            tapSource(2)
            verify(!session.field.hasSelection)
            verify(shown("from"), "back when the selection ends")
            verify(!shown("copy"))
        }

        function test_copyAndCut() {
            openStrip()
            session.field.sendCommit("Hallo Welt")
            Clipboard.text = ""
            tapSource(7)
            tapSource(7)
            tapControl("copy")
            compare(Clipboard.text, "Welt")
            compare(session.field.text, "Hallo Welt")
            verify(!session.field.hasSelection)
            tapSource(2)
            tapSource(2)
            compare(session.field.selectedText, "Hallo")
            tapControl("cut")
            compare(Clipboard.text, "Hallo")
            compare(session.field.text, " Welt")
            compare(session.field.cursorPosition, 0)
            compare(MInputMethodQuick.committedText, "", "nothing reaches the app")
        }

        function test_pasteAndSelectAll() {
            openStrip()
            session.field.sendCommit(" Welt")
            Clipboard.text = "Hallo"
            tapSource(0)
            openPasteControls()
            verify(shown("selectAll"))
            verify(!shown("copy"))
            verify(!shown("cut"))
            tapControl("paste")
            compare(session.field.text, "Hallo Welt")
            compare(session.field.cursorPosition, 5)
            verify(!shown("paste"), "gone after the paste")
            openPasteControls()
            tapControl("selectAll")
            compare(session.field.selectedText, "Hallo Welt")
            Clipboard.text = "Tag"
            tapControl("paste")
            compare(session.field.text, "Tag", "a paste replaces the selection")
        }

        function test_pasteRespectsCap() {
            openStrip()
            session.field.sendCommit(Array(996).join("x"))
            Clipboard.text = "Guten Tag"
            openPasteControls()
            tapControl("paste")
            compare(session.field.text.length, 1000)
            compare(strip().message, "That is as long as a translation can be")
        }

        function test_editingLandscape() {
            landscape()
            openStrip()
            session.field.sendCommit("Hallo Welt")
            tapSource(3)
            compare(session.field.cursorPosition, 3)
            tapSource(8)
            tapSource(8)
            compare(session.field.selectedText, "Welt")
            verify(shown("copy"))
            verify(!shown("from"))
            verify(shown("ok"))
            tapSource(1)
            compare(session.field.cursorPosition, 1)
            verify(shown("from"))
        }

        // Fix round 1. A tap with a word being typed: the word goes in as
        // typed first, the next letters at the new cursor.
        function test_tapWithWordInProgress() {
            openStrip()
            session.field.sendCommit("Hallo ")
            translatingHandler.typeWord("Wel")
            compare(session.field.text, "Hallo Wel")
            tapSource(2)
            compare(translatingHandler.slideBegins, 1)
            compare(translatingHandler.slideEnds, 1)
            compare(session.field.preedit, "")
            compare(session.field.surroundingText, "Hallo Wel")
            compare(session.field.cursorPosition, 2)
            translatingHandler.typeWord("x")
            compare(session.field.text, "Haxllo Wel")
        }

        // A second finger types while the handle is dragged: the handle's
        // next move puts that word in first, so nothing is doubled.
        function test_typingDuringHandleDrag() {
            openStrip()
            session.field.sendCommit("Hallo Welt")
            var from = centre(find(strip(), "cursorHandle"))
            pressAt(from)
            var to = sourcePoint(6)
            moveTo(Qt.point(to.x, from.y))
            compare(session.field.cursorPosition, 6)
            compare(translatingHandler.slideBegins, 1)
            translatingHandler.typeWord("ab")
            compare(session.field.text, "Hallo abWelt")
            to = sourcePoint(2)
            moveTo(Qt.point(to.x, from.y))
            compare(translatingHandler.preedit, "", "the word went in before the move")
            compare(session.field.surroundingText, "Hallo abWelt")
            translatingHandler.typeWord("c")
            releaseAt(Qt.point(to.x, from.y))
            compare(session.field.text, "Hacllo abWelt")
            compare(translatingHandler.slideEnds, 1)
        }

        function test_canceledHandleDrag() {
            openStrip()
            session.field.sendCommit("Hallo Welt")
            var from = centre(find(strip(), "cursorHandle"))
            pressAt(from)
            var to = sourcePoint(3)
            moveTo(Qt.point(to.x, from.y))
            compare(translatingHandler.slideBegins, 1)
            verify(!keyboard.interactive)
            touchArea.canceled([{ "pointId": 1, "x": to.x, "y": from.y }])
            compare(translatingHandler.slideEnds, 1)
            verify(keyboard.interactive)
            verify(!session._editing)
            compare(session.field.cursorPosition, 3)
        }

        function test_stripClosedMidDrag() {
            openStrip()
            session.field.sendCommit("Hallo Welt")
            var from = centre(find(strip(), "cursorHandle"))
            pressAt(from)
            var to = sourcePoint(3)
            moveTo(Qt.point(to.x, from.y))
            compare(translatingHandler.slideBegins, 1)
            session.end()
            compare(translatingHandler.slideEnds, 1)
            verify(!session._editing)
            verify(!strip().visible)
            releaseAt(Qt.point(to.x, from.y))
            compare(translatingHandler.slideEnds, 1, "once")
            openStrip()
            session.field.sendCommit("ab")
            tapSource(1)
            compare(session.field.cursorPosition, 1, "the next touch works")
        }

        // Paste only with something on the clipboard (as Silica's fields).
        function test_pasteNeedsClipboard() {
            openStrip()
            session.field.sendCommit("Hallo Welt")
            Clipboard.text = ""
            tapSource(7)
            tapSource(7)
            verify(shown("copy"))
            verify(shown("selectAll"))
            verify(!shown("paste"))
            session.paste()
            compare(session.field.text, "Hallo Welt", "an empty paste deletes nothing")
            compare(session.field.selectedText, "Welt")
        }

        // A long press where there is no word: Paste (with something on
        // the clipboard) and Select all (with text), also in an empty strip.
        function test_longPressOnBlank() {
            openStrip()
            Clipboard.text = "Hallo"
            longPress(sourcePoint(0))
            verify(shown("paste"), "an empty strip offers Paste")
            verify(!shown("selectAll"), "nothing to select")
            tapControl("paste")
            compare(session.field.text, "Hallo")
            session.field.clear()
            session.field.sendCommit("Hallo    Welt")
            longPress(sourcePoint(7))
            verify(!session.field.hasSelection)
            compare(session.field.cursorPosition, 7)
            verify(shown("paste"))
            verify(shown("selectAll"))
            session.field.clear()
            Clipboard.text = ""
            longPress(sourcePoint(0))
            verify(!strip().editControls, "nothing to offer")
            verify(shown("from"))
        }

        // Row 1: the text and OK; row 2: the languages, the translation, X.
        function test_portraitRows() {
            openStrip()
            session.field.sendCommit("Hallo ")
            waitResult("en:Hallo ")
            compare(shownParts(), ["from", "swap", "to", "close", "source", "ok", "translation"])
            verifyApart()
            compare(["source", "ok"].map(rowOf), [1, 1])
            compare(["from", "swap", "to", "translation", "close"].map(rowOf), [2, 2, 2, 2, 2])
            compare(rect("ok").right, 1080, "OK at the right end")
            compare(rect("close").right, 1080, "X at the right end")
            compare(rect("from").left, 0)
            compare(rect("swap").left, rect("from").right)
            compare(rect("to").left, rect("swap").right)
            verify(rect("translation").left >= rect("to").right)
            verify(rect("translation").right <= rect("close").left)
            verify(rect("source").right <= rect("ok").left)
        }

        // Landscape: one row, in the order and the sizes it had.
        function test_landscapeOrder() {
            landscape()
            openStrip()
            session.field.sendCommit("Hallo ")
            waitResult("en:Hallo ")
            verifyApart()
            var order = ["from", "swap", "to", "source", "translation", "ok", "close"]
            for (var i = 0; i < order.length; ++i) {
                compare(rowOf(order[i]), 1, order[i])
                if (i > 0)
                    verify(rect(order[i]).left >= rect(order[i - 1]).right - 0.5, order[i] + " after " + order[i - 1])
                if (order[i] !== "source" && order[i] !== "translation")
                    compare(rect(order[i]).right - rect(order[i]).left, row, order[i])
            }
            compare(rect("close").right, 2520)
        }

        // The keys make room for two rows and come back.
        function test_keysMoveByTwoRows() {
            wait(50)   // laid out after the test before
            var before = firstKeyRow().y
            openStrip()
            compare(firstKeyRow().y - before, 2 * row)
            session.end()
            tryVerify(function() { return firstKeyRow().y === before }, 1000, "back")
        }

        // Taps at the places themselves: the ends and the starts of the rows.
        function test_tapsInTheRows() {
            MInputMethodQuick.surroundingTextValid = true
            MInputMethodQuick.anchorPosition = 0
            openStrip()
            session.field.sendCommit("Hallo ")
            waitResult("en:Hallo ")
            tapStrip(row / 2, row / 2)
            verify(!parrotfish.pickerOpen, "the text above the languages")
            verify(session.field.cursorPosition < 6, "the cursor moved")
            tapStrip(row / 2, 1.5 * row)
            verify(parrotfish.pickerOpen, "From, under the text")
            compare(parrotfish.pickerSide, "from")
            tapStrip(2.5 * row, 1.5 * row)
            compare(parrotfish.pickerSide, "to")
            tapStrip(2.5 * row, 1.5 * row)
            verify(!parrotfish.pickerOpen)
            var cursor = session.field.cursorPosition
            tapStrip(1080 / 2, 1.5 * row)
            compare(session.field.cursorPosition, cursor, "nothing on the translation")
            verify(session.open)
            tapStrip(1080 - row / 2, row / 2)
            compare(MInputMethodQuick.committedText, "en:Hallo ", "OK ends row 1")
            verify(session.open)
            tapStrip(1080 - row / 2, 1.5 * row)
            verify(!session.open, "X ends row 2")
        }

        // The handles hang inside row 1; a touch right above the languages
        // takes the handle, one right below its row the control there.
        function test_handleAgainstRowTwo() {
            openStrip()
            session.field.sendCommit("Hallo Welt")
            tapSource(1)
            compare(session.field.cursorPosition, 1)
            verify(rect("cursorHandle").bottom <= row, "handle ends at " + rect("cursorHandle").bottom)
            var x = rect("source").left + strip().sourceX(1)
            verify(x > rect("from").left && x < rect("from").right, "From is under the handle")

            var to = strip().mapFromItem(touchArea, sourcePoint(8).x, 0).x
            pressAt(strip().mapToItem(touchArea, x, row - 1))
            moveTo(strip().mapToItem(touchArea, to, row - 1))
            compare(session.field.cursorPosition, 8, "the handle taken")
            moveTo(strip().mapToItem(touchArea, x, 1.5 * row))
            compare(session.field.cursorPosition, 1, "and held over row 2")
            releaseAt(strip().mapToItem(touchArea, x, 1.5 * row))
            wait(20)
            verify(!parrotfish.pickerOpen, "released there: no tap on From")

            pressAt(strip().mapToItem(touchArea, x, row + 1))
            moveTo(strip().mapToItem(touchArea, to, row + 1))
            releaseAt(strip().mapToItem(touchArea, to, row + 1))
            wait(20)
            compare(session.field.cursorPosition, 1, "row 2 moves no handle")
            verify(!parrotfish.pickerOpen, "slid off From")
            tapStrip(x, row + 1)
            verify(parrotfish.pickerOpen, "From's own tap")
            compare(session.field.cursorPosition, 1)
        }

        // The selection's handles too, above Copy and Cut.
        function test_selectionHandlesAgainstEditControls() {
            openStrip()
            session.field.sendCommit("Hallo Welt")
            tapSource(1)
            tapSource(1)
            compare(session.field.selectedText, "Hallo")
            verify(rect("startHandle").bottom <= row)
            verify(rect("endHandle").bottom <= row)
            var x = rect("source").left + strip().sourceX(5)
            var to = strip().mapFromItem(touchArea, sourcePoint(10).x, 0).x
            pressAt(strip().mapToItem(touchArea, x, row - 1))
            moveTo(strip().mapToItem(touchArea, to, row - 1))
            releaseAt(strip().mapToItem(touchArea, to, row - 1))
            wait(20)
            compare(session.field.selectedText, "Hallo Welt")
            tapStrip(rect("source").left + strip().sourceX(0) + 1, row + 1)
            compare(Clipboard.text, "Hallo Welt", "Copy, right under the start handle")
        }

        // Copy, Cut, Paste and Select all share row 2 up to X, with their
        // full labels, and give it back.
        function test_editControlsTakeRowTwo() {
            openStrip()
            session.field.sendCommit("Hallo Welt ")
            waitResult("en:Hallo Welt ")
            Clipboard.text = "x"
            tapSource(7)
            tapSource(7)
            compare(shownParts(), ["copy", "cut", "paste", "selectAll", "close", "source", "ok"])
            verifyApart()
            var names = ["copy", "cut", "paste", "selectAll"]
            compare(names.map(rowOf), [2, 2, 2, 2])
            compare(rect("copy").left, 0)
            fuzzyCompare(rect("selectAll").right, rect("close").left, 0.5)
            for (var i = 0; i < names.length; ++i) {
                verify(rect(names[i]).right - rect(names[i]).left > 1.5 * row, names[i] + " is wide")
                var control = find(strip(), names[i])
                verify(!labelOf(control, control.label).truncated, control.label + " in full")
            }
            compare(find(strip(), "selectAll").label, "Select all")
            tapStrip(1080 - row / 2, row / 2)   // OK stays in row 1
            verify(session.open)
        }

        function test_editControlsGiveRowTwoBack_data() {
            return [{ tag: "tap" }, { tag: "copy" }, { tag: "typed over" }, { tag: "paste controls" }]
        }
        function test_editControlsGiveRowTwoBack(data) {
            openStrip()
            session.field.sendCommit("Hallo Welt ")
            waitResult("en:Hallo Welt ")
            Clipboard.text = "x"
            if (data.tag === "paste controls") {
                openPasteControls()
                compare(shownParts(), ["paste", "selectAll", "close", "source", "ok"])
                verifyApart()
                fuzzyCompare(rect("selectAll").right, rect("close").left, 0.5)
                tapSource(2)
            } else {
                tapSource(7)
                tapSource(7)
                verify(!shown("translation"), "under the controls")
                if (data.tag === "tap")
                    tapSource(2)
                else if (data.tag === "copy")
                    tapControl("copy")
                else
                    translatingHandler.typeWord("Tag")
            }
            compare(shownParts(), ["from", "swap", "to", "close", "source", "ok", "translation"])
            verifyApart()
        }

        // The app's field follows while the edit controls cover the
        // translation, which then shows.
        function test_liveTranslationDuringSelection() {
            MInputMethodQuick.surroundingTextValid = true
            MInputMethodQuick.anchorPosition = 0
            openStrip()
            session.field.sendCommit("Hallo !slow ")
            tapSource(1)
            tapSource(1)
            verify(shown("copy"))
            tryCompare(MInputMethodQuick, "preedit", "en:Hallo !slow ", 3000)
            verify(shown("copy"), "the selection stays")
            compare(session.field.selectedText, "Hallo")
            tapSource(8)
            verify(shown("translation"))
            compare(find(strip(), "translation").text, "en:Hallo !slow ")
        }

        // Fails without a crash of its own: the helper is given up.
        function failForGood(text) {
            for (var i = 0; i < 3; ++i) {
                session.field.sendCommit("!crash ")
                tryCompare(Translator, "state", "failed", 3000)
            }
            session.field.clear()
            session.field.sendCommit(text)
            tryCompare(strip(), "message", "Translation stopped. Tap to try again", 3000)
        }

        // The message to retry is under no edit control: hidden while they
        // have its row, then back with its tap.
        function test_retryMessageAndSelection() {
            openStrip()
            failForGood("Hallo Welt ")
            verify(shown("message"))
            verifyApart()
            compare(rowOf("message"), 2)
            verify(rect("message").left >= rect("to").right && rect("message").right <= rect("close").left)
            var x = (rect("message").left + rect("message").right) / 2
            tapSource(7)
            tapSource(7)
            verify(!shown("message"))
            verifyApart()
            var label = labelOf(strip(), strip().message)
            verify(label && !label.visible, "nor its text under them")
            verify(x > rect("cut").left && x < rect("selectAll").right)
            tapStrip(x, 1.5 * row)
            compare(Translator.state, "failed", "no retry from an edit control")
            compare(Translator.result, "")
            tapSource(2)
            verify(shown("message"), "back")
            tapStrip(x, 1.5 * row)
            waitResult("en:Hallo Welt ")
            compare(strip().message, "")
            verify(shown("translation"))
        }

        // In landscape both have their own place.
        function test_retryMessageAndSelectionLandscape() {
            landscape()
            openStrip()
            failForGood("Hallo Welt ")
            tapSource(7)
            tapSource(7)
            verify(shown("copy"))
            verify(shown("message"))
            verifyApart()
            tapControl("message")
            waitResult("en:Hallo Welt ")
            compare(session.field.selectedText, "Welt")
        }

        // A message of two lines fits between the languages and X.
        function test_messageFitsRowTwo() {
            openStrip()
            Translator.from = "nl"
            session.field.sendCommit("x ")
            tryCompare(strip(), "message", "Nederlands needs to be downloaded again", 3000)
            var label = labelOf(strip(), strip().message)
            verify(label && label.visible)
            var p = label.mapToItem(strip(), 0, 0)
            verify(p.x >= rect("to").right && p.x + label.width <= rect("close").left)
            compare(p.y, row)
            verify(label.lineCount <= 2, label.lineCount + " lines")
            verify(label.contentHeight <= row, "height " + label.contentHeight)
            verify(!shown("message"), "nothing to retry")
        }

        // The end of a long translation shows, between the codes and X.
        function test_longTranslation() {
            openStrip()
            var text = Array(9).join("abcdefghij ")
            session.field.sendCommit(text)
            waitResult("en:" + text)
            verifyApart()
            var translation = find(strip(), "translation")
            verify(translation.truncated, "shortened")
            compare(translation.elide, Text.ElideLeft)
            verify(translation.contentWidth <= translation.width + 1)
            verify(rect("translation").right - rect("translation").left > 1080 / 3, "room for words")
        }

        // Codes longer than two letters show in full: the two Chinese
        // scripts differ only at the end.
        function test_longCodes() {
            openStrip()
            Translator.from = "zh-Hans"
            Translator.to = "zh-Hant"
            var names = ["from", "to"]
            compare(names.map(function(n) { return find(strip(), n).label }), ["ZH-HANS", "ZH-HANT"])
            for (var i = 0; i < names.length; ++i) {
                var control = find(strip(), names[i])
                verify(!labelOf(control, control.label).truncated, control.label + " in full")
            }
            verifyApart()
            verify(rect("translation").right - rect("translation").left > 2 * row, "room for the translation")
        }

        function test_rotationKeepsTheText() {
            openStrip()
            session.field.sendCommit("Hallo Welt ")
            waitResult("en:Hallo Welt ")
            landscape()
            tryCompare(strip(), "height", row)
            compare(shownParts(), ["from", "swap", "to", "close", "source", "ok", "translation"])
            verifyApart()
            tapSource(3)
            compare(session.field.cursorPosition, 3)
            portrait()
            tryCompare(strip(), "height", 2 * row)
            verifyApart()
            compare(rowOf("close"), 2)
            compare(session.field.text, "Hallo Welt ")
            compare(Translator.result, "en:Hallo Welt ")
            tapSource(5)
            compare(session.field.cursorPosition, 5)
            tapControl("from")
            verify(parrotfish.pickerOpen)
        }

        function test_rotationWithSelection() {
            openStrip()
            session.field.sendCommit("Hallo Welt ")
            waitResult("en:Hallo Welt ")
            tapSource(7)
            tapSource(7)
            landscape()
            tryCompare(strip(), "height", row)
            compare(session.field.selectedText, "Welt")
            compare(shownParts(), ["copy", "cut", "selectAll", "close", "source", "ok", "translation"])
            verifyApart()
            fuzzyCompare(rect("selectAll").right, 3 * row, 0.5)
            compare(find(strip(), "selectAll").label, "All")
            portrait()
            tryCompare(strip(), "height", 2 * row)
            compare(session.field.selectedText, "Welt")
            compare(shownParts(), ["copy", "cut", "selectAll", "close", "source", "ok"])
            verifyApart()
            compare(find(strip(), "selectAll").label, "Select all")
            tapControl("copy")
            compare(Clipboard.text, "Welt")
            verify(shown("translation"))
        }

        // A password field: hidden text, or only the hint for it.
        function passwordFields() {
            return [{ tag: "hidden text", hidden: true, hints: 0 }, { tag: "hint", hidden: false, hints: 0x1 }]
        }
        function becomePassword(data) {
            if (data.hints)
                MInputMethodQuick.extensions = ({ "maliit-inputmethod-hints": data.hints })
            MInputMethodQuick.hiddenText = data.hidden
        }

        function test_neverOpensInPassword_data() { return passwordFields() }
        function test_neverOpensInPassword(data) {
            keyboard.inputHandler = translatingHandler
            becomePassword(data)
            verify(parrotfish.passwordField)
            verify(!parrotfish.translateAllowed)
            parrotfish.runTool("translate")
            verify(!session.open)
            verify(!strip().visible)
        }

        // The field becomes one with the strip open: it closes, and neither
        // what it showed nor a translation on its way is sent.
        function test_closesWhenPassword_data() { return passwordFields() }
        function test_closesWhenPassword(data) {
            MInputMethodQuick.surroundingTextValid = true
            MInputMethodQuick.anchorPosition = 0
            openStrip()
            session.field.sendCommit("Hallo ")
            waitResult("en:Hallo ")
            compare(MInputMethodQuick.preedit, "en:Hallo ")
            session.field.sendCommit("!slow ")
            tapSource(1)
            tapSource(1)
            verify(shown("copy"))
            var sent = MInputMethodQuick.preedits.length
            becomePassword(data)
            verify(!session.open, "closed")
            verify(!strip().visible)
            compare(session.field.text, "")
            wait(700)
            compare(MInputMethodQuick.committedText, "", "nothing committed")
            compare(MInputMethodQuick.preedits.length, sent, "nor shown")
        }

        function test_otherHandlerNoStrip() {
            keyboard.inputHandler = translatingHandler
            verify(parrotfish.translateAllowed)
            verify(parrotfish.toolsLine.indexOf("translate") >= 0, "before: the translate slot")
            canvas.layoutModel = { "inputHandlers": { "PARROTFISH": otherHandler } }
            verify(!parrotfish.translateAllowed)
            compare(parrotfish.toolsLine.indexOf("translate"), -1, "no translate slot in the bar's line")
        }

        function test_passwordNoStrip() {
            keyboard.inputHandler = translatingHandler
            verify(parrotfish.toolsLine.indexOf("translate") >= 0, "before")
            MInputMethodQuick.hiddenText = true
            tryVerify(function() { return !parrotfish.translateAllowed })
            compare(parrotfish.toolsLine.indexOf("translate"), -1, "no translate slot in the bar's line")
        }
    }
}
