// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
import QtQuick 2.15
import QtTest 1.2
import Parrotfish.Keyboard 1.0

// Without a language pack the bar has no translate button.
Item {
    id: root
    width: 400; height: 200

    QtObject {
        id: layoutStub
        property bool translateAllowed: true
        property QtObject translateSession: QtObject { property bool open: false }
    }

    TestCase {
        name: "NoPack"
        when: windowShown

        function test_buttonHidden() {
            var b = Qt.createQmlObject('import QtQuick 2.15; import Parrotfish.Keyboard 1.0;'
                                       + ' TranslateBarButton { height: 100 }', root)
            b.layout = layoutStub
            verify(!Translator.available)
            verify(!b.visible)
            compare(b.width, 0)
        }
    }
}
