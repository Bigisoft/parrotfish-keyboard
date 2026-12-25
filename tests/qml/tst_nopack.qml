// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
import QtQuick 2.15
import QtTest 1.2
import com.meego.maliitquick 1.0
import com.jolla.keyboard 1.0
import Nemo.Configuration 1.0
import Parrotfish.Keyboard 1.0
import "jk/layouts/parrotfish"

// Without a language pack neither the bar nor the tool row has a translate
// button. The real layout (ParrotfishKeyboard.qml) with the stand-ins of
// tst_strip.qml.
Item {
    id: root
    width: 1080; height: 2000

    QtObject {
        id: layoutStub
        property bool translateAllowed: true
        property QtObject translateSession: QtObject { property bool open: false }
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

        function test_buttonHidden() {
            var b = Qt.createQmlObject('import QtQuick 2.15; import Parrotfish.Keyboard 1.0;'
                                       + ' TranslateBarButton { height: 100 }', root)
            b.layout = layoutStub
            verify(!Translator.available)
            verify(!b.visible)
            compare(b.width, 0)
            b.destroy()
        }

        // Pinned in the tools setting, but no pack: no key.
        function test_translateToolHiddenWithoutPack() {
            Dconf.values = { "/apps/parrotfish-keyboard/languages": "en",
                             "/apps/parrotfish-keyboard/tool-row": true,
                             "/apps/parrotfish-keyboard/tools": "translate emoji" }
            verify(parrotfish.toolRowOn)
            verify(!Translator.available)
            compare(parrotfish.toolsPinned.indexOf("translate"), -1, "pinned: " + parrotfish.toolsPinned)
            verify(parrotfish.toolsPinned.indexOf("emoji") >= 0, "the others stay")
            parrotfish.runTool("translate")
            verify(!parrotfish.translateSession.open, "nothing to open")
        }
    }
}
