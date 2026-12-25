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

    // Editing in the strip (Task 15): a selection runs from the anchor to
    // the cursor; typing, a commit and Backspace replace it.
    function test_selectAnchorCursor() {
        f.sendCommit("hello world")
        f.select(6, 11)
        verify(f.hasSelection)
        compare(f.anchorPosition, 6)
        compare(f.cursorPosition, 11)
        compare(f.selectionStart, 6)
        compare(f.selectionEnd, 11)
        compare(f.selectedText, "world")
        f.select(11, 6)
        compare(f.selectionStart, 6, "either way round")
        compare(f.selectedText, "world")
        f.select(3, 3)
        verify(!f.hasSelection)
        compare(f.cursorPosition, 3)
        compare(f.anchorPosition, 3)
    }

    function test_commitReplacesSelection() {
        f.sendCommit("hello world")
        f.select(6, 11)
        f.sendCommit("there")
        compare(f.surroundingText, "hello there")
        compare(f.cursorPosition, 11)
        verify(!f.hasSelection)
    }

    function test_preeditReplacesSelection() {
        f.sendCommit("hello world")
        f.select(0, 5)
        f.sendPreedit("hi")
        compare(f.text, "hi world")
        compare(f.surroundingText, " world")
        compare(f.cursorPosition, 0)
        verify(!f.hasSelection)
    }

    function test_backspaceDeletesSelection() {
        f.sendCommit("hello world")
        f.select(5, 11)
        f.sendKey(Qt.Key_Backspace, 0, "\b", Maliit.KeyClick)
        compare(f.surroundingText, "hello")
        compare(f.cursorPosition, 5)
        verify(!f.hasSelection)
    }

    function test_insertAndDeleteInTheMiddle() {
        f.sendCommit("abcd")
        f.select(2, 2)
        f.sendCommit("X")
        compare(f.surroundingText, "abXcd")
        compare(f.cursorPosition, 3)
        f.sendKey(Qt.Key_Backspace, 0, "\b", Maliit.KeyClick)
        compare(f.surroundingText, "abcd")
        compare(f.cursorPosition, 2)
        f.sendPreedit("wo")
        compare(f.text, "abwocd")
    }

    function test_arrowsEndSelection() {
        f.sendCommit("abcd")
        f.select(1, 3)
        f.sendKey(Qt.Key_Left, 0, "", Maliit.KeyClick)
        compare(f.cursorPosition, 1)
        verify(!f.hasSelection)
        f.select(1, 3)
        f.sendKey(Qt.Key_Right, 0, "", Maliit.KeyClick)
        compare(f.cursorPosition, 3)
        verify(!f.hasSelection)
    }

    function test_cursorNeverSplitsASurrogatePair() {
        f.sendCommit("a\uD83D\uDE00b")
        f.select(2, 2)
        compare(f.cursorPosition, 1, "before the emoji")
        f.select(0, 2)
        compare(f.selectedText, "a\uD83D\uDE00", "the end takes the whole emoji")
        f.clear()
        f.sendCommit("ae\u0301z")
        f.select(2, 2)
        compare(f.cursorPosition, 1, "never between a letter and its accent")
    }

    // A move puts the word being typed into the text as it is, as an
    // app's field does on a reset.
    function test_selectKeepsPreedit() {
        f.sendCommit("ab ")
        f.sendPreedit("cd")
        f.select(1, 1)
        compare(f.preedit, "")
        compare(f.surroundingText, "ab cd")
        compare(f.cursorPosition, 1)
    }

    function test_selectWordAndAll() {
        f.sendCommit("hello world, ok")
        f.selectWordAt(8)
        compare(f.selectedText, "world")
        f.selectWordAt(5)
        compare(f.selectedText, "hello", "right after a word: that word")
        f.selectAll()
        compare(f.selectionStart, 0)
        compare(f.selectionEnd, 15)
    }

    function test_capOverSelection() {
        var n = 0
        var count = function() { ++n }
        f.sendCommit(Array(1001).join("x"))
        f.capped.connect(count)
        f.select(990, 1000)
        f.sendCommit(Array(21).join("y"))
        compare(f.surroundingText.length, 1000)
        compare(f.surroundingText.slice(-10), Array(11).join("y"))
        compare(n, 1)
        f.capped.disconnect(count)
    }
}
