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
        function translateBegin() {}
        function translateFlush() {}
        function translateEnd() {}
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
    function toolHeader() {
        var rows = parrotfish.children
        for (var i = 0; i < rows.length; ++i)
            if (rows[i].row !== undefined && rows[i].row.tools !== undefined)
                return rows[i]
        return null
    }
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
            keyboard.interactive = true
            parrotfish.portraitMode = true
            parrotfish.width = 1080
            parrotfish.emojiView = false
            parrotfish.editView = false
            parrotfish.clipboardView = false
            keyboard.inputHandler = null
            Dconf.values = { "/apps/parrotfish-keyboard/languages": "en",
                             "/apps/parrotfish-keyboard/translate-from": "de",
                             "/apps/parrotfish-keyboard/translate-to": "en" }
        }

        // The tool row on with `tools` pinned.
        function toolRowOn(tools) {
            var values = {}
            for (var k in Dconf.values)
                values[k] = Dconf.values[k]
            values["/apps/parrotfish-keyboard/tool-row"] = true
            values["/apps/parrotfish-keyboard/tools"] = tools.join(" ")
            Dconf.values = values
            wait(50)
        }

        function landscape() {
            parrotfish.portraitMode = false
            parrotfish.width = 2520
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

        // First of the rows: under the tool row and the bar it hosts.
        function test_stripFirstChild() {
            openStrip()
            verify(strip().visible)
            var header = toolHeader()
            verify(header, "the tool header")
            compare(parrotfish.children[0], header)
            compare(parrotfish.children[1], strip(), "above the number row")
            verify(strip().y < firstKeyRow().y)
            toolRowOn(["emoji"])
            tryVerify(function() { return strip().y >= header.y + header.height && header.height > 0 }, 1000,
                      "under the tool row: " + strip().y)
        }

        function test_stripClosedTakesNoRoom() {
            verify(!strip().visible)
        }

        function test_stripPortraitThreeRows() {
            openStrip()
            compare(strip().height, parrotfish.stripHeight)
            compare(parrotfish.stripHeight, 3 * Theme.itemSizeExtraSmall)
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

        // The strip is counted as the tool row is, by KeySettings.keyHeight.
        function test_stripCountedByKeyHeight() {
            landscape()
            openStrip()
            compare(parrotfish.keyHeight,
                    KeySettings.keyHeight(130, 100, false, 1080, Theme.itemSizeSmall, parrotfish._keyRows,
                                          Theme.itemSizeExtraSmall))
        }

        // Tool row and strip in landscape: the keyboard (tool row, bar,
        // strip, rows) within three quarters of the screen, the rows not
        // below 80% of Jolla's.
        function test_landscapeWithToolRowAndStrip() {
            landscape()
            toolRowOn(["emoji"])
            var withRow = parrotfish.keyHeight
            openStrip()
            verify(parrotfish.keyHeight < withRow, "lower again: " + parrotfish.keyHeight + " " + withRow)
            compare(parrotfish.keyHeight,
                    KeySettings.keyHeight(130, 100, false, 1080, Theme.itemSizeSmall, parrotfish._keyRows,
                                          parrotfish.toolRowHeight + Theme.itemSizeExtraSmall))
            var floor = Math.round(130 * 0.8)
            verify(parrotfish.keyHeight >= floor, "rows " + parrotfish.keyHeight)
            // Within three quarters unless the rows are down to the floor
            // (as here with the test's theme). The test's tool header hosts
            // no bar (no layout index): it is added.
            tryVerify(function() {
                return parrotfish.keyHeight === floor
                        || parrotfish.height + Theme.itemSizeSmall <= Math.ceil(0.75 * Screen.width) + 1 }, 1000,
                "keyboard " + parrotfish.height)
            session.end()
            compare(parrotfish.keyHeight, withRow, "closed: as with the tool row alone")
        }

        // The tool row with the translate key pinned (the tools setting).
        function test_translateToolOpensStrip() {
            keyboard.inputHandler = translatingHandler
            toolRowOn(["translate", "edit"])
            verify(parrotfish.toolsPinned.indexOf("translate") >= 0, "pinned: " + parrotfish.toolsPinned)
            verify(find(toolHeader(), "tool-translate"), "its key")
            parrotfish.runTool("translate")
            verify(session.open, "the key opens the strip")
            compare(toolHeader().row.openTool, "translate", "lit")
            verify(find(toolHeader(), "tool-translate").enabled, "it closes the strip")
            verify(!find(toolHeader(), "tool-edit").enabled, "the others are off meanwhile")
            parrotfish.runTool("translate")
            verify(!session.open, "and closes it")
            verify(find(toolHeader(), "tool-edit").enabled)
        }

        // Pinned in the tool row, the bar's translate button goes; not
        // pinned, the button stays.
        function test_translateButtonWithToolRow() {
            keyboard.inputHandler = translatingHandler   // the row's key needs a handler that translates
            var b = Qt.createQmlObject('import QtQuick 2.15; import Parrotfish.Keyboard 1.0;'
                                       + ' TranslateBarButton { height: 100 }', root)
            b.layout = parrotfish
            b.handler = translatingHandler
            verify(b.visible, "no tool row")
            toolRowOn(["emoji"])
            verify(b.visible, "a row without the translate key")
            toolRowOn(["emoji", "translate"])
            verify(!b.visible, "the row has it")
            b.destroy()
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
            compare(find(strip(), "from").label, "Deutsch")
            compare(find(strip(), "to").label, "English")
            landscape()
            tryCompare(find(strip(), "from"), "label", "DE")
            compare(find(strip(), "to").label, "EN")
        }

        function test_sourceAndTranslationShown() {
            openStrip()
            session.field.sendCommit("Hallo ")
            waitResult("en:Hallo ")
            compare(find(strip(), "sourceBefore").text, "Hallo ")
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

        function test_otherHandlerNoStrip() {
            verify(parrotfish.translateAllowed)
            canvas.layoutModel = { "inputHandlers": { "PARROTFISH": otherHandler } }
            verify(!parrotfish.translateAllowed)
        }

        function test_passwordNoStrip() {
            MInputMethodQuick.hiddenText = true
            tryVerify(function() { return !parrotfish.translateAllowed })
        }
    }
}
