// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The layout's pure parts (ctest: qml-layout): the arrangements with each
// setting, the long-press menus, which handler serves a field, the slide on
// the spacebar's numbers and how far it goes, the text editing panel's
// keys, two taps read as one touch. run-layout.sh puts layouts/parrotfish
// next to this file.
import QtQuick 2.0
import QtTest 1.0
import "parrotfish"
import "parrotfish/arrangements.js" as Arr
import "parrotfish/handlerchoice.js" as HandlerChoice
import "parrotfish/spacecursor.js" as Slide
import "parrotfish/swipeloop.js" as SwipeLoop
import "parrotfish/edit/editkeys.js" as EditKeys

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
        var s = {"numberRow": false, "stickyOn": true, "languageKeys": "",
                 "lastRowLetter": false, "variant": "", "switchTo": "", "left": false}
        for (var p in changes)
            s[p] = changes[p]
        return Arr.get(name, s.numberRow, s.stickyOn, s.languageKeys, s.lastRowLetter, s.variant, s.switchTo,
                       s.left)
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
        compare(show(arrangement("qwerty", {"stickyOn": false})),
                "5:q w e r t y u i o p | 5:a s d f g h j k l | 5:z x c v b n m")
        // Off: Jolla's rows; AZERTY's has ç after N, with the sticky key's signs.
        compare(show(arrangement("azerty", {"stickyOn": false})),
                "5:a z e r t y u i o p | 5:q s d f g h j k l m | 5:w x c v b n ç")
        compare(places(arrangement("azerty", {"stickyOn": false})), places(arrangement("azerty", {})))
        compare(show(arrangement("azerty", {"stickyOn": false, "languageKeys": "full"})).split(" | ")[2],
                "5:w x c v b n _#2 ç", "the full set, no letter for the place: ç")
        compare(show(arrangement("azerty", {"stickyOn": false, "languageKeys": "full", "lastRowLetter": true}))
                .split(" | ")[2], "5:w x c v b n _#2 '#4", "a letter for it: the language key")
        compare(Arr.signsAfter("@"), "@'\"-_#/")
        compare(Arr.stickyMenu(""), Arr.stickySigns)
        compare(Arr.stickyMenu("ñ"), "ñ" + Arr.stickySigns, "the language letter first")
        compare(Arr.stickyMenu("'"), Arr.stickySigns, "' once")
    }

    // The sticky key's place: with the language keys and the sticky key on,
    // the sticky key offers the language letter of that place.
    function stickyKey(a) {
        for (var r = 0; r < a.rows.length; ++r)
            for (var i = 0; i < a.rows[r].keys.length; ++i)
                if (a.rows[r].keys[i].sticky)
                    return a.rows[r].keys[i]
        return null
    }
    // The ends follow the bottom row's length, not its kind of keys: AZERTY's
    // seventh key is the sticky key, a language key or Jolla's ç.
    function test_narrowEnds() {
        var names = ["qwerty", "qwertz", "azerty"], modes = ["", "full", "single"]
        for (var n = 0; n < names.length; ++n)
            for (var k = 0; k < modes.length; ++k)
                for (var m = 0; m < 4; ++m) {
                    var a = arrangement(names[n], {"languageKeys": modes[k], "stickyOn": (m & 1) !== 0,
                                                   "lastRowLetter": (m & 2) !== 0})
                    compare(Arr.narrowEnds(a), a.rows[2].keys.length === 8, names[n] + " " + modes[k] + " " + m)
                }
        verify(!Arr.narrowEnds(arrangement("azerty", {})))
        verify(!Arr.narrowEnds(arrangement("azerty", {"stickyOn": false})))
        verify(Arr.narrowEnds(arrangement("azerty", {"languageKeys": "full"})))
        verify(Arr.narrowEnds(arrangement("jcuken", {})), "the Cyrillic layout's own")
    }

    function test_stickyLetter() {
        compare(stickyKey(arrangement("qwerty", {})).letterSlot, undefined, "no language keys: signs only")
        compare(stickyKey(arrangement("qwerty", {"languageKeys": "full"})).letterSlot, 4, "the full set's 5th")
        compare(stickyKey(arrangement("azerty", {"languageKeys": "single"})).letterSlot, 0, "the Single key's")
        compare(stickyKey(arrangement("qwerty", {"languageKeys": "single", "stickyOn": false})), null)
    }

    function test_languageKeys() {
        compare(show(arrangement("qwerty", {"languageKeys": "full"})),
                "5:q w e r t y u i o p _#0 | 5:a s d f g h j k l _#1 _#2 | 5:z x c v b n m '*",
                "the sticky key to the last row")
        compare(show(arrangement("qwertz", {"languageKeys": "full"})),
                "5:q w e r t z u i o p ü#0 | 5:a s d f g h j k l ö#1 ä#2 | 5:y x c v b n m '*")
        compare(show(arrangement("qwertz", {"languageKeys": "full", "stickyOn": false, "lastRowLetter": true})),
                "5:q w e r t z u i o p ü#0 | 5:a s d f g h j k l ö#1 ä#2 | 5:y x c v b n m '#4",
                "a language key in the sticky key's place")
    }

    // With the sticky key off: one language key in the sticky key's place,
    // with its signs; on: the sticky key, as without language keys.
    function test_singleKey() {
        var single = {"languageKeys": "single", "stickyOn": false}
        compare(show(arrangement("qwerty", single)),
                "5:q w e r t y u i o p | 5:a s d f g h j k l '#0 | 5:z x c v b n m")
        compare(show(arrangement("qwertz", single)),
                "5:q w e r t z u i o p | 5:a s d f g h j k l '#0 | 5:y x c v b n m")
        compare(show(arrangement("azerty", single)),
                "5:a z e r t y u i o p | 5:q s d f g h j k l m | 5:w x c v b n '#0", "after N")
        var names = ["qwerty", "qwertz", "azerty"]
        for (var n = 0; n < names.length; ++n) {
            compare(places(arrangement(names[n], single)), places(arrangement(names[n], {})),
                    names[n] + ": the sticky key's signs")
            compare(show(arrangement(names[n], {"languageKeys": "single"})), show(arrangement(names[n], {})),
                    names[n] + ": with the sticky key, the sticky key's rows")
            compare(places(arrangement(names[n], {"languageKeys": "single"})), places(arrangement(names[n], {})))
        }
    }

    // The Left side: the sticky key and the language keys at the start of
    // their rows, the sticky key outermost; the halves keep their letters.
    function test_keysLeft() {
        var left = {"left": true}
        compare(show(arrangement("qwerty", left)),
                "5:q w e r t y u i o p | 6:'* a s d f g h j k l | 5:z x c v b n m")
        compare(show(arrangement("azerty", left)),
                "5:a z e r t y u i o p | 5:q s d f g h j k l m | 6:'* w x c v b n", "before W")
        compare(show(arrangement("qwertz", {"left": true, "languageKeys": "full"})),
                "6:ü#0 q w e r t z u i o p | 7:ö#1 ä#2 a s d f g h j k l | 6:'* y x c v b n m")
        compare(show(arrangement("qwertz", {"left": true, "languageKeys": "full", "stickyOn": false,
                                            "lastRowLetter": true})),
                "6:ü#0 q w e r t z u i o p | 7:ö#1 ä#2 a s d f g h j k l | 6:'#4 y x c v b n m")
        compare(show(arrangement("qwerty", {"left": true, "languageKeys": "single", "stickyOn": false})),
                "5:q w e r t y u i o p | 6:'#0 a s d f g h j k l | 5:z x c v b n m")
        compare(show(arrangement("qwerty", {"left": true, "languageKeys": "single"})),
                show(arrangement("qwerty", left)), "the sticky key, offering the letter")
        var numbers = arrangement("qwerty", {"left": true, "numberRow": true, "languageKeys": "full"})
        compare(show(numbers).split(" ")[0], "N[%#31234567890]", "the number row's language key too")
        compare(numbers.numbersSplit, 6)
        compare(show(arrangement("jcuken", left)), show(arrangement("jcuken", {})), "other scripts: Jolla's keys")
        var none = {"stickyOn": false}
        compare(show(arrangement("azerty", {"left": true, "stickyOn": false})), show(arrangement("azerty", none)),
                "AZERTY's ç stays after N")
    }

    function test_numberRow() {
        var a = arrangement("qwerty", {"numberRow": true})
        compare(show(a), "N[1234567890] 5:q w e r t y u i o p | 5:a s d f g h j k l '* | 5:z x c v b n m")
        compare(a.rows[0].keys[0].y, arrangement("qwerty", {}).rows[0].keys[0].y2,
                "the second page's first row moves to the first")
        compare(a.rows[0].keys[0].y2, Arr.freeRow.split(" ")[0])
        compare(show(arrangement("qwerty", {"numberRow": true, "languageKeys": "full"})),
                "N[1234567890%#3] 5:q w e r t y u i o p _#0 | 5:a s d f g h j k l _#1 _#2 | 5:z x c v b n m '*",
                "a key above the top row's language key")
    }

    // The symbol pages' signs: "y" (first page) or "y2" per row, joined.
    function signs(a, field) {
        var rows = []
        for (var r = 0; r < a.rows.length; ++r) {
            var s = ""
            for (var i = 0; i < a.rows[r].keys.length; ++i)
                s += a.rows[r].keys[i][field] || "_"
            rows.push(s)
        }
        return rows.join(" ")
    }

    // Each place's signs on both pages and their shrinking, number row first.
    function places(a) {
        var rows = [a.numbers || []], out = []
        for (var r = 0; r < a.rows.length; ++r)
            rows.push(a.rows[r].keys)
        for (r = 0; r < rows.length; ++r) {
            var s = ""
            for (var i = 0; i < rows[r].length; ++i)
                s += (rows[r][i].y || "_") + (rows[r][i].y2 || "_") + (rows[r][i].fit ? "*" : "")
            out.push(s)
        }
        return out.join(" ")
    }

    function test_symbolPages_data() {
        var data = []
        var names = ["qwerty", "qwertz", "azerty"], modes = ["", "full", "single"]
        for (var n = 0; n < names.length; ++n)
            for (var k = 0; k < modes.length; ++k)
                for (var m = 0; m < 16; ++m)
                    data.push({"tag": names[n] + " " + modes[k] + " " + m, "name": names[n],
                               "changes": {"languageKeys": modes[k], "stickyOn": (m & 1) !== 0,
                                           "numberRow": (m & 2) !== 0, "lastRowLetter": (m & 4) !== 0,
                                           "left": (m & 8) !== 0}})
        return data
    }

    function test_symbolPages(data) {
        var a = arrangement(data.name, data.changes)
        var shown = {}, all = []
        var numbers = a.numbers || []
        for (var i = 0; i < numbers.length; ++i)
            all.push(numbers[i].y)
        var fields = ["y", "y2"]
        for (var f = 0; f < 2; ++f)
            for (var r = 0; r < a.rows.length; ++r)
                for (i = 0; i < a.rows[r].keys.length; ++i)
                    all.push(a.rows[r].keys[i][fields[f]])
        for (i = 0; i < all.length; ++i) {
            verify(!!all[i], "every key a sign")
            verify(!shown[all[i]], all[i] + " shown once")
            shown[all[i]] = true
        }
        var page = signs(a, "y").split(" ")
        compare(page[1].slice(-2), "!?", "! ? end the second row")
        if (a.rows[2].keys.length === 8 && data.changes.languageKeys === "full")
            verify(page[1].indexOf("*\u00f7") === 0 && page[2].slice(-4) === "'\";:", "quotes together")
        var right = {}
        for (var p in data.changes)
            right[p] = data.changes[p]
        right.left = false
        compare(places(a), places(arrangement(data.name, right)), "the same pages on either side")
        if (data.changes.numberRow)
            return
        var pad = a.numpad.rows.join("") + a.numpad.bottom
        var first = page.join("")
        for (i = 0; i < first.length; ++i)
            verify(pad.indexOf(first.charAt(i)) >= 0, first.charAt(i) + " on the numpad")
        compare(a.numpad.rows[0].slice(-1) + a.numpad.rows[1].slice(-1), "!?", "right of the digits")
        if (data.changes.languageKeys !== "full")
            compare(a.numpad, Arr.numpad, "without language keys: as before")
    }

    function test_symbolPagesWithLanguageKeys() {
        var qwertz = arrangement("qwertz", {"languageKeys": "full"})
        compare(signs(qwertz, "y"), "1234567890% *\u00f7#+-=()~!? @&/\\'\";:", "\" after ', \u00f7 after *")
        compare(qwertz.numpad, {"rows": ["%()~;:123!", "\u00f7*#+-=456?", "@&/\\\"789"], "bottom": "'0", "units": 11})
        var qwerty = arrangement("qwerty", {"languageKeys": "full"})
        compare(signs(qwerty, "y"), signs(qwertz, "y"))
        compare(signs(qwerty, "y2"), "€£$¥₹…<>[]‰ \u0060^|_§{}°·¡¿ «»–“”„×¤", "Y, C and the sticky key give way")
        compare(signs(arrangement("azerty", {"languageKeys": "full", "stickyOn": false}), "y"), signs(qwertz, "y"),
                "a language key's sign gives way in the last row")
        var noRoom = arrangement("qwerty", {"languageKeys": "full", "stickyOn": false})
        compare(signs(noRoom, "y"), "1234567890% *#+-=()~\"!? @&/\\';:", "no room in the last row: as before")
        compare(noRoom.numpad.rows, ["%()~;:123!", "\"*#+-=456?", "@&/\\\u00a4789"], "a spare sign fills row 3")
    }

    function test_otherScripts() {
        var uk = arrangement("jcuken", {"variant": "uk", "switchTo": "ru"})
        compare(show(uk), "6:й ц у к е н г ш щ з х ї | 6:ф і в а п р о л д ж є РУС | 6:я ч с м и т ь б ю")
        compare(uk.bottomSign, "'", "the bottom row's extra key")
        compare(uk.rows[1].keys[11].switchTo, "ru")
        compare(uk.script, "Cyrl")
        compare(uk.name, "ЙЦУКЕН")
        var bg = arrangement("jcuken", {"variant": "bg", "switchTo": "ru"})
        compare(show(bg), "5:я в е р т ъ у и о п ч | 5:а с д ф г х й к л ш щ РУС | 5:з ь ц ж б н м ю",
                "Bulgarian: ЯВЕРТЪ, the switch key a 12th in row 2")
        compare(bg.name, "ЯВЕРТЪ", "its own name: own learned slips, the spacebar's label")
        compare(bg.bottomSign, "-")
        compare(show(arrangement("jcuken", {"variant": "bg"})), "5:я в е р т ъ у и о п ч | 5:а с д ф г х й к л ш щ | 5:з ь ц ж б н м ю",
                "Bulgarian alone: no switch key")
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
        compare(Arr.switchable("jcuken", ["bg", "ru", "uk"]), ["bg", "ru", "uk"])
        compare(Arr.variantOf("jcuken", "uk"), "uk")
        compare(Arr.variantOf("jcuken", "bg"), "bg")
        compare(Arr.variantOf("jcuken", "ru"), "", "Russian: the arrangement's own rows")
        compare(Arr.variantOf("qwerty", "uk"), "")
        // The rows shown: the switch key's, or the settings' fixed choice.
        compare(Arr.keySets("jcuken"), ["ru", "uk", "bg"])
        compare(Arr.keySets("greek"), [])
        compare(Arr.keysShown("jcuken", ["ru", "uk"], "", "", ""), {"language": "ru", "switchTo": "uk"})
        compare(Arr.keysShown("jcuken", ["ru", "uk"], "", "uk", ""), {"language": "uk", "switchTo": "ru"}, "the key's tap")
        compare(Arr.keysShown("jcuken", ["ru", "uk"], "", "bg", "uk"), {"language": "uk", "switchTo": "ru"}, "a tap on a language now off")
        compare(Arr.keysShown("jcuken", ["bg"], "", "ru", ""), {"language": "bg", "switchTo": ""}, "one language: its rows, no key")
        compare(Arr.keysShown("jcuken", [], "", "", ""), {"language": "ru", "switchTo": "uk"}, "none on: all rows")
        compare(Arr.keysShown("jcuken", [], "", "bg", ""), {"language": "bg", "switchTo": "ru"})
        compare(Arr.keysShown("jcuken", ["ru", "uk"], "bg", "uk", ""), {"language": "bg", "switchTo": ""}, "fixed: no key")
        compare(Arr.keysShown("jcuken", [], "uk", "", ""), {"language": "uk", "switchTo": ""})
        compare(Arr.keysShown("jcuken", ["ru"], "xx", "", ""), {"language": "ru", "switchTo": ""}, "an unknown choice")
        compare(Arr.keysShown("greek", ["el"], "", "", ""), {"language": "el", "switchTo": ""})
        compare(Arr.keysShown("greek", [], "", "", ""), {"language": "", "switchTo": ""})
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
        var qwerty = arrangement("qwerty", {})
        compare(Arr.menusOf(qwerty, "è", null), {"a": "èéêëęě", "A": "ÈÉÊËĘĚ", "more": "", "moreShifted": ""},
                "a language key: E's accented forms, no plain e or €")
        compare(Arr.menusOf(qwerty, "è", "àèéìòù"),
                {"a": "èé" + Arr.more, "A": "ÈÉ" + Arr.more, "more": "êëęě", "moreShifted": "ÊËĘĚ"},
                "the typing languages' forms, the others behind ›")
        compare(Arr.menusOf(qwerty, "ö", "äöüß").a, "ö" + Arr.more, "none of theirs besides its own: all behind ›")
        compare(Arr.menusOf(qwerty, "", null).a, "")
        compare(Arr.menusOf(qwerty, "ß", null).a, "", "a letter of its own: no menu")
        compare(Arr.menusOf(qwerty, "ł", null).a, "", "no other form: no menu")
        compare(Arr.menusOf(qwerty, "š", null).a, "șśš", "without ß")
        var menu = Arr.menusOf(qwerty, "è", null).a
        compare(Arr.groupStartAccent(menu, "è", "àèéìòù"), 1, "a language key: the language's next letter")
        compare(Arr.groupStartAccent(menu, "é", "àèéìòù"), 0)
        compare(Arr.groupStartAccent(Arr.menusOf(qwerty, "ü", "äöüß").a, "ü", "äöüß"), -1,
                "no other letter in the menu: the key's own")
        compare(Arr.groupStartAccent("őøöôòóõ", "ö", "äöüß"), 0, "none of the language's: the menu's first other")
        compare(Arr.groupStartAccent(menu, "è", null), 1, "no language: never the key's own")
        compare(Arr.groupStartAccent(Arr.menusOf(qwerty, "è", "àèéìòù").a, "è", "àèéìòù"), 1)
    }

    function test_digitMenus() {
        compare(Arr.digitMenu("5"), {"a": "5⁵⅕" + Arr.more, "more": "⅖⅗⅘"})
        compare(Arr.digitMenu("7"), {"a": "7⁷⅐", "more": ""})
        compare(Arr.digitMenu("x"), {"a": "", "more": ""})
        compare(Arr.numpadMenu("jcuken", "#"), {"a": "#№", "more": ""}, "the arrangement's own")
        compare(Arr.numpadMenu("jcuken", "#", "uk"), {"a": "#№", "more": ""}, "a language without its own")
        compare(Arr.numpadMenu("jcuken", "=", "bg"), {"a": "=≈", "more": ""}, "the language's rows' own")
        compare(Arr.numpadMenu("jcuken", "#", "bg"), Arr.digitMenu("#"), "no № on ЯВЕРТЪ's page")
        compare(Arr.numpadMenu("qwerty", "5"), Arr.digitMenu("5"))
        compare(Arr.evenSplit(11, 5), 5)
        compare(Arr.evenSplit(11, 6), 6)
        compare(Arr.evenSplit(10, 4), 5)
    }

    // The handlers as their names; a field's hints over free text with prediction.
    function field(changes) {
        var f = {"own": "own", "plain": "plain", "paste": "paste", "ownWithoutPrediction": false, "latinOnly": false,
                 "freeText": true, "password": false, "prediction": true}
        for (var p in changes)
            f[p] = changes[p]
        return f
    }

    function test_handlerChoice_data() {
        return [
            {"tag": "no handler of its own", "f": {"own": undefined}, "want": "paste"},
            {"tag": "free text", "f": {}, "want": "own"},
            {"tag": "password", "f": {"password": true}, "want": "plain"},
            {"tag": "e-mail or URL", "f": {"freeText": false}, "want": "plain"},
            {"tag": "prediction off", "f": {"prediction": false}, "want": "plain"},
            {"tag": "prediction off, no plain", "f": {"prediction": false, "plain": null}, "want": "paste"},
            {"tag": "password, no plain", "f": {"password": true, "plain": null}, "want": "paste"},
            {"tag": "Chinese: prediction off", "f": {"ownWithoutPrediction": true, "prediction": false}, "want": "own"},
            {"tag": "Chinese: password", "f": {"ownWithoutPrediction": true, "password": true}, "want": "plain"},
            {"tag": "Chinese: URL", "f": {"ownWithoutPrediction": true, "freeText": false}, "want": "plain"},
            {"tag": "Chinese: Latin only", "f": {"ownWithoutPrediction": true, "latinOnly": true}, "want": "plain"},
            {"tag": "Latin: the hints don't matter", "f": {"latinOnly": true}, "want": "own"}
        ]
    }

    function test_handlerChoice(data) {
        compare(HandlerChoice.choose(field(data.f)), data.want)
    }

    // latinOnly(hints): Qt::InputMethodHints.
    function test_latinOnly_data() {
        return [
            {"tag": "no hints", "hints": -1, "want": false},
            {"tag": "sensitive data", "hints": 0x2, "want": true},
            {"tag": "e-mail", "hints": 0x200000, "want": true},
            {"tag": "URL", "hints": 0x400000, "want": true},
            {"tag": "Latin only", "hints": 0x800000, "want": true},
            {"tag": "user name", "hints": 0x44, "want": true},
            {"tag": "prediction off only", "hints": 0x40, "want": false},
            {"tag": "no automatic capitals only", "hints": 0x4, "want": false}
        ]
    }

    function test_latinOnly(data) {
        compare(HandlerChoice.latinOnly(data.hints), data.want)
    }

    // Swipe paths for SwipeLoop.find(): keys 36 wide; `line` adds points
    // from the path's end to x, y; `circle` a full turn of radius r.
    function line(path, x, y) {
        var x0 = path.length ? path[path.length - 2] : x, y0 = path.length ? path[path.length - 1] : y
        var steps = Math.max(1, Math.round(Math.sqrt(Math.pow(x - x0, 2) + Math.pow(y - y0, 2)) / 5))
        for (var i = path.length ? 1 : 0; i <= steps; ++i)
            path.push(x0 + (x - x0) * i / steps, y0 + (y - y0) * i / steps)
        return path
    }
    function circle(path, r, turns) {
        var x0 = path[path.length - 2], y0 = path[path.length - 1]
        var n = Math.round(24 * turns)
        for (var i = 1; i <= n; ++i) {
            var a = Math.PI / 2 + 2 * Math.PI * i / 24
            path.push(x0 + r * Math.cos(a), y0 - r + r * Math.sin(a))
        }
        return path
    }
    function loopIn(path) {
        // As SwipeTyping.qml: checked at every point.
        for (var n = 2; n <= path.length / 2; ++n) {
            var loop = SwipeLoop.find(path.slice(0, 2 * n), 0, 36)
            if (loop)
                return loop
        }
        return null
    }

    function test_swipeLoop() {
        verify(loopIn(line(line([], 0, 50), 300, 50)) === null, "a straight swipe")
        var p = circle(line(line([], 0, 50), 100, 50), 11, 1)
        var start = line(line([], 0, 50), 100, 50).length / 2 - 1
        var loop = loopIn(p)
        verify(loop !== null, "a loop")
        verify(Math.abs(loop.from - start) <= 2, "from the loop's start " + start + ", not " + loop.from)
        verify(loopIn(circle(line(line([], 0, 50), 100, 50), 11, 0.7)) === null, "most of a turn")
        verify(loopIn(circle(line(line([], 0, 50), 100, 50), 40, 1)) === null, "a turn larger than a key")
        verify(loopIn(line(line(line([], 0, 50), 100, 50), 0, 50)) === null, "there and back (pop)")
        verify(loopIn(line(line(line(line([], 0, 50), 50, 100), 100, 50), 150, 100)) === null, "corners (zigzag)")
        verify(loopIn(line(line(line(line([], 0, 50), 100, 50), 100, 100), 0, 100)) === null, "a U")
        p = circle(line(line([], 0, 50), 100, 50), 11, 1)
        line(p, 200, 0)
        verify(SwipeLoop.find(p, 0, 36) === null, "found when it ends, not later")
        // A quick loop with few points (25 a second): it crosses its path on the way out.
        p = [0, 50, 60, 50, 100, 50, 110, 38, 98, 28, 88, 40, 104, 56, 140, 70]
        loop = loopIn(p)
        verify(loop !== null, "a coarse loop")
        compare([loop.from, loop.to], [2, 6], "from after the crossed point, found at the crossing")
        // p-o-p-u as the emulator sends it (25 a second): two turns back, no area.
        verify(loopIn([342, 601, 322, 601, 318, 601, 337, 601, 322, 601, 302, 601, 282, 601, 262, 601,
                       242, 601, 248, 611, 265, 622]) === null, "there and back twice (popular)")
        // k-i-n: up and down again with a kink at i.
        verify(loopIn([262, 648, 270, 634, 270, 614, 267, 617, 264, 637, 260, 658, 256, 678]) === null,
               "up and down (working)")
    }

    // Swipe typing in the plain handler's fields. Content types: 0 free
    // text, 1 number, 2 phone, 3 e-mail, 4 URL.
    function test_swipeAllowed_data() {
        return [
            {"tag": "search field", "type": 0, "hints": 0x40, "password": false, "want": true},
            {"tag": "no hints", "type": 0, "hints": -1, "password": false, "want": true},
            {"tag": "address bar", "type": 4, "hints": 0x400000 | 0x40 | 0x4, "password": false, "want": true},
            {"tag": "user name", "type": 0, "hints": 0x44, "password": false, "want": true},
            {"tag": "password", "type": 0, "hints": 0x40, "password": true, "want": false},
            {"tag": "hidden", "type": 0, "hints": 0x1, "password": false, "want": false},
            {"tag": "sensitive data", "type": 0, "hints": 0x2, "password": false, "want": false},
            {"tag": "e-mail hint", "type": 0, "hints": 0x200000, "password": false, "want": false},
            {"tag": "digits only", "type": 0, "hints": 0x10000, "password": false, "want": false},
            {"tag": "e-mail", "type": 3, "hints": -1, "password": false, "want": false},
            {"tag": "number", "type": 1, "hints": -1, "password": false, "want": false},
            {"tag": "phone", "type": 2, "hints": -1, "password": false, "want": false}
        ]
    }

    function test_swipeAllowed(data) {
        compare(HandlerChoice.swipeAllowed(data.type, data.hints, data.password), data.want)
    }

    // Characters as the editor's cursor steps through them, never more.
    function test_slideCharacters_data() {
        return [
            { tag: "letters", text: "abc", count: 3 },
            { tag: "pair", text: "a\uD83D\uDE00b", count: 3 },
            { tag: "mark", text: "e\u0301t", count: 2 },
            { tag: "flag", text: "\uD83C\uDDEE\uD83C\uDDF9", count: 1 },
            { tag: "two flags", text: "\uD83C\uDDEE\uD83C\uDDF9\uD83C\uDDEB\uD83C\uDDF7", count: 2 },
            { tag: "skin tone", text: "\uD83D\uDC4D\uD83C\uDFFD", count: 1 },
            { tag: "joined", text: "\uD83D\uDC69\u200D\uD83D\uDCBB", count: 1 },
            { tag: "crlf", text: "a\r\nb", count: 3 },
            { tag: "empty", text: "", count: 0 }
        ]
    }
    function test_slideCharacters(data) {
        compare(Slide.characters(data.text), data.count)
    }

    function test_slideNumbers() {
        compare(Slide.gain(0), 1, "slow: one per half key")
        compare(Slide.gain(Slide.slowSpeed), 1)
        compare(Slide.gain(5), 2, "half way")
        compare(Slide.gain(Slide.quickSpeed), Slide.maxGain)
        compare(Slide.gain(50), Slide.maxGain, "capped")
        compare(Slide.whole(2.7), 2)
        compare(Slide.whole(-2.7), -2, "towards zero: the rest waits")
        compare(Slide.edgeRate(0), Slide.minRate, "a drifting finger: the slowest")
        compare(Slide.edgeRate(2), 4, "2 keys a second: 4 characters")
        compare(Slide.edgeRate(3), 6 * Slide.gain(3), "the slide's rate, with its gain")
        compare(Slide.edgeRate(20), Slide.maxRate, "capped")
        compare(Slide.edgeInterval(20), 1000 / Slide.maxRate)
        compare(Slide.smoothSpeed(4, 1, 0), 4, "no time: unchanged")
        compare(Slide.smoothSpeed(0, 1, 50), 10, "1 key in 50 ms (20 a second), half taken")
        compare(Slide.smoothSpeed(0, -1, 50), 10, "either way")
    }

    // A multi-line editor as maliit shows it: only the cursor's paragraph,
    // each key's report one `delay` after the last; a key past the text's
    // ends changes nothing (`strays`).
    QtObject {
        id: editor
        property string surroundingText
        property int cursorPosition
        property bool surroundingTextValid: true
        property bool hasSelection: false
        property var paragraphs: [""]
        property int line: 0
        property int at: 0
        property int strays: 0
        property var reports: []
        function open(texts, l, c) {
            reports = []
            paragraphs = texts
            line = l
            at = c
            strays = 0
            show([texts[l], c])
        }
        function show(r) {
            surroundingText = r[0]
            cursorPosition = r[1]
        }
        function key(way) {
            if (way < 0 ? at > 0 : at < paragraphs[line].length) {
                at += way
            } else if (way < 0 ? line > 0 : line < paragraphs.length - 1) {
                line += way
                at = way < 0 ? paragraphs[line].length : 0
            } else {
                ++strays
            }
            reports = reports.concat([[paragraphs[line], at]])
        }
    }
    Timer {
        id: reporter
        interval: 5
        repeat: true
        running: editor.reports.length > 0
        onTriggered: {
            var next = editor.reports[0]
            editor.reports = editor.reports.slice(1)
            editor.show(next)
        }
    }
    CursorRoom {
        id: room
        field: editor
        reportTime: 80
        onArrow: editor.key(way)
    }
    SignalSpy {
        id: readySpy
        target: room
        signalName: "ready"
    }

    // `count` characters `way`, waiting as the slide does; how many moved.
    function slide(way, count) {
        var moved = 0
        for (var i = 0; i < count; ++i) {
            var result = room.move(way)
            for (var waits = 0; result === "wait"; ++waits) {
                verify(waits < 5, "waits forever")
                readySpy.clear()
                readySpy.wait(1000)
                result = room.move(way)
            }
            if (result === "end")
                break
            ++moved
        }
        return moved
    }

    function test_cursorRoom_paragraphs() {
        editor.open(["ab", "", "cdef"], 0, 1)
        room.begin()
        slide(1, 4)   // b, the empty line, cdef's start, c
        compare([editor.line, editor.at], [2, 1], "a burst crosses two ends")
        slide(1, 20)
        compare([editor.line, editor.at, editor.strays], [2, 4, 1], "the text's end: one key past it")
        slide(-1, 2)
        slide(1, 20)
        compare([editor.line, editor.at, editor.strays], [2, 4, 1], "back and forth: the end is known")
        slide(-1, 6)
        slide(1, 20)
        compare([editor.line, editor.at, editor.strays], [2, 4, 1], "also after another paragraph")
        slide(-1, 40)
        compare([editor.line, editor.at, editor.strays], [0, 0, 2], "the text's start")
    }

    // The probe's answer is a report after it, not one of an earlier move or
    // an unchanged one (the commit's).
    function test_cursorRoom_lateReports() {
        editor.open(["abcdefghij"], 0, 0)
        room.begin()
        for (var i = 0; i < 10; ++i)
            compare(room.move(1), "moved")
        compare(room.move(1), "wait", "ten reports to come")
        slide(1, 5)
        compare([editor.at, editor.strays], [10, 1])
        editor.open(["I am", "here"], 0, 4)
        room.begin()
        reporter.interval = 60
        compare(room.move(1), "moved")
        editor.cursorPositionChanged()
        wait(30)
        compare(room.move(1), "wait", "unchanged: no answer yet")
        reporter.interval = 5
        slide(1, 2)
        compare([editor.line, editor.at], [1, 2])
    }

    // Back and forth before any report: the count matches what the field
    // shows, but its reports are still to come.
    function test_cursorRoom_backAndForth() {
        editor.open(["abcd", "ef"], 0, 0)
        room.begin()
        reporter.interval = 40
        room.move(1)
        room.move(-1)
        compare(room.move(-1), "wait")
        slide(-1, 3)
        compare([editor.line, editor.at, editor.strays, room._paragraph], [0, 0, 1, 0])
        reporter.interval = 5
        slide(1, 5)
        compare([editor.line, editor.at, editor.strays], [1, 0, 1])
        tryCompare(room, "_paragraph", 1)
    }

    // The first key only drops the selection, at its end that way.
    function test_cursorRoom_selection() {
        editor.open(["hello"], 0, 5)
        editor.hasSelection = true
        room.begin()
        room.move(-1)
        editor.reports = []
        editor.at = 0   // all of it was selected
        editor.show(["hello", 0])
        editor.hasSelection = false
        slide(-1, 6)
        compare([editor.at, editor.strays], [0, 1])
    }

    // A report after the time given: the paragraph was not the last.
    function test_cursorRoom_slowReport() {
        editor.open(["ab", "cd"], 0, 2)
        room.begin()
        reporter.interval = 150
        compare(room.move(1), "moved")
        readySpy.clear()
        readySpy.wait(1000)
        compare(room.move(1), "end")
        tryCompare(editor, "surroundingText", "cd")
        wait(1)
        reporter.interval = 5
        compare(slide(1, 1), 1)
        compare([editor.line, editor.at], [1, 1])
        slide(-1, 2)
        compare(slide(1, 2), 2, "nor is it later")
        compare([editor.line, editor.at], [1, 1])
    }

    function test_cursorRoom_otherFields() {
        // The app changed the text (here it took two characters away).
        editor.open(["abcd"], 0, 4)
        room.begin()
        editor.open(["ab"], 0, 2)
        compare(slide(-1, 10), 5)
        compare([editor.at, editor.strays], [0, 3], "two too many, and the probe")
        editor.open(["abcdef"], 0, 2)
        room.begin()
        editor.open(["abcdef"], 0, 6)
        slide(-1, 10)
        compare([editor.at, editor.strays], [0, 1], "counted again")
        // No text reported: without limit.
        editor.open([""], 0, 0)
        editor.surroundingTextValid = false
        room.begin()
        compare(slide(1, 7), 7)
        editor.surroundingTextValid = true
        room.stop()
    }

    QtObject {
        id: focused
        property bool hiddenText: false
        property var extensions: ({})
        signal focusTargetChanged(bool activeEditor)
        function hints(h) { extensions = {"maliit-inputmethod-hints": h} }
    }
    FieldKind {
        id: fieldKind
        field: focused
        settleTime: 30
    }

    // The focus comes first, then the new field's own state.
    function test_fieldKind() {
        function go(hidden) {
            focused.focusTargetChanged(true)
            wait(5)
            focused.hiddenText = hidden
            focused.hints(hidden ? 0x1 : 0)
        }
        go(false)
        wait(50)
        verify(!fieldKind.password && !fieldKind.latinOnly, "free text")
        go(true)
        verify(fieldKind.password, "a password, at once")
        wait(50)
        focused.hiddenText = false
        focused.hints(0)
        verify(fieldKind.password, "shown: still one")
        focused.hiddenText = true
        go(false)
        verify(!fieldKind.password, "free text after it")
        wait(50)
        verify(!fieldKind.password, "and later")
        focused.hints(0x200000)
        verify(fieldKind.latinOnly && !fieldKind.password, "e-mail")
        focused.hints(0)
        focused.hiddenText = true
        focused.hiddenText = false
        verify(fieldKind.password, "a password set later, then shown")
        go(true)
        focused.hiddenText = false
        focused.hints(0)
        wait(50)
        verify(fieldKind.password, "shown right after the focus")
    }

    QtObject {
        id: jollaArea
        signal pressed(var touchPoints)
        signal updated(var touchPoints)
        signal released(var touchPoints)
        signal canceled(var touchPoints)
    }
    QtObject {
        id: jollaPager
        property bool moving: false
        property bool interactive: true
    }
    KeyTouches {
        id: keyTouches
        property string log: ""
        function add(what, points) {
            log += what
            for (var i = 0; i < points.length; ++i)
                log += points[i].pointId
        }
        area: jollaArea
        pager: jollaPager
        onPressed: add("p", points)
        onUpdated: add("u", points)
        onReleased: add(canceled ? "c" : "r", points)
    }

    QtObject {
        id: guardArea
        signal pressed(var touchPoints)
        signal updated(var touchPoints)
        signal released(var touchPoints)
        signal canceled(var touchPoints)
    }
    QtObject {
        id: guardPager
        property bool moving: false
        property bool interactive: true
    }
    RolloverGuard {
        id: rolloverGuard
        area: guardArea
        pager: guardPager
    }

    // Two fingers down (the next key before the last one lifts): no layout
    // swipe until both have lifted. Jolla's keyboard follows the fingers as
    // one mouse and would take a touch from the keys.
    function test_rolloverGuard() {
        var a = [{ "pointId": 0 }], b = [{ "pointId": 1 }]
        guardArea.pressed(a)
        verify(guardPager.interactive, "one finger may swipe")
        guardArea.pressed(b)
        verify(!guardPager.interactive, "two fingers: no swipe")
        guardArea.released(a)
        verify(!guardPager.interactive, "one of the two still down")
        guardPager.interactive = true   // Jolla's handleReleased(): its own points are gone
        verify(!guardPager.interactive, "not before the last finger lifts")
        guardArea.released(b)
        verify(guardPager.interactive, "all lifted: swipes again")

        guardArea.pressed(a)
        guardArea.pressed(b)
        guardArea.released(b)
        guardArea.pressed(b)            // a third key rolls on
        guardArea.released(a)
        verify(!guardPager.interactive)
        guardArea.canceled(b)
        verify(guardPager.interactive, "a cancelled touch counts as lifted")

        guardArea.pressed(a)            // a real swipe takes the finger: no release follows
        guardPager.moving = true
        guardPager.moving = false
        guardArea.pressed(b)
        verify(guardPager.interactive, "the swiped finger doesn't count")
        guardArea.released(b)
        guardArea.updated(a)            // its next touch, reported without a press
        guardArea.released(a)
        verify(guardPager.interactive)

        rolloverGuard.active = false    // another layout is shown
        guardArea.pressed(a)
        guardArea.pressed(b)
        verify(guardPager.interactive, "not this layout's touches")
        guardArea.released(a)
        guardArea.released(b)
        rolloverGuard.active = true

        guardArea.pressed(a)
        guardArea.pressed(b)
        rolloverGuard.reset()           // the keyboard closed with fingers down
        verify(guardPager.interactive, "reset: swipes again")

        guardArea.pressed(a)            // another owner turns it off (a space cursor slide)
        guardPager.interactive = false
        guardArea.released(a)
        verify(!guardPager.interactive, "only undoes what it did")
        rolloverGuard.reset()
        rolloverGuard.active = false
        rolloverGuard.active = true
        verify(!guardPager.interactive, "reset and hiding leave the other owner's value")
        guardPager.interactive = true

        guardArea.pressed(a)
        guardArea.pressed(b)
        rolloverGuard.active = false    // another layout shown with two fingers down
        verify(guardPager.interactive, "handed back at once")
        guardArea.released(a)
        guardArea.released(b)
        rolloverGuard.active = true
    }

    QtObject {
        id: gateArea
        signal pressed(var touchPoints)
        signal updated(var touchPoints)
        signal released(var touchPoints)
        signal canceled(var touchPoints)
    }
    QtObject {
        id: gatePager
        property bool moving: false
        property bool dragging: false
        property bool interactive: true
    }
    SwipeGate {
        id: swipeGate
        area: gateArea
        pager: gatePager
        distance: 100
        quietTime: 30000   // never on its own: quiet comes from _tick() below
    }

    function pt(id, x, y) {
        return [{ "pointId": id, "x": x, "y": y }]
    }
    function quiet() {
        swipeGate._tick()
        swipeGate._tick()
        swipeGate._tick()
    }
    // Finger `id` from (x0, y) to (x1, y) in steps of `step`.
    function glide(id, x0, x1, y, step) {
        for (var x = x0 + step; step > 0 ? x <= x1 : x >= x1; x += step)
            gateArea.updated(pt(id, x, y))
    }

    // The layouts follow a finger only after it has earned the swipe: alone,
    // after a pause, about a key sideways, no jump. Jolla's keyboard reads its
    // drag threshold on every move, so the gate opening hands it the touch.
    function test_swipeGate() {
        verify(!swipeGate.open, "closed at rest")

        // a deliberate swipe
        gateArea.pressed(pt(0, 200, 50))
        gateArea.updated(pt(0, 240, 50))
        gateArea.updated(pt(0, 280, 50))
        verify(!swipeGate.open, "not far enough")
        gateArea.updated(pt(0, 305, 50))
        verify(swipeGate.open, "a key sideways: open")
        gatePager.dragging = true
        gatePager.moving = true
        gatePager.dragging = false
        verify(!swipeGate.open, "closed when the swipe's finger lifts")
        gatePager.moving = false

        // a second swipe at once
        gateArea.pressed(pt(0, 200, 50))
        glide(0, 200, 320, 50, 40)
        verify(swipeGate.open, "a swipe is not typing")
        gateArea.released(pt(0, 320, 50))
        verify(!swipeGate.open, "closed at release")

        // a tap that skids
        quiet()
        gateArea.pressed(pt(0, 100, 50))
        gateArea.updated(pt(0, 130, 50))
        gateArea.updated(pt(0, 160, 50))
        verify(!swipeGate.open, "a skid is no swipe")
        gateArea.released(pt(0, 160, 50))
        verify(!swipeGate.open)

        // a burst of keys
        gateArea.pressed(pt(0, 100, 50))
        gateArea.released(pt(0, 100, 50))
        gateArea.pressed(pt(1, 300, 50))
        glide(1, 300, 460, 50, 40)
        verify(!swipeGate.open, "typing: not quiet")
        gateArea.released(pt(1, 460, 50))

        // one late tick is not a pause
        swipeGate._tick()
        gateArea.pressed(pt(0, 100, 50))
        glide(0, 100, 260, 50, 40)
        verify(!swipeGate.open, "a stall's single tick is not a pause")
        gateArea.released(pt(0, 260, 50))
        quiet()
        gateArea.pressed(pt(0, 100, 50))
        glide(0, 100, 260, 50, 40)
        verify(swipeGate.open, "after a pause the same touch swipes")
        gateArea.released(pt(0, 260, 50))

        // rollover: two fingers down
        quiet()
        gateArea.pressed(pt(0, 100, 50))
        gateArea.pressed(pt(1, 300, 50))
        glide(0, 100, 260, 50, 40)
        verify(!swipeGate.open, "two fingers: no swipe")
        gateArea.released(pt(1, 300, 50))
        glide(0, 260, 420, 50, 40)
        verify(!swipeGate.open, "never alone")
        gateArea.released(pt(0, 420, 50))

        // a second finger later
        quiet()
        gateArea.pressed(pt(0, 100, 50))
        gateArea.updated(pt(0, 150, 50))
        gateArea.pressed(pt(1, 300, 50))
        gateArea.released(pt(1, 300, 50))
        glide(0, 150, 300, 50, 50)
        verify(!swipeGate.open, "a second finger landed")
        gateArea.released(pt(0, 300, 50))

        // a jump: two taps read as one touch
        quiet()
        gateArea.pressed(pt(0, 100, 50))
        gateArea.updated(pt(0, 250, 50))
        gateArea.updated(pt(0, 255, 50))
        gateArea.updated(pt(0, 262, 50))
        verify(!swipeGate.open, "two taps read as one touch")
        gateArea.released(pt(0, 262, 50))

        // not sideways enough
        quiet()
        gateArea.pressed(pt(0, 100, 10))
        gateArea.updated(pt(0, 130, 30))
        gateArea.updated(pt(0, 160, 50))
        gateArea.updated(pt(0, 190, 70))
        gateArea.updated(pt(0, 210, 90))
        verify(!swipeGate.open, "as much down as sideways")
        gateArea.updated(pt(0, 240, 90))
        gateArea.updated(pt(0, 270, 90))
        gateArea.updated(pt(0, 300, 90))
        verify(swipeGate.open, "twice as far sideways")
        gateArea.released(pt(0, 300, 90))

        // another layout is shown
        swipeGate.active = false
        quiet()
        gateArea.pressed(pt(0, 100, 50))
        glide(0, 100, 300, 50, 40)
        verify(!swipeGate.open, "not this layout's touches")
        gateArea.released(pt(0, 300, 50))
        swipeGate.active = true

        // reset
        quiet()
        gateArea.pressed(pt(0, 200, 50))
        glide(0, 200, 320, 50, 40)
        verify(swipeGate.open)
        swipeGate.reset()
        verify(!swipeGate.open, "reset closes it")

        // the next touch of a finger a swipe took: KeyTouches makes up its press
        quiet()
        gateArea.pressed(pt(0, 200, 50))
        glide(0, 200, 320, 50, 40)
        verify(swipeGate.open)
        gatePager.dragging = true
        gatePager.moving = true
        gatePager.dragging = false
        gatePager.moving = false
        verify(!swipeGate.open)
        gateArea.updated(pt(0, 200, 50))
        glide(0, 200, 320, 50, 40)
        verify(swipeGate.open, "the taken finger's next touch may swipe")
        gateArea.released(pt(0, 320, 50))
        verify(!swipeGate.open)

        // another layout shown and back keeps the record of the taken finger
        quiet()
        gateArea.pressed(pt(0, 200, 50))
        glide(0, 200, 320, 50, 40)
        verify(swipeGate.open)
        gatePager.dragging = true
        gatePager.moving = true
        gatePager.dragging = false
        gatePager.moving = false
        swipeGate.active = false        // swiped to the next layout and back
        swipeGate.active = true
        gateArea.updated(pt(0, 200, 50))
        glide(0, 200, 320, 50, 40)
        verify(swipeGate.open, "the taken finger's next touch may swipe after a layout change")
        gateArea.released(pt(0, 320, 50))
        verify(!swipeGate.open)

        // a finger that landed alone, but not as the only one since the pause
        quiet()
        gateArea.pressed(pt(0, 100, 50))
        quiet()
        gateArea.pressed(pt(1, 300, 50))
        glide(1, 300, 460, 50, 40)
        verify(!swipeGate.open, "not alone: another finger is down")
        gateArea.released(pt(1, 460, 50))
        gateArea.released(pt(0, 100, 50))

        // a release is typing too
        quiet()
        gateArea.pressed(pt(0, 100, 50))
        quiet()
        gateArea.released(pt(0, 100, 50))
        gateArea.pressed(pt(0, 100, 50))
        glide(0, 100, 260, 50, 40)
        verify(!swipeGate.open, "a press right after a release is not quiet")
        gateArea.released(pt(0, 260, 50))

        // another layout shown closes an open gate
        quiet()
        gateArea.pressed(pt(0, 200, 50))
        glide(0, 200, 320, 50, 40)
        verify(swipeGate.open)
        swipeGate.active = false
        verify(!swipeGate.open, "hidden: closed")
        gateArea.released(pt(0, 320, 50))
        swipeGate.active = true

        // touches while the layouts follow a finger belong to that swipe
        quiet()
        gateArea.pressed(pt(0, 200, 50))
        glide(0, 200, 320, 50, 40)
        verify(swipeGate.open)
        gatePager.moving = true
        gatePager.dragging = true
        gateArea.pressed(pt(1, 100, 50))
        verify(swipeGate.open, "a press while dragging leaves the swipe alone")
        gateArea.released(pt(1, 100, 50))
        verify(swipeGate.open, "a release while dragging leaves the swipe alone")
        gatePager.dragging = false
        gatePager.moving = false
        verify(!swipeGate.open, "closed when the swipe's finger lifts")
        swipeGate.reset()
    }

    // After a layout swipe Jolla's area reports no press for the finger's
    // next touch.
    function test_keyTouches() {
        var a = [{ "pointId": 0 }], b = [{ "pointId": 1 }]
        function log() {
            var l = keyTouches.log
            keyTouches.log = ""
            return l
        }
        function swipe() {   // takes the touches
            jollaPager.moving = true
            jollaPager.moving = false
        }
        jollaArea.pressed(a)
        jollaArea.updated(a)
        jollaArea.released(a)
        compare(log(), "p0u0r0", "passed on")
        jollaArea.pressed(a)
        swipe()
        log()
        jollaArea.updated(a)
        jollaArea.updated(a)
        jollaArea.canceled(a)
        compare(log(), "p0u0u0c0", "the next touch: pressed where first seen")
        jollaArea.pressed(a)
        swipe()
        jollaArea.released(a)   // a tap
        jollaArea.pressed(a)
        jollaArea.updated(a)
        jollaArea.released(a)
        compare(log(), "p0r0p0u0r0", "a press of its own")
        swipe()   // no finger: the layout menu
        jollaArea.pressed(a)
        jollaArea.updated(a)
        compare(log(), "p0u0")
        jollaPager.moving = true
        jollaArea.pressed(b)   // another finger while it moves
        jollaArea.released(b)
        jollaPager.moving = false
        log()
        jollaArea.updated(a)
        compare(log(), "p0u0", "still the first finger's")
        jollaArea.released(a)
        jollaArea.pressed(a)
        jollaPager.moving = true
        jollaArea.updated(a)   // a second swipe while it moves, taken too
        jollaPager.moving = false
        log()
        jollaArea.updated(a)
        compare(log(), "p0u0", "the touch after two swipes")
        jollaPager.interactive = false   // a drag has claimed the touch
        swipe()
        jollaArea.updated(a)
        compare(log(), "u0", "it stays the drag's")
        jollaPager.interactive = true
        jollaArea.released(a)
    }

    // The text editing panel's keys (edit/editkeys.js): each action's key
    // events, with Shift while selecting. Text start and end send the line's
    // key after Ctrl's: a one-line TextInput takes no Ctrl+Home or Ctrl+End.
    function test_editKeys() {
        var shift = Qt.ShiftModifier, ctrl = Qt.ControlModifier
        var moves = [["left", [[Qt.Key_Left, 0]]], ["right", [[Qt.Key_Right, 0]]], ["up", [[Qt.Key_Up, 0]]],
                     ["down", [[Qt.Key_Down, 0]]], ["lineStart", [[Qt.Key_Home, 0]]], ["lineEnd", [[Qt.Key_End, 0]]],
                     ["textStart", [[Qt.Key_Home, ctrl], [Qt.Key_Home, 0]]],
                     ["textEnd", [[Qt.Key_End, ctrl], [Qt.Key_End, 0]]]]
        for (var i = 0; i < moves.length; ++i) {
            var m = moves[i]
            var plain = [], selecting = []
            for (var j = 0; j < m[1].length; ++j) {
                plain.push({"key": m[1][j][0], "modifiers": m[1][j][1]})
                selecting.push({"key": m[1][j][0], "modifiers": m[1][j][1] | shift})
            }
            compare(EditKeys.keysFor(m[0], false), plain, m[0])
            compare(EditKeys.keysFor(m[0], true), selecting, m[0] + " selecting")
            verify(EditKeys.isMove(m[0]))
        }
        var others = [["selectAll", Qt.Key_A, ctrl], ["copy", Qt.Key_C, ctrl], ["cut", Qt.Key_X, ctrl],
                      ["delete", Qt.Key_Delete, 0]]
        for (i = 0; i < others.length; ++i) {
            var o = others[i]
            compare(EditKeys.keysFor(o[0], false), [{"key": o[1], "modifiers": o[2]}], o[0])
            compare(EditKeys.keysFor(o[0], true), [{"key": o[1], "modifiers": o[2]}], o[0] + ": no Shift")
            verify(!EditKeys.isMove(o[0]))
        }
        compare(EditKeys.keysFor("select", false), [], "Select sends nothing")
        compare(EditKeys.keysFor("paste", false), [], "Paste goes through the handler")
        compare(EditKeys.keysFor("undo", false), [], "no undo")
        compare(EditKeys.keysFor("nothing", true), [])
        // Not the handlers' back channel for removing a suggestion.
        verify((EditKeys.keysFor("delete", false)[0].modifiers & 0x80000000) === 0)
    }

    // Android apps take no cursor keys: Delete is a commit there.
    function test_editAndroid() {
        compare(EditKeys.androidCommit("delete"), {"text": "", "start": 0, "length": 1}, "deletes after the cursor")
        var none = ["left", "right", "up", "down", "lineStart", "lineEnd", "textStart", "textEnd",
                    "select", "selectAll", "copy", "cut", "paste"]
        for (var i = 0; i < none.length; ++i)
            compare(EditKeys.androidCommit(none[i]), null, none[i])
    }

    function test_editEnabled() {
        var plain = {"android": false, "hasSelection": false, "hidden": false, "pasteEnabled": true}
        var cursor = ["left", "right", "up", "down", "lineStart", "lineEnd", "textStart", "textEnd",
                      "select", "selectAll"]
        for (var i = 0; i < cursor.length; ++i) {
            verify(EditKeys.enabled(cursor[i], plain), cursor[i])
            verify(!EditKeys.enabled(cursor[i], {"android": true, "hasSelection": true, "pasteEnabled": true}),
                   cursor[i] + " in an Android app")
        }
        verify(!EditKeys.enabled("copy", plain), "nothing selected")
        verify(!EditKeys.enabled("cut", plain))
        var selected = {"android": false, "hasSelection": true, "hidden": false, "pasteEnabled": true}
        verify(EditKeys.enabled("copy", selected))
        verify(EditKeys.enabled("cut", selected))
        verify(!EditKeys.enabled("copy", {"android": false, "hasSelection": true, "hidden": true}), "a password")
        verify(!EditKeys.enabled("cut", {"android": false, "hasSelection": true, "hidden": true}))
        verify(!EditKeys.enabled("copy", {"android": true, "hasSelection": true}), "Android")
        verify(EditKeys.enabled("paste", plain))
        verify(!EditKeys.enabled("paste", {"pasteEnabled": false}), "an empty clipboard")
        verify(EditKeys.enabled("paste", {"android": true, "pasteEnabled": true}), "pasting works in Android apps")
        var live = ["delete", "backspace", "enter", "space", "keyboard"]
        for (i = 0; i < live.length; ++i) {
            verify(EditKeys.enabled(live[i], {"android": true, "hidden": true}), live[i])
            verify(EditKeys.enabled(live[i], plain), live[i])
        }
    }

    function test_editSelecting() {
        compare(EditKeys.selectingAfter("select", false), true, "Select turns it on")
        compare(EditKeys.selectingAfter("select", true), false, "and off")
        var ends = ["copy", "cut", "paste", "backspace", "delete", "space", "enter"]
        for (var i = 0; i < ends.length; ++i)
            compare(EditKeys.selectingAfter(ends[i], true), false, ends[i])
        var keeps = ["left", "right", "up", "down", "lineStart", "lineEnd", "textStart", "textEnd", "selectAll"]
        for (i = 0; i < keeps.length; ++i) {
            compare(EditKeys.selectingAfter(keeps[i], true), true, keeps[i])
            compare(EditKeys.selectingAfter(keeps[i], false), false, keeps[i])
        }
        // A selection made from the panel, before the app reports it.
        compare(EditKeys.selectionAfter("left", true, false), true, "a move while selecting")
        compare(EditKeys.selectionAfter("left", false, true), false, "a plain move drops it")
        compare(EditKeys.selectionAfter("selectAll", false, false), true)
        compare(EditKeys.selectionAfter("select", false, true), true)
        compare(EditKeys.selectionAfter("copy", false, true), true, "copied: still selected")
        compare(EditKeys.selectionAfter("copy", false, false), false)
        compare(EditKeys.selectionAfter("cut", false, true), false)
        compare(EditKeys.selectionAfter("paste", false, true), false)
        compare(EditKeys.selectionAfter("backspace", true, true), false)
    }

    // Two quick taps the touch panel reports as one touch: one finger that
    // jumps from the first key to the second between two updates. A stand-in
    // for Jolla's keyboard: keys 100 wide (q w e, a s d below them, then the
    // spacebar), the press follows the finger, a new key types another
    // finger's held letter, a release types the key, and the handler's slide
    // correction types the landing key for a slide to a neighbour in its row.
    QtObject {
        id: splitArea
        signal pressed(var touchPoints)
        signal updated(var touchPoints)
        signal released(var touchPoints)
        signal canceled(var touchPoints)
    }
    Item {
        id: splitKeyboard
        property bool moving: false
        property bool dragging: false
        property bool interactive: true
        property bool popperOpen: false   // a long press menu: the press stays
        property string deadKeyAccent: ""
        property QtObject lastPressedKey: null
        property QtObject lastInitialKey: null
        property QtObject inputHandler: QtObject { property QtObject pressedKey: null }
        property string typed: ""
        property var points: ({})
        property list<QtObject> keys: [
            QtObject { property string text: "q"; property int keyType: 1; property real x: 0; property real y: 0; property bool pressed },
            QtObject { property string text: "w"; property int keyType: 1; property real x: 100; property real y: 0; property bool pressed },
            QtObject { property string text: "e"; property int keyType: 1; property real x: 200; property real y: 0; property bool pressed },
            QtObject { property string text: "a"; property int keyType: 1; property real x: 0; property real y: 100; property bool pressed },
            QtObject { property string text: "s"; property int keyType: 1; property real x: 100; property real y: 100; property bool pressed },
            QtObject { property string text: "d"; property int keyType: 1; property real x: 200; property real y: 100; property bool pressed },
            QtObject { property string text: " "; property int keyType: 1; property real x: 0; property real y: 200; property bool pressed }
        ]
        function keyAt(x, y) {
            if (x < 0 || x >= 300 || y < 0 || y >= 300)
                return null
            return y >= 200 ? keys[6] : keys[Math.floor(y / 100) * 3 + Math.floor(x / 100)]
        }
        function triggerKey(key) {
            var initial = lastInitialKey
            var slid = initial && initial !== key && lastPressedKey === key && initial.y === key.y
                    && Math.abs(initial.x - key.x) === 100
            typed += slid ? initial.text : key.text
            inputHandler.pressedKey = null
            key.pressed = false
        }
        function releasePrevious(id) {
            for (var other in points) {
                if (Number(other) !== id && points[other]) {
                    triggerKey(points[other])
                    delete points[other]
                }
            }
        }
        function press(id, x, y) {
            var key = keyAt(x, y)
            points[id] = key
            lastPressedKey = key
            lastInitialKey = key
            releasePrevious(id)
            inputHandler.pressedKey = key
            splitArea.pressed([{ "pointId": id, "x": x, "y": y }])
        }
        function move(id, x, y) {
            var key = keyAt(x, y)
            if (points[id] !== undefined && key !== points[id] && !popperOpen) {
                inputHandler.pressedKey = null
                points[id] = key
                lastPressedKey = key
                releasePrevious(id)
                inputHandler.pressedKey = key
            }
            splitArea.updated([{ "pointId": id, "x": x, "y": y }])
        }
        function release(id, x, y) {
            if (points[id]) {
                triggerKey(points[id])
                deadKeyAccent = ""
            }
            delete points[id]
            splitArea.released([{ "pointId": id, "x": x, "y": y }])
        }
    }
    TapSplit {
        id: tapSplit
        area: splitArea
        pager: splitKeyboard
        jump: 75
        characterKey: 1
        stallLimit: 1000   // a slow test machine is no stall; see the stall case
    }

    function test_tapSplit() {
        var k = splitKeyboard
        function typed() {
            var t = k.typed
            k.typed = ""
            return t
        }

        k.press(0, 50, 50)
        k.release(0, 50, 50)
        compare(typed(), "q", "a tap")

        k.press(0, 50, 50)
        k.move(0, 250, 50)
        compare(k.typed, "q", "the first key typed at the jump")
        verify(k.inputHandler.pressedKey === k.keys[2], "the second key is the one held")
        verify(k.lastInitialKey === k.keys[2], "and the touch's landing key")
        k.release(0, 250, 50)
        compare(typed(), "qe", "both taps, in order")

        k.press(0, 50, 50)
        k.move(0, 150, 50)
        k.release(0, 150, 50)
        compare(typed(), "qw", "neighbours: the second key stays the second")

        k.press(0, 50, 50)
        k.move(0, 250, 50)
        k.move(0, 150, 50)
        k.release(0, 150, 50)
        compare(typed(), "qew", "three taps in one touch")

        k.press(0, 50, 50)
        for (var x = 70; x <= 150; x += 20)
            k.move(0, x, 50)
        k.release(0, 150, 50)
        compare(typed(), "q", "a slide to a neighbour stays one tap")

        k.press(0, 10, 50)
        k.move(0, 95, 50)
        k.release(0, 95, 50)
        compare(typed(), "q", "a jump within the key")

        k.press(0, 50, 50)
        k.move(0, 250, 250)
        k.release(0, 250, 250)
        compare(typed(), "q ", "a letter, then the spacebar")
        k.press(0, 250, 250)
        k.move(0, 250, 50)
        k.release(0, 250, 50)
        compare(typed(), "e", "not from the spacebar: it slides the cursor")

        k.press(0, 50, 50)
        k.move(0, 60, 150)
        compare(k.typed, "", "a flick down may close the keyboard: no split")
        k.release(0, 60, 150)
        compare(typed(), "a")
        k.press(0, 50, 150)
        k.move(0, 60, 50)
        k.release(0, 60, 50)
        compare(typed(), "aq", "up is a jump")

        k.press(0, 50, 50)
        tapSplit._lastTick = Date.now() - 2000   // the keyboard was stalled
        k.move(0, 250, 50)
        compare(k.typed, "", "after a stall a jump may be a slide: no split")
        k.release(0, 250, 50)
        typed()

        k.press(0, 50, 50)
        tapSplit._lastTick = Date.now() - 2000
        tapSplit._tick()   // the late tick runs first, the batched update after it
        k.move(0, 250, 50)
        compare(k.typed, "", "a late tick marks the stall for the updates that follow it")
        k.release(0, 250, 50)
        typed()
        tapSplit._stallAt = 0

        k.press(0, 50, 50)
        verify(tapSplit.ticking, "ticks while a finger is down")
        tapSplit.active = false   // a layout swipe took the touch: no release comes
        verify(!tapSplit.ticking, "hidden: no ticks")
        tapSplit.active = true
        k.release(0, 50, 50)
        typed()

        k.press(0, 50, 50)
        tapSplit._lastActivity = Date.now() - 2000
        tapSplit._tick()
        verify(!tapSplit.ticking, "a finger left alone stops the ticks")
        k.move(0, 250, 50)
        compare(k.typed, "", "the first update after that is no new tap")
        verify(tapSplit.ticking, "and ticks again")
        k.release(0, 250, 50)
        typed()
        tapSplit._stallAt = 0

        k.deadKeyAccent = "x"
        k.press(0, 50, 50)
        k.move(0, 250, 50)
        compare(k.deadKeyAccent, "", "the accent went with the first key")
        k.release(0, 250, 50)
        typed()

        k.press(0, 50, 50)
        k.popperOpen = true
        k.move(0, 250, 50)
        compare(k.typed, "", "the press stayed: a menu is open")
        k.popperOpen = false
        k.release(0, 250, 50)
        typed()

        tapSplit.active = false
        k.press(0, 50, 50)
        k.move(0, 250, 50)
        k.release(0, 250, 50)
        compare(typed(), "e", "not this layout's touches")
        tapSplit.active = true

        k.press(0, 50, 50)
        k.dragging = true
        k.move(0, 250, 50)
        k.dragging = false
        compare(k.typed, "", "the layouts follow the finger: no taps")
        k.release(0, 250, 50)
        typed()

        k.press(0, 50, 50)
        k.press(1, 150, 50)
        compare(k.typed, "q", "the second finger types the first one's key")
        k.move(1, 250, 50)
        compare(k.typed, "qw", "each finger on its own")
        k.release(1, 250, 50)
        k.release(0, 50, 50)
        compare(typed(), "qwe")

        k.press(0, 50, 50)
        k.press(1, 150, 50)
        k.move(0, 160, 50)   // the typed finger's touch jumps onto the other's key
        k.release(1, 160, 50)
        k.release(0, 160, 50)
        compare(typed(), "qw", "a finger already typed types nothing more")
    }

    // The layout hands TapSplit Jolla's keyboard: a property of its own
    // named keyboard would read itself.
    function test_tapSplitWiring() {
        var x = new XMLHttpRequest()
        x.open("GET", Qt.resolvedUrl("parrotfish/ParrotfishKeyboard.qml"), false)
        x.send()
        var text = x.responseText
        var start = text.indexOf("readonly property Item _tapSplit: TapSplit {")
        verify(start > 0, "the layout has a TapSplit")
        var block = text.slice(start, text.indexOf("\n    }\n", start))
        verify(/\n\s*pager: typeof keyboard !== "undefined" \? keyboard : null/.test(block), block)
        verify(!/\n\s*keyboard:/.test(block), "no property named keyboard: " + block)
        verify(text.indexOf("parrotfishLayout._tapSplit.reset()") > 0, "reset when the keyboard closes")
    }
}
