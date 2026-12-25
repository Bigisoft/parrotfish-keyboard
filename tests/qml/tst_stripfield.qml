// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The translation strip's text model (plugin/qml/StripField.qml, ctest:
// qml-stripfield): the part of Maliit's field the handlers use, on a string.

import QtQuick 2.15
import QtTest 1.2
import com.meego.maliitquick 1.0
import "strip"

TestCase {
    name: "StripField"

    StripField { id: f }

    function init() {
        f.clear()
    }

    function test_commitAndCursor() {
        f.sendCommit("hello")
        compare(f.surroundingText, "hello")
        compare(f.cursorPosition, 5)
        compare(f.anchorPosition, 5)
    }

    function test_preeditInText() {
        f.sendCommit("a ")
        f.sendPreedit("wor")
        compare(f.text, "a wor")
        compare(f.surroundingText, "a ")
    }

    function test_commitEndsPreedit() {
        f.sendPreedit("wor")
        f.sendCommit("word ")
        compare(f.preedit, "")
        compare(f.text, "word ")
    }

    function test_replacingCommit() {
        f.sendCommit("teh ")
        f.sendCommit("the", -4, 3)
        compare(f.surroundingText, "the ")
    }

    function test_backspaceSurrogates() {
        f.sendCommit("a😀")
        f.sendKey(Qt.Key_Backspace, 0, "\b", 0)
        compare(f.surroundingText, "a")
        compare(f.cursorPosition, 1)
    }

    function test_arrows() {
        f.sendCommit("abc")
        f.sendKey(Qt.Key_Left, 0, "", 0)
        f.sendCommit("X")
        compare(f.surroundingText, "abXc")
    }

    function test_homeEnd() {
        f.sendCommit("abc")
        f.sendKey(Qt.Key_Home, 0, "", Maliit.KeyClick)
        compare(f.cursorPosition, 0)
        f.sendKey(Qt.Key_End, 0, "", Maliit.KeyClick)
        compare(f.cursorPosition, 3)
        f.sendKey(Qt.Key_Right, 0, "", Maliit.KeyClick)
        compare(f.cursorPosition, 3)
    }

    function test_releaseIgnored() {
        f.sendCommit("ab")
        f.sendKey(Qt.Key_Backspace, 0, "\b", Maliit.KeyRelease)
        compare(f.surroundingText, "ab")
    }

    function test_returnIgnored() {
        f.sendKey(Qt.Key_Return, 0, "\r", 0)
        compare(f.surroundingText, "")
    }

    function test_capStopsInput() {
        var n = 0
        var count = function() { ++n }
        f.capped.connect(count)
        f.sendCommit(Array(1001).join("x") + "yz")
        compare(f.surroundingText.length, 1000)
        compare(n, 1)
        f.capped.disconnect(count)
    }

    function test_clear() {
        f.sendCommit("x")
        f.sendPreedit("y")
        f.clear()
        compare(f.text, "")
        compare(f.cursorPosition, 0)
    }

    // A send changes the text once, never through a state in between (a
    // commit empties the preedit before the text holds the word): the
    // session translates every text it sees.
    function test_textChangesOncePerSend() {
        var seen = []
        function note() { seen.push(f.text) }
        f.sendPreedit("Hallo")
        f.textChanged.connect(note)
        f.sendCommit("Hallo")
        compare(seen, [], "the same text: no change")
        f.sendCommit(" ")
        f.sendPreedit("W")
        f.sendPreedit("")
        f.sendKey(Qt.Key_Backspace, 0, "\b", Maliit.KeyClick)
        f.sendCommit("Welt", -5, 5)
        f.clear()
        f.textChanged.disconnect(note)
        compare(seen, ["Hallo ", "Hallo W", "Hallo ", "Hallo", "Welt", ""])
        compare(f.surroundingText, "")
    }
}
