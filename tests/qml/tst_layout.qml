// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The layout's pure parts (ctest: qml-layout): the arrangements with each
// setting, the long-press menus, which handler serves a field. run-layout.sh
// puts layouts/parrotfish next to this file.
import QtQuick 2.0
import QtTest 1.0
import "parrotfish/arrangements.js" as Arr
import "parrotfish/handlerchoice.js" as HandlerChoice

TestCase {
    name: "Layout"

    // An arrangement in short: "split:keys | ..." per row, each key its
    // caption ("_" for none), "*" for the sticky key, "#n" for slot n;
    // "N[...]" first for a number row.
    function show(a) {
        var rows = []
        for (var r = 0; r < a.rows.length; ++r) {
            var keys = []
            for (var i = 0; i < a.rows[r].keys.length; ++i)
                keys.push(key(a.rows[r].keys[i]))
            rows.push(a.rows[r].split + ":" + keys.join(" "))
        }
        var numbers = ""
        if (a.numbers) {
            var n = []
            for (i = 0; i < a.numbers.length; ++i)
                n.push(key(a.numbers[i]))
            numbers = "N[" + n.join("") + "] "
        }
        return numbers + rows.join(" | ")
    }

    function key(k) {
        return (k.c || "_") + (k.sticky ? "*" : "") + (k.slot !== undefined ? "#" + k.slot : "")
    }

    // get() with the defaults of the settings, `changes` over them.
    function arrangement(name, changes) {
        var s = {"numberRow": false, "stickySide": "right", "stickyOn": true, "languageKeys": false,
                 "languageSide": "right", "lastRowLetter": false, "variant": "", "switchTo": ""}
        for (var p in changes)
            s[p] = changes[p]
        return Arr.get(name, s.numberRow, s.stickySide, s.stickyOn, s.languageKeys, s.languageSide,
                       s.lastRowLetter, s.variant, s.switchTo)
    }

    function test_defaults() {
        compare(show(arrangement("qwerty", {})),
                "5:q w e r t y u i o p | 5:a s d f g h j k l '* | 5:z x c v b n m")
        compare(show(arrangement("qwertz", {})),
                "5:q w e r t z u i o p | 5:a s d f g h j k l '* | 5:y x c v b n m", "QWERTY with Y and Z swapped")
        compare(show(arrangement("azerty", {})),
                "5:a z e r t y u i o p | 5:q s d f g h j k l m | 5:w x c v b n '*")
        compare(show(arrangement("unknown", {})), show(arrangement("qwerty", {})), "else QWERTY")
    }

    function test_sticky() {
        compare(show(arrangement("qwerty", {"stickySide": "left"})),
                "5:q w e r t y u i o p | 6:'* a s d f g h j k l | 5:z x c v b n m", "split moves with it")
        compare(show(arrangement("qwerty", {"stickyOn": false})),
                "5:q w e r t y u i o p | 5:a s d f g h j k l | 5:z x c v b n m")
        // The symbol view keeps its signs where the sticky key moves.
        var right = arrangement("qwerty", {}).rows[1].keys
        var left = arrangement("qwerty", {"stickySide": "left"}).rows[1].keys
        compare(left[0].y, right[0].y)
        compare(left[9].y, right[9].y)
        compare(Arr.signsAfter("@"), "@'\"-_#/")
    }

    function test_languageKeys() {
        compare(show(arrangement("qwerty", {"languageKeys": true})),
                "5:q w e r t y u i o p _#0 | 5:a s d f g h j k l _#1 _#2 | 5:z x c v b n m '*",
                "the sticky key to the last row")
        compare(show(arrangement("qwerty", {"languageKeys": true, "languageSide": "left"})),
                "6:_#0 q w e r t y u i o p | 7:_#1 _#2 a s d f g h j k l | 5:z x c v b n m '*")
        compare(show(arrangement("qwertz", {"languageKeys": true})),
                "5:q w e r t z u i o p ü#0 | 5:a s d f g h j k l ö#1 ä#2 | 5:y x c v b n m '*")
        compare(show(arrangement("qwertz", {"languageKeys": true, "stickyOn": false, "lastRowLetter": true})),
                "5:q w e r t z u i o p ü#0 | 5:a s d f g h j k l ö#1 ä#2 | 5:y x c v b n m '#4",
                "a language key in the sticky key's place")
    }

    function test_numberRow() {
        var a = arrangement("qwerty", {"numberRow": true})
        compare(show(a), "N[1234567890] 5:q w e r t y u i o p | 5:a s d f g h j k l '* | 5:z x c v b n m")
        compare(a.rows[0].keys[0].y, arrangement("qwerty", {}).rows[0].keys[0].y2,
                "the second page's first row moves to the first")
        compare(a.rows[0].keys[0].y2, Arr.freeRow.split(" ")[0])
        compare(show(arrangement("qwerty", {"numberRow": true, "languageKeys": true, "languageSide": "left"})),
                "N[%#31234567890] 6:_#0 q w e r t y u i o p | 7:_#1 _#2 a s d f g h j k l | 5:z x c v b n m '*",
                "a key above the top row's language key")
    }

    function test_otherScripts() {
        var uk = arrangement("jcuken", {"variant": "uk", "switchTo": "ru"})
        compare(show(uk), "6:й ц у к е н г ш щ з х ї | 6:ф і в а п р о л д ж є РУС | 6:я ч с м и т ь б ю")
        compare(uk.bottomSign, "'", "the bottom row's extra key")
        compare(uk.rows[1].keys[11].switchTo, "ru")
        compare(uk.script, "Cyrl")
        var greek = arrangement("greek", {"numberRow": true})
        compare(greek.bottomSign, undefined, "Greek: no extra bottom key")
        compare(greek.numbers.length, 10)
        compare(greek.script, "Grek", "carried with the number row")
        var pinyin = arrangement("pinyin", {})
        compare(show(pinyin), "5:q w e r t y u i o p | 5:a s d f g h j k l | 5:z x c v b n m", "no sticky key")
        compare(pinyin.rows[2].keys[0].y2, "《", "Chinese signs")
        compare(Arr.scriptOf("pinyin"), "Hans")
        compare(Arr.scriptOf("unknown"), "Latn")
        compare(Arr.switchable("jcuken", ["en", "uk", "ru"]), ["uk", "ru"])
        compare(Arr.variantOf("jcuken", "uk"), "uk")
        compare(Arr.variantOf("qwerty", "uk"), "")
    }

    function test_accentMenus() {
        var e = arrangement("qwerty", {}).rows[0].keys[2]
        compare(Arr.accentMenus(e.a, e.A, "èé", "e"),
                {"a": "èeé€" + Arr.more, "A": "ÈEÉ€" + Arr.more, "more": "êëęě", "moreShifted": "ÊËĘĚ"},
                "the typing languages' letters first, the others behind ›")
        compare(Arr.accentMenus(e.a, e.A, null, "e"), {"a": e.a, "A": e.A, "more": "", "moreShifted": ""},
                "no language: all")
        compare(Arr.startAccent(e.a, "e", "è"), 0, "starts on the language's letter")
        compare(Arr.startAccent(e.a, "e", "e"), -1, "not if that's the key's own")
        compare(Arr.startAccent(e.a, "e", null), -1, "no language, several letters: none")
        compare(Arr.startAccent("ñ", "n", null), 0, "no language, one letter")
        compare(Arr.menusOf(arrangement("qwerty", {}), "è", "è").more, "éêëęě", "a language key: E's menus")
        compare(Arr.menusOf(arrangement("qwerty", {}), "", "è").a, "")
    }

    function test_digitMenus() {
        compare(Arr.digitMenu("5"), {"a": "5⁵⅕" + Arr.more, "more": "⅖⅗⅘"})
        compare(Arr.digitMenu("7"), {"a": "7⁷⅐", "more": ""})
        compare(Arr.digitMenu("x"), {"a": "", "more": ""})
        compare(Arr.numpadMenu("jcuken", "#"), {"a": "#№", "more": ""}, "the arrangement's own")
        compare(Arr.numpadMenu("qwerty", "5"), Arr.digitMenu("5"))
        compare(Arr.evenSplit(11, 5), 5)
        compare(Arr.evenSplit(11, 6), 6)
        compare(Arr.evenSplit(10, 4), 5)
    }

    // The handlers as their names; a field's hints over free text with prediction.
    function field(changes) {
        var f = {"own": "own", "plain": "plain", "paste": "paste", "ownWithoutPrediction": false, "latinOnly": false,
                 "freeText": true, "hidden": false, "prediction": true}
        for (var p in changes)
            f[p] = changes[p]
        return f
    }

    function test_handlerChoice_data() {
        return [
            {"tag": "no handler of its own", "f": {"own": undefined}, "want": "paste"},
            {"tag": "free text", "f": {}, "want": "own"},
            {"tag": "password", "f": {"hidden": true}, "want": "plain"},
            {"tag": "e-mail or URL", "f": {"freeText": false}, "want": "plain"},
            {"tag": "prediction off", "f": {"prediction": false}, "want": "plain"},
            {"tag": "prediction off, no plain", "f": {"prediction": false, "plain": null}, "want": "paste"},
            {"tag": "password, no plain", "f": {"hidden": true, "plain": null}, "want": "paste"},
            {"tag": "Chinese: prediction off", "f": {"ownWithoutPrediction": true, "prediction": false}, "want": "own"},
            {"tag": "Chinese: password", "f": {"ownWithoutPrediction": true, "hidden": true}, "want": "plain"},
            {"tag": "Chinese: URL", "f": {"ownWithoutPrediction": true, "freeText": false}, "want": "plain"},
            {"tag": "Chinese: Latin only", "f": {"ownWithoutPrediction": true, "latinOnly": true}, "want": "plain"},
            {"tag": "Latin: the hints don't matter", "f": {"latinOnly": true}, "want": "own"}
        ]
    }

    function test_handlerChoice(data) {
        compare(HandlerChoice.choose(field(data.f)), data.want)
    }

    // latinOnly(hints, hiddenSeen); hints: Qt::InputMethodHints.
    function test_latinOnly_data() {
        return [
            {"tag": "no hints", "hints": -1, "seen": false, "want": false},
            {"tag": "a password since focus (shown now)", "hints": -1, "seen": true, "want": true},
            {"tag": "sensitive data", "hints": 0x2, "seen": false, "want": true},
            {"tag": "e-mail", "hints": 0x200000, "seen": false, "want": true},
            {"tag": "URL", "hints": 0x400000, "seen": false, "want": true},
            {"tag": "Latin only", "hints": 0x800000, "seen": false, "want": true},
            {"tag": "user name", "hints": 0x44, "seen": false, "want": true},
            {"tag": "prediction off only", "hints": 0x40, "seen": false, "want": false},
            {"tag": "no automatic capitals only", "hints": 0x4, "seen": false, "want": false}
        ]
    }

    function test_latinOnly(data) {
        compare(HandlerChoice.latinOnly(data.hints, data.seen), data.want)
    }
}
