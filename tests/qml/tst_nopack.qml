// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
import QtQuick 2.15
import QtTest 1.2
import com.meego.maliitquick 1.0
import com.jolla.keyboard 1.0
import Nemo.Configuration 1.0
import Parrotfish.Keyboard 1.0
import "jk/layouts/parrotfish"

// Without a language pack the smart bar's tool line has no translate slot.
// The real layout (ParrotfishKeyboard.qml) with the stand-ins of
// tst_strip.qml.
Item {
    id: root
    width: 1080; height: 2000

    // The smart bar on the real layout.
    Component {
        id: barComponent
        ToolsBar { y: 1800; width: 1080; height: 140; predicts: true }
    }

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

    QtObject {
        id: translatingHandler
        property string typingLanguage: ""
        function translateBegin() {}
        function translateFlush() {}
        function translateEnd() {}
    }

    QtObject {
        id: canvas
        property var layoutModel: ({ "inputHandlers": { "PARROTFISH": translatingHandler } })
    }

    Item {
        id: keyboard
        width: parent.width; height: parent.height
        property Item layout: parrotfish
        property var inputHandler: translatingHandler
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

    TestCase {
        name: "NoPack"
        when: windowShown

        function init() {
            MInputMethodQuick.active = true
            MInputMethodQuick.hiddenText = false
            Dconf.values = { "/apps/parrotfish-keyboard/languages": "en" }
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

        // The bar's line, opened with the toggle: every tool but translate.
        function test_noTranslateSlot() {
            verify(!Translator.available)
            parrotfish.toolsLatched = false
            var bar = createTemporaryObject(barComponent, root, { "layout": parrotfish })
            compare(bar.toolLine.indexOf("translate"), -1, "line: " + bar.toolLine)
            verify(bar.toolLine.length > 1, "the others: " + bar.toolLine)
            parrotfish.toolsLatched = true
            compare(bar.mode, "tools")
            tryCompare(find(bar, "toolLine"), "count", bar.toolLine.length)
            compare(find(bar, "tool-translate"), null, "no slot")
            verify(find(bar, "tool-" + bar.toolLine[0]) !== null, "the line is shown")
            parrotfish.toolsLatched = false
        }

        // In the tools setting, but no pack: no translate slot in the line.
        function test_translateToolHiddenWithoutPack() {
            Dconf.values = { "/apps/parrotfish-keyboard/languages": "en",
                             "/apps/parrotfish-keyboard/tools": "translate emoji" }
            verify(!Translator.available)
            compare(parrotfish.toolsLine.indexOf("translate"), -1, "line: " + parrotfish.toolsLine)
            verify(parrotfish.toolsLine.indexOf("emoji") >= 0, "the others stay")
            parrotfish.runTool("translate")
            verify(!parrotfish.translateSession.open, "nothing to open")
        }
    }
}
