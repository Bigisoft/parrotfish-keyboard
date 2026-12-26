// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
import QtQuick 2.15
import QtTest 1.2
import Nemo.Configuration 1.0
import MeeGo.Connman 0.2
import Sailfish.Silica 1.0
import Parrotfish.Keyboard 1.0
import "arrangements.js" as Arr

// Every page loads and shows what dconf holds. run.sh's data: fr, uk, bg and
// el not installed (to download), a downloaded de that is not this
// release's (an update).
Item {
    id: root
    width: 540
    height: 960

    // The pages push others through pageStack; record what they push. A
    // pushed Component is created, and destroyed on pop as Silica does.
    QtObject {
        id: pageStack
        property var pushed: []
        property var created: []
        function animatorPush(url, props) { pushed = pushed.concat([String(url)]) }
        function push(page, props) {
            if (page.createObject === undefined)
                return animatorPush(page, props)
            var o = page.createObject(root, props || {})
            created = created.concat([o])
            return o
        }
        function pop() {
            var o = created[created.length - 1]
            created = created.slice(0, -1)
            if (o)
                o.destroy()
        }
    }

    TestCase {
        name: "Settings"
        when: windowShown

        function load(file, props) {
            var c = Qt.createComponent(file)
            verify(c.status === Component.Ready, file + ": " + c.errorString())
            var o = c.createObject(root, props || {})
            verify(o !== null, file)
            return o
        }

        // The first item passing `test`, among the shown ones only.
        function find(item, test) {
            if (!item.visible)
                return null
            if (test(item))
                return item
            var kids = item.children || []
            for (var i = 0; i < kids.length; ++i) {
                var f = find(kids[i], test)
                if (f)
                    return f
            }
            return null
        }

        function findAll(item, test, out) {
            out = out || []
            if (!item.visible)
                return out
            if (test(item))
                out.push(item)
            var kids = item.children || []
            for (var i = 0; i < kids.length; ++i)
                findAll(kids[i], test, out)
            return out
        }

        function menuItem(combo, text) {
            return find(combo.menu, function(i) { return i.text === text && i.clicked !== undefined })
        }

        function byLabel(page, label) {
            return find(page, function(i) { return i.label === label || i.text === label || i.title === label })
        }

        // A language's row: a switch row, or a download/update row (one
        // with `languagesPage`), shown.
        function row(page, code, download) {
            return find(page, function(i) {
                return i.language !== undefined && i.language.code === code
                       && (i.languagesPage !== undefined) === !!download
            })
        }

        // A language's row in a section of the Translation page, shown.
        function packRow(page, code, section) {
            return find(page, function(i) {
                return i.pack !== undefined && i.pack.code === code && i.section === section
            })
        }

        // The texts of the shown section headers, in order.
        function headers(page) {
            return findAll(page, function(i) { return i.toString().indexOf("SectionHeader") === 0 })
                   .map(function(i) { return i.text })
        }

        // The shown text item that shows `text`.
        function labelOf(item, text) {
            return find(item, function(i) { return i.textFormat !== undefined && i.text === text })
        }

        function init() {
            Dconf.values = {}
            MobileData.route = "wifi"
            Languages.setSystemLocale("en_GB")
        }

        function test_section() {
            var s = load("ParrotfishSettings.qml")
            verify(byLabel(s, "Version dev") !== null, "version shown")
            compare(byLabel(s, "Appearance").value, "No fill, no border")
            compare(byLabel(s, "Layout").value, "Number row, single key, sticky key")
            Dconf.values = {"/apps/parrotfish-keyboard/key-fill": "shaded",
                            "/apps/parrotfish-keyboard/key-border": "line",
                            "/apps/parrotfish-keyboard/languages": "en it ru"}
            compare(byLabel(s, "Appearance").value, "Shaded, line")
            compare(byLabel(s, "Typing").value, "English, Italiano, Русский")
            compare(byLabel(s, "Typing").description, "Swipe typing off")
            Dconf.values = {"/apps/parrotfish-keyboard/swipe-typing": true}
            compare(byLabel(s, "Typing").description, "Swipe typing on")
            Dconf.values = {"/apps/parrotfish-keyboard/number-row": false,
                            "/apps/parrotfish-keyboard/language-keys": true}
            compare(byLabel(s, "Layout").value, "Language keys, sticky key")
            Dconf.values = {"/apps/parrotfish-keyboard/numpad": true}
            compare(byLabel(s, "Layout").value, "Numpad, single key, sticky key")
            Dconf.values = {"/apps/parrotfish-keyboard/language-keys": "single"}
            compare(byLabel(s, "Layout").value, "Number row, single key, sticky key")
            Dconf.values = {"/apps/parrotfish-keyboard/number-row": false,
                            "/apps/parrotfish-keyboard/sticky": false}
            compare(byLabel(s, "Layout").value, "Off")
            verify(byLabel(s, "Voice input") === null, "no voice helper on the PC")
            var pages = [["Typing", "ParrotfishTyping.qml"], ["Layout", "ParrotfishLayout.qml"],
                         ["Appearance", "ParrotfishAppearance.qml"]]
            for (var i = 0; i < pages.length; ++i) {
                byLabel(s, pages[i][0]).clicked(null)
                var last = String(pageStack.pushed[pageStack.pushed.length - 1])
                verify(last.indexOf(pages[i][1]) >= 0, pages[i][0] + " opens " + last)
            }
            s.destroy()
        }

        // The language list (languages.json, run.sh's data).
        function test_languages() {
            compare(Languages.all.length, 22)
            verify(!Languages.all.filter(function(l) { return l.code === "cs" })[0].experimental)
            verify(Languages.all.filter(function(l) { return l.code === "hr" })[0].experimental)
            verify(Languages.all.filter(function(l) { return l.code === "ca" })[0].experimental)
            compare(Languages.script("uk"), "Cyrl")
            compare(Languages.script("el"), "Grek")
            verify(!Languages.isInstalled("fr") && Languages.isInstalled("ru"))
            compare(Languages.names(["it", "en"]), "English, Italiano")
            compare(Languages.switched("en it", "de", true), "de en it")
            compare(Languages.switched("en it", "it", false), "en")
            compare(Languages.switched("en it ru", "ru", false), "en it -Cyrl", "the last one: the script off")
            compare(Languages.switched("en -Cyrl", "ru", true), "en ru", "on again")
            compare(Languages.switched("-Latn -Cyrl", "ru", true), "ru -Latn", "other scripts' marks kept")
            compare(Languages.switched("", "it", true), "en it", "from the default")
            compare(Languages.switched("en", "ru", false), "en -Cyrl", "off: no default comes back")
            verify(Languages.isOff("en -Cyrl", "Cyrl") && !Languages.isOff("en -Cyrl", "Latn"))
            compare(Languages.typing("en -Cyrl", "Cyrl").join(" "), "", "off: none")
            compare(Languages.selected("-Latn").join(" "), "", "off: not the default")
            compare(Languages.selected("it bogus en").join(" "), "en it")
            compare(Languages.typing("fr it").join(" "), "it", "fr not installed")
            compare(Languages.typingAll("en").join(" "), "en", "Cyrillic: none on unless the system's")
            compare(Languages.typingAll("en ru").join(" "), "en ru")
            compare(Languages.typingAll("en ru", ["en.qml", "parrotfish_azerty.qml"]).join(" "), "en", "no Cyrillic layout")
            compare(Languages.typingAll("en ru", ["en.qml"]).join(" "), "en ru", "no Parrotfish layout: all")
            compare(Languages.scriptsOn(["parrotfish_greek.qml", "parrotfish.qml", "parrotfish_qwertz.qml"]), ["Grek", "Latn"])
            compare(Languages.scriptsOn(["parrotfish_pinyin.qml", "en.qml"]), ["Hans"], "pinyin alone: no Latin layout on")
            compare(Languages.scriptsOn(["parrotfish.qml", "parrotfish_jcuken.qml"]), ["Latn", "Cyrl"])
            compare(Languages.menuLetters(["de", "it"]), "äöüßàèéìòù")
            compare(Languages.punctuation(["es"]).period, "¡!.?¿")
            compare(Languages.punctuation(["en"]).comma, ":,;—")
            compare(Languages.punctuation(["it"]).comma, ":,;")
            var cases = [["it_IT", "it"], ["pt_AO", "pt_PT"], ["pt_BR", "pt_BR"], ["nn_NO", "nb"], ["de_CH", "de"],
                         ["fi_FI", "fi"], ["ja_JP", "en"]]
            for (var i = 0; i < cases.length; ++i) {
                Languages.setSystemLocale(cases[i][0])
                compare(Languages.selected("").join(" "), cases[i][1], cases[i][0])
            }
        }

        function test_typing() {
            var p = load("ParrotfishTyping.qml")
            compare(byLabel(p, "Typing languages").value, "English", "Cyrillic: none on unless the system's")
            compare(byLabel(p, "Autocorrect").currentIndex, 1)   // Normal, the default
            compare(byLabel(p, "Autocorrect").description, "Fixes words not in the dictionaries")
            var preview = find(p, function(i) { return i.__inputMethodExtensions !== undefined })
            verify(preview !== null, "preview")
            var clear = find(preview.parent, function(i) { return i.icon !== undefined && String(i.icon.source).indexOf("clear") >= 0 })
            verify(clear === null, "no clear button while empty")
            preview.text = "some text"
            clear = find(preview.parent, function(i) { return i.icon !== undefined && String(i.icon.source).indexOf("clear") >= 0 })
            verify(clear !== null, "clear button shown")
            clear.clicked(null)
            compare(preview.text, "")
            Dconf.values = {"/apps/parrotfish-keyboard/learning": "privacy"}
            compare(byLabel(p, "Learning").currentIndex, 1)
            compare(byLabel(p, "Learning").description, "Suggests nothing learned; only stops corrections you undo")
            byLabel(p, "Typing languages").clicked(null)
            verify(pageStack.pushed[pageStack.pushed.length - 1].indexOf("ParrotfishLanguages.qml") >= 0)
            p.destroy()
        }

        // The row height: Jolla's times the setting; taller in landscape,
        // within three quarters of the screen.
        function test_keyHeight() {
            compare(KeySettings.keyHeight(172, 85, true, 1032, 120, 4), 146)
            compare(KeySettings.keyHeight(172, 130, true, 1032, 120, 5), 224, "portrait: no cap")
            compare(KeySettings.keyHeight(124, 100, false, 1032, 120, 4), 124)
            compare(KeySettings.keyHeight(124, 130, false, 1032, 120, 4), 161, "under the cap")
            compare(KeySettings.keyHeight(124, 130, false, 1032, 120, 4.75), 137,
                    "a number row: the keyboard stays within 3/4 of the screen")
            compare(KeySettings.keyHeight(124, 130, false, 1032, 0, 4.75), 161, "split: no bar above the keys")
            compare(KeySettings.keyHeight(124, 130, false, 600, 120, 5), 124, "never below Jolla's for the cap")
            compare(KeySettings.keyHeight(124, 100, false, 600, 120, 5), 124, "100%: Jolla's, whatever the cap")
            compare(KeySettings.keyHeight(124, 105, false, 1032, 120, 4), 130, "above 100, under the cap")
        }

        // With the translation strip (120 px) under the bar: full-width
        // landscape lowers the keys to stay within 3/4, never under 80% of
        // Jolla's. The strip is the only row that counts besides the bar.
        function test_keyHeightStrip() {
            compare(KeySettings.keyHeight(124, 100, false, 1032, 120, 4.75, 120), 112, "a number row: lower keys")
            compare(KeySettings.keyHeight(124, 100, false, 1032, 120, 4, 120), 124, "room enough: Jolla's")
            compare(KeySettings.keyHeight(124, 130, false, 1032, 120, 4.75, 120), 112)
            compare(KeySettings.keyHeight(124, 130, false, 1032, 120, 4, 120), 133, "taller, up to the cap")
            compare(KeySettings.keyHeight(124, 80, false, 1032, 120, 4.75, 120), 99, "under the cap")
            compare(KeySettings.keyHeight(124, 100, false, 600, 120, 5, 120), 99, "never under 80% of Jolla's")
            compare(KeySettings.keyHeight(124, 100, false, 1032, 0, 4.75, 120), 124, "split: never lower")
            compare(KeySettings.keyHeight(124, 130, false, 1032, 0, 4.75, 120), 137, "split: the strip in the cap")
            compare(KeySettings.keyHeight(172, 85, true, 1032, 120, 4.75, 120), 146, "portrait: as set")
            compare(KeySettings.keyHeight(124, 130, false, 1032, 120, 4.75, 0), 137, "no strip: as before")
            compare(KeySettings.keyHeight(124, 100, false, 1032, 120, 4.75, 0), 124)

            // Full-width landscape with the strip: within three quarters of
            // the screen at every number row and key height the settings
            // could hold (the number row rounded as the layout does it).
            var limit = Math.floor(0.75 * 1032) + 1
            for (var numbers = 40; numbers <= 100; ++numbers) {
                for (var percent = 50; percent <= 130; ++percent) {
                    var rows = 4 + numbers / 100
                    var key = KeySettings.keyHeight(124, percent, false, 1032, 120, rows, 120)
                    var total = 120 + 120 + Math.round(key * numbers / 100) + 4 * key
                    verify(total <= limit, "number row " + numbers + "%, keys " + percent + "%: " + total)
                }
            }
        }

        function test_toolsTapCounts() {
            verify(Tools.tapCounts(true, 500))
            verify(!Tools.tapCounts(true, 199), "a character key just before")
            verify(Tools.tapCounts(true, 200))
            verify(!Tools.tapCounts(false, 500), "the touch started elsewhere")
            verify(!Tools.tapCounts(false, 100000))
            verify(Tools.tapCounts(true, -1), "no character key yet")
            verify(Tools.tapCounts(true, undefined))
            compare(Tools.tapQuietMs, 200)
        }

        function test_toolsOpenTool() {
            compare(Tools.openTool(true, false, false), "emoji")
            compare(Tools.openTool(false, true, false), "clipboard")
            compare(Tools.openTool(false, false, true), "voice")
            compare(Tools.openTool(false, false, false), "")
            compare(Tools.openTool(true, false, true), "voice", "voice lights its key over a panel")
            compare(Tools.openTool(false, true, true), "voice")
            compare(Tools.openTool(false, false, false, true), "edit", "the text editing panel")
            compare(Tools.openTool(false, false, true, true), "voice")
            compare(Tools.openTool(false, false, false, false), "")
        }

        // One panel at a time: opening one closes the layout's others
        // (voice is the handler's to end, never closed from here).
        function test_toolsPanelsClosedBy() {
            compare(Tools.panelsClosedBy("voice"), ["emoji", "clipboard", "edit"], "voice closes them all")
            compare(Tools.panelsClosedBy("emoji"), ["clipboard", "edit"])
            compare(Tools.panelsClosedBy("clipboard"), ["emoji", "edit", "translate"])
            compare(Tools.panelsClosedBy("edit"), ["emoji", "clipboard", "translate"], "the text editing panel")
            compare(Tools.panelsClosedBy(""), [])
            compare(Tools.panelsClosedBy("nothing"), [])
        }

        // The translation strip as a tool: in the line by default and when
        // set, gone without a pack, lit while the strip is open, one panel
        // at a time with the clipboard and editing panels; the emoji panel
        // and voice leave it open.
        function test_toolsTranslate() {
            verify(Tools.ids.indexOf("translate") >= 0, "a known tool")
            verify(Tools.defaultOrder.indexOf("translate") >= 0, "in the line by default")
            compare(Tools.defaultPinned, undefined, "the tool row's default is gone")
            compare(Tools.icon("translate"), "icon-m-language-choice")
            compare(Tools.line("", {"emoji": true, "translate": true}), ["emoji", "translate"], "by default")
            compare(Tools.line("translate emoji", {"emoji": true, "translate": true}), ["translate", "emoji"], "set")
            compare(Tools.line("translate emoji", {"emoji": true, "translate": false}), ["emoji"], "no pack: no slot")
            compare(Tools.openTool(false, false, false, false, true), "translate")
            compare(Tools.openTool(true, false, false, false, true), "emoji", "the emoji panel over the strip")
            compare(Tools.openTool(false, false, false, false, false), "")
            compare(Tools.panelsClosedBy("translate"), ["emoji", "clipboard", "edit"])
            verify(Tools.panelsClosedBy("emoji").indexOf("translate") < 0, "emoji goes into the strip")
            verify(Tools.panelsClosedBy("voice").indexOf("translate") < 0)
        }

        // The tool row's rules are gone with it.
        function test_toolsRowRulesGone() {
            compare(Tools.pinned, undefined)
            compare(Tools.rowHeight, undefined)
            compare(Tools.place, undefined)
            compare(Tools.keyIcon, undefined, "a slot shows its own icon, lit or not")
        }

        function test_toolsIcon() {
            compare(Tools.icon("clipboard"), "icon-m-clipboard")
            compare(Tools.icon("edit"), "icon-m-text-input")
            compare(Tools.icon("voice"), "icon-m-mic")
            compare(Tools.icon("more"), "icon-m-menu")
            compare(Tools.icon("emoji"), "", "drawn as an emoji")
            compare(Tools.icon("nothing"), "")
        }

        // The smart bar's tool line: only the entries of `tools`, in order;
        // unset: every tool.
        function test_toolsLine() {
            var all = {"emoji": true, "clipboard": true, "edit": true, "voice": true, "translate": true}
            var full = ["emoji", "clipboard", "edit", "voice", "translate"]
            compare(Tools.defaultOrder, "emoji clipboard edit voice translate")
            compare(Tools.line("", all), full, "unset: every tool, translation included")
            compare(Tools.line(undefined, all), full)
            compare(Tools.line(null, all), full)
            compare(Tools.line("  ", all), full, "blank is unset")
            compare(Tools.line("voice emoji", all), ["voice", "emoji"], "set: only those, the order kept")
            compare(Tools.line("emoji nothing emoji more voice", all), ["emoji", "voice"],
                    "unknown, duplicate and the menu key dropped")
            compare(Tools.line("translate edit", {"edit": true, "translate": "true"}), ["edit"],
                    "available only when true")
            compare(Tools.line("", {"edit": true}), ["edit"])
            compare(Tools.line("", {}), [], "nothing available")
            compare(Tools.line("", undefined), [])
            compare(Tools.line("more nothing", all), [], "set, with no tool in it")
        }

        function test_toolsQuick() {
            compare(Tools.quick(["clipboard", "emoji"]), "clipboard", "the first of the line")
            compare(Tools.quick(Tools.line("emoji edit", {"edit": true})), "edit", "the first available")
            compare(Tools.quick([]), "")
        }

        // The settings' Quick tool: the value with that tool first.
        function test_toolsWithQuick() {
            compare(Tools.withQuick("emoji clipboard voice", "voice"), "voice emoji clipboard",
                    "the rest kept in order")
            compare(Tools.withQuick("emoji clipboard", "edit"), "edit emoji clipboard", "a hidden tool joins")
            compare(Tools.withQuick("emoji nothing more emoji voice", "voice"), "voice emoji",
                    "unknown ids and duplicates dropped")
            compare(Tools.withQuick("", "translate"), "translate emoji clipboard edit voice", "unset: all")
            compare(Tools.withQuick(undefined, "emoji"), "emoji clipboard edit voice translate")
            compare(Tools.withQuick("voice emoji", "nothing"), "voice emoji", "no such tool")
            compare(Tools.withQuick("voice emoji", "more"), "voice emoji")
            compare(Tools.withQuick("nothing more", "edit"), "edit", "set, with no tool in it: only the chosen")
        }

        // What ends the bar in Typing.
        function test_toolsControls() {
            compare(Tools.controls(["emoji", "edit"]), {"quick": "emoji", "end": "toggle"})
            compare(Tools.controls(["voice", "emoji", "edit"]), {"quick": "voice", "end": "toggle"})
            compare(Tools.controls(["edit"]), {"quick": "", "end": "edit"}, "one tool: no toggle")
            compare(Tools.controls([]), {"quick": "", "end": ""}, "none: nothing")
        }

        // The bar's mode: the first rule that matches, in this order.
        function test_toolsMode() {
            var every = {"blocked": true, "deleting": true, "panelOpen": true, "latched": true,
                         "appSuggestions": true, "hint": true, "dismissed": true, "stripOpen": true,
                         "emptyField": true, "predicts": false, "toggle": true}
            // The mode with everything that holds, the names in `off` flipped.
            function mode(off) {
                var s = {}
                for (var key in every)
                    s[key] = every[key]
                for (var i = 0; i < off.length; ++i)
                    s[off[i]] = !every[off[i]]
                return Tools.mode(s)
            }
            compare(mode([]), "typing", "blocked over everything")
            compare(mode(["deleting"]), "typing", "blocked alone")
            compare(mode(["blocked"]), "typing", "a Backspace drag alone")
            compare(mode(["blocked", "deleting"]), "panel", "a panel over the latch")
            compare(mode(["blocked", "deleting", "panelOpen"]), "tools", "the latch over app suggestions")
            compare(mode(["blocked", "deleting", "panelOpen", "latched"]), "typing", "app suggestions and hint")
            compare(mode(["blocked", "deleting", "panelOpen", "latched", "hint"]), "typing", "app suggestions")
            compare(mode(["blocked", "deleting", "panelOpen", "latched", "appSuggestions"]), "typing", "the hint")
            compare(mode(["blocked", "deleting", "panelOpen", "latched", "appSuggestions", "hint"]), "typing",
                    "the automatic line dismissed")
            compare(mode(["blocked", "deleting", "panelOpen", "latched", "appSuggestions", "hint", "dismissed"]),
                    "typing", "the translation strip open")
            var auto = ["blocked", "deleting", "panelOpen", "latched", "appSuggestions", "hint", "dismissed",
                        "stripOpen"]
            compare(mode(auto), "tools", "an empty field that never predicts")
            compare(mode(auto.concat("predicts")), "tools", "an empty field")
            compare(mode(auto.concat("emptyField")), "tools", "no prediction here")
            compare(mode(auto.concat("emptyField", "predicts")), "typing")
            compare(Tools.mode({}), "typing", "nothing said: predicts")

            // No tool line without the toggle (one tool or none): never
            // "tools"; a panel still shows its close control.
            var tools = {"one": ["edit"], "none": []}
            for (var name in tools) {
                var toggle = Tools.controls(tools[name]).end === "toggle"
                compare(Tools.mode({"toggle": toggle, "emptyField": true, "predicts": true}), "typing",
                        name + ": an empty field")
                compare(Tools.mode({"toggle": toggle, "predicts": false}), "typing", name + ": no prediction")
                compare(Tools.mode({"toggle": toggle, "latched": true, "predicts": true}), "typing",
                        name + ": the latch")
                compare(Tools.mode({"toggle": toggle, "panelOpen": true}), "panel", name + ": a panel")
            }
        }

        // The automatic line dismissed by its end control (ruling S4): Typing
        // in the empty field or the field that never predicts, until the
        // layout clears it; the latch, a panel and blocked still win.
        function test_toolsModeDismissed() {
            var auto = {"toggle": true, "emptyField": true, "predicts": true}
            compare(Tools.mode(auto), "tools", "the automatic line")
            auto.dismissed = true
            compare(Tools.mode(auto), "typing", "dismissed")
            compare(Tools.mode({"toggle": true, "predicts": false, "dismissed": true}), "typing",
                    "a field that never predicts")
            compare(Tools.mode({"toggle": true, "emptyField": true, "dismissed": true, "latched": true}), "tools",
                    "the toggle opens the line again")
            compare(Tools.mode({"toggle": true, "emptyField": true, "dismissed": true, "panelOpen": true}), "panel",
                    "a panel still shows its line")
            compare(Tools.mode({"toggle": true, "emptyField": true, "dismissed": true, "latched": true,
                                "blocked": true}), "typing", "blocked still wins")
            compare(Tools.mode({"toggle": true, "emptyField": true, "dismissed": false}), "tools", "cleared")
        }

        // Ruling S5: while the translation strip is open the automatic line
        // never shows (the bar stays for suggestions); the toggle, a panel
        // and the rules before still work.
        function test_toolsModeStripOpen() {
            compare(Tools.mode({"toggle": true, "emptyField": true, "stripOpen": true}), "typing", "an empty strip")
            compare(Tools.mode({"toggle": true, "predicts": false, "stripOpen": true}), "typing",
                    "a handler that never predicts")
            compare(Tools.mode({"toggle": true, "emptyField": true, "stripOpen": true, "latched": true}), "tools",
                    "the toggle still opens the line")
            compare(Tools.mode({"toggle": true, "stripOpen": true, "panelOpen": true}), "panel", "a panel")
            compare(Tools.mode({"toggle": true, "stripOpen": true, "latched": true, "blocked": true}), "typing",
                    "blocked still wins")
            compare(Tools.mode({"toggle": true, "emptyField": true, "stripOpen": false}), "tools", "closed")
        }

        // The next character key returns to Typing; other keys don't.
        function test_toolsLatchAfterKey() {
            var character = 1, shift = 2, backspace = 3
            compare(Tools.latchAfterKey(true, character, character), false)
            compare(Tools.latchAfterKey(true, shift, character), true)
            compare(Tools.latchAfterKey(true, backspace, character), true)
            compare(Tools.latchAfterKey(false, character, character), false)
            compare(Tools.latchAfterKey(false, shift, character), false)
        }

        function test_toolsEndIcon() {
            compare(Tools.endIcon("typing", "toggle"), "icon-m-menu")
            compare(Tools.endIcon("tools", "toggle"), "icon-m-keyboard", "closes the line")
            compare(Tools.endIcon("panel", "toggle"), "icon-m-keyboard", "closes the panel")
            compare(Tools.endIcon("typing", "edit"), "icon-m-text-input", "the single tool")
            compare(Tools.endIcon("panel", "edit"), "icon-m-keyboard")
            compare(Tools.endIcon("typing", "emoji"), "", "drawn as an emoji")
            compare(Tools.endIcon("typing", ""), "")
        }

        // Slots at least square and at most 1.15 wide; past that the line
        // scrolls (count slots wider than the bar).
        function test_toolsSlotWidth() {
            compare(Tools.slotWidth(6, 1080, 160), 180, "an even share")
            fuzzyCompare(Tools.slotWidth(2, 1080, 160), 184, 0.001, "at most 1.15 of the height")
            compare(Tools.slotWidth(7, 1080, 160), 160, "at least square")
            verify(7 * Tools.slotWidth(7, 1080, 160) > 1080, "scrolls")
            verify(6 * Tools.slotWidth(6, 1080, 160) <= 1080, "fits")
        }

        function test_typingAids() {
            var p = load("ParrotfishTyping.qml")
            compare(byLabel(p, "Typing aids").value, "2 on", "the default")
            Dconf.values = {"/apps/parrotfish-keyboard/double-space-period": false,
                            "/apps/parrotfish-keyboard/automatic-capitals": false}
            compare(byLabel(p, "Typing aids").value, "Off")
            byLabel(p, "Typing aids").clicked(null)
            verify(pageStack.pushed[pageStack.pushed.length - 1].indexOf("ParrotfishTypingAids.qml") >= 0)
            p.destroy()
            Dconf.values = {}
            var a = load("ParrotfishTypingAids.qml")
            verify(find(a, function(i) { return i.__inputMethodExtensions !== undefined }) === null, "no preview")
            verify(byLabel(a, "Period on double space").checked, "on by default")
            verify(!byLabel(a, "Replace emoticons").checked)
            byLabel(a, "Period on double space").clicked(null)
            verify(!byLabel(a, "Period on double space").checked, "switched off")
            verify(!byLabel(a, "Accent on long press").checked, "off by default")
            byLabel(a, "Accent on long press").clicked(null)
            compare(Dconf.values["/apps/parrotfish-keyboard/long-press-accent"], true)
            verify(byLabel(a, "Long-press menu delay") === null, "on the Typing page")
            var french = byLabel(a, "Space before ! ? : ;")
            verify(french.enabled, "also without French: the description says where it applies")
            compare(french.description, "In French text, keeps the space after a picked suggestion")
            a.destroy()
            Dconf.values = {"/apps/parrotfish-keyboard/long-press-accent": true}
            p = load("ParrotfishTyping.qml")
            compare(byLabel(p, "Typing aids").value, "3 on")
            Dconf.values = {"/apps/parrotfish-keyboard/space-before-punctuation": true,
                            "/apps/parrotfish-keyboard/languages": "en"}
            compare(byLabel(p, "Typing aids").value, "2 on", "without French it does nothing: not counted")
            verify(byLabel(p, "Drag Backspace to delete words") === null, "on the Gestures page")
            var delay = byLabel(p, "Long-press menu delay")
            compare(delay.value, 400, "the default")
            Dconf.values = {"/apps/parrotfish-keyboard/long-press-delay": "300"}
            compare(delay.value, 300)
            Dconf.values = {"/apps/parrotfish-keyboard/long-press-delay": "100"}
            compare(delay.value, 400, "out of range: the default")
            p.destroy()
        }

        function test_gestures() {
            var p = load("ParrotfishSettings.qml")
            var count = byLabel(p, "Gestures")
            compare(count.value, "2 on", "the default")
            count.clicked(null)
            verify(pageStack.pushed[pageStack.pushed.length - 1].indexOf("ParrotfishGestures.qml") >= 0)
            var g = load("ParrotfishGestures.qml")
            verify(find(g, function(i) { return i.__inputMethodExtensions !== undefined }) !== null, "preview")
            var drag = byLabel(g, "Drag Backspace to delete words")
            var slide = byLabel(g, "Slide the spacebar to move the cursor")
            var past = byLabel(g, "Keep moving past the spacebar's ends")
            var swipe = byLabel(g, "Swipe to switch keyboards")
            compare([drag.checked, slide.checked, past.checked, swipe.checked], [true, false, false, true])
            verify(!past.enabled, "needs the slide")
            slide.clicked(null)
            compare(Dconf.values["/apps/parrotfish-keyboard/space-cursor"], true)
            verify(past.enabled)
            past.clicked(null)
            compare(count.value, "4 on")
            slide.clicked(null)
            verify(past.checked && !past.enabled, "kept for when the slide is back")
            compare(count.value, "2 on", "disabled: not counted")
            swipe.clicked(null)
            compare(Dconf.values["/apps/parrotfish-keyboard/swipe"], "off")
            verify(!swipe.checked)
            drag.clicked(null)
            compare(count.value, "Off")
            verify(byLabel(g, "Swipe over the letters to type") === null, "on the Typing page")
            var t = load("ParrotfishTyping.qml")
            var typing = byLabel(t, "Swipe over the letters to type")
            verify(!typing.checked, "off by default")
            compare(typing.description, "Needs a typing language; swiping then no longer switches keyboards")
            typing.clicked(null)
            compare(Dconf.values["/apps/parrotfish-keyboard/swipe-typing"], true)
            compare(count.value, "Off", "swipe typing isn't a gesture here")
            verify(!swipe.checked && !swipe.enabled, "no switching while swipe typing is on")
            compare(swipe.description, "Off while swipe typing is on (Typing page)")
            typing.clicked(null)
            verify(!swipe.checked && swipe.enabled)
            compare(swipe.description, "Long-press the spacebar to switch too")
            swipe.clicked(null)
            compare(Dconf.values["/apps/parrotfish-keyboard/swipe"], "normal")
            compare(count.value, "1 on")
            typing.clicked(null)
            verify(!swipe.checked && !swipe.enabled)
            compare(count.value, "Off", "switching out while swipe typing is on")
            typing.clicked(null)
            t.destroy()
            g.destroy()
            p.destroy()
        }

        // The rules the keyboard and the settings pages share.
        function test_keySettings() {
            verify(KeySettings.stickyOn(undefined) && KeySettings.stickyOn(true) && KeySettings.stickyOn("true"))
            verify(!KeySettings.stickyOn(false) && !KeySettings.stickyOn("false"))
            compare(KeySettings.languageKeys("", true), "single", "unset, sticky key on: the Single key")
            compare(KeySettings.languageKeys(undefined, false), "", "unset, sticky key off: none")
            compare(KeySettings.languageKeys(true, false), "full")
            compare(KeySettings.languageKeys("true", true), "full")
            compare(KeySettings.languageKeys("single", false), "single")
            compare(KeySettings.languageKeys(false, true), "", "chosen off")
            verify(KeySettings.keysLeft("left", false, "", "right", "right"))
            verify(!KeySettings.keysLeft("right", true, true, "left", "left"), "chosen: the old ones don't count")
            verify(KeySettings.keysLeft("", true, "", "left", "right"), "1.6.0's sticky key on the left")
            verify(!KeySettings.keysLeft("", false, "", "left", "right"), "... unless it was off")
            verify(KeySettings.keysLeft("", false, true, "right", "left"), "1.6.0's language keys on the left")
            verify(!KeySettings.keysLeft("", true, "", "right", "left"), "... unless they were off")
            verify(KeySettings.numberRowOn(true, undefined, false), "unset: the number row in landscape too")
            verify(KeySettings.numberRowOn("true", "true", false))
            verify(!KeySettings.numberRowOn(true, false, false), "portrait only: none in landscape")
            verify(KeySettings.numberRowOn(true, "false", true), "... but in portrait")
            verify(!KeySettings.numberRowOn(false, true, true) && !KeySettings.numberRowOn("false", undefined, true),
                   "no row: none in either")
        }

        // The clipboard history's rules: newest first, each text once, ten at
        // most, an hour each.
        function test_clipboardHistory() {
            ClipboardHistory.clear()
            verify(ClipboardHistory.add("one", 1000))
            verify(!ClipboardHistory.add("  \n", 1000), "blank: not kept")
            verify(!ClipboardHistory.add(undefined, 1000))
            ClipboardHistory.add("two", 2000)
            ClipboardHistory.add("one", 3000)
            compare(ClipboardHistory.texts(3000), ["one", "two"], "newest first, once")
            for (var i = 0; i < 12; ++i)
                ClipboardHistory.add("t" + i, 4000 + i)
            compare(ClipboardHistory.texts(5000).length, 10, "ten at most")
            compare(ClipboardHistory.texts(5000)[0], "t11")
            ClipboardHistory.remove("t11")
            compare(ClipboardHistory.texts(5000)[0], "t10")
            compare(ClipboardHistory.texts(4005 + 3600000), ["t10", "t9", "t8", "t7", "t6"], "after an hour: gone")
            ClipboardHistory.clear()
            compare(ClipboardHistory.texts(0), [])
            ClipboardHistory.add("old", 0)
            ClipboardHistory.add("new", 3600001)
            compare(ClipboardHistory._items.length, 1, "an expired text goes as the next is copied")
            ClipboardHistory.add("older", 7200000)
            ClipboardHistory.prune(7200002 + 3600000)
            compare(ClipboardHistory._items.length, 0, "pruned without being read")
            verify(!ClipboardHistory.add(new Array(10002).join("x"), 0), "too long: not kept")
            verify(ClipboardHistory.add(new Array(10001).join("x"), 0))
            ClipboardHistory.clear()
            // The panel's pages: perPage texts each, at least one.
            compare(ClipboardHistory.pages(0, 3), 1)
            compare(ClipboardHistory.pages(7, 3), 3)
            compare(ClipboardHistory.clampPage(2, 7, 4), 1, "fewer pages after a rotation")
            compare(ClipboardHistory.clampPage(-1, 7, 4), 0)
            compare(ClipboardHistory.clampPage(1, 0, 4), 0)
        }

        // The panel's list: each text with its age in whole minutes.
        function test_clipboardEntries() {
            ClipboardHistory.clear()
            ClipboardHistory.add("one", 0)
            ClipboardHistory.add("two", 150000)
            compare(ClipboardHistory.entries(300000), [{ "text": "two", "minutes": 2 }, { "text": "one", "minutes": 5 }])
            compare(ClipboardHistory.entries(3600001), [{ "text": "two", "minutes": 57 }], "after an hour: gone")
            ClipboardHistory.clear()
        }

        // Deleting the texts ticked in the panel; the others keep their order.
        function test_clipboardRemoveAll() {
            ClipboardHistory.clear()
            ClipboardHistory.add("a", 1)
            ClipboardHistory.add("b", 2)
            ClipboardHistory.add("c", 3)
            ClipboardHistory.add("d", 4)
            ClipboardHistory.removeAll(["b", "d", "not kept"])
            compare(ClipboardHistory.texts(5), ["c", "a"])
            ClipboardHistory.removeAll([])
            compare(ClipboardHistory.texts(5), ["c", "a"])
            ClipboardHistory.clear()
        }

        // The panel's ticks: a new list each time, so bindings see the change.
        function test_clipboardTicks() {
            var ticks = ClipboardHistory.toggle([], "a")
            compare(ticks, ["a"])
            verify(ClipboardHistory.ticked(ticks, "a"))
            verify(!ClipboardHistory.ticked(ticks, "b"))
            var more = ClipboardHistory.toggle(ticks, "b")
            compare(more, ["a", "b"])
            compare(ticks, ["a"], "the old list unchanged")
            compare(ClipboardHistory.toggle(more, "a"), ["b"])
            compare(ClipboardHistory.keep(["a", "b", "c"], ["c", "a"]), ["a", "c"], "ticks of expired texts dropped")
            compare(ClipboardHistory.keep([], ["a"]), [])
        }

        function test_clipboardSelectText() {
            var p = load("ParrotfishLayout.qml")
            var clipboard = byLabel(p, "Clipboard history")
            verify(clipboard.description.indexOf("Long-press a text") >= 0,
                   "says how to delete some texts: " + clipboard.description)
            p.destroy()
        }

        // On by default in this build: the bar's edit button opens the panel.
        function test_editPanelSwitch() {
            var p = load("ParrotfishLayout.qml")
            var edit = byLabel(p, "Text editing keys")
            verify(edit !== null, "the switch")
            verify(edit.checked, "on by default")
            verify(edit.description.indexOf("Arrow keys, select, copy, cut and paste") === 0, edit.description)
            verify(edit.description.indexOf("In Android apps only Backspace, Delete, Paste, Enter and space work") >= 0,
                   edit.description)
            edit.clicked(null)
            compare(Dconf.values["/apps/parrotfish-keyboard/edit-panel"], false)
            verify(!edit.checked)
            p.destroy()
        }

        // The tool row is gone, and its switch: the old key is neither read
        // nor written.
        function test_noToolRowSwitch() {
            Dconf.values = { "/apps/parrotfish-keyboard/tool-row": true }
            var p = load("ParrotfishLayout.qml")
            compare(byLabel(p, "Tool row"), null)
            compare(find(p, function(i) { return i.key === "tool-row" }), null, "nothing on the old key")
            var clipboard = byLabel(p, "Clipboard history")
            verify(clipboard.description.indexOf("A tool in the bar shows") === 0, clipboard.description)
            compare(clipboard.description.indexOf("tool row"), -1)
            compare(byLabel(p, "Quick tool").currentIndex, 0, "a stale tool-row changes nothing")
            compare(Dconf.values["/apps/parrotfish-keyboard/tool-row"], true, "left as it was")
            p.destroy()
        }

        // The quick slot's tool: the first of `tools`, shown and chosen.
        function test_quickToolChoice() {
            var names = ["Emoji", "Clipboard history", "Text editing keys", "Voice typing", "Translation"]
            var ids = Tools.defaultOrder.split(" ")
            var p = load("ParrotfishLayout.qml")
            var quick = byLabel(p, "Quick tool")
            verify(quick !== null, "the choice")
            compare(quick.currentIndex, 0, "unset: emoji")
            for (var i = 0; i < ids.length; ++i)
                verify(menuItem(quick, names[i]) !== null, names[i])
            compare(Dconf.values["/apps/parrotfish-keyboard/tools"], undefined, "showing writes nothing")

            menuItem(quick, "Clipboard history").clicked()
            compare(Dconf.values["/apps/parrotfish-keyboard/tools"], "clipboard emoji edit voice translate",
                    "unset: every tool, the chosen one first")
            compare(quick.currentIndex, 1)

            // A set value keeps its order; a tool left out of it joins.
            Dconf.values = { "/apps/parrotfish-keyboard/tools": "voice emoji" }
            compare(quick.currentIndex, ids.indexOf("voice"), "the first of the set value")
            menuItem(quick, "Emoji").clicked()
            compare(Dconf.values["/apps/parrotfish-keyboard/tools"], "emoji voice")
            menuItem(quick, "Translation").clicked()
            compare(Dconf.values["/apps/parrotfish-keyboard/tools"], "translate emoji voice")
            compare(quick.currentIndex, ids.indexOf("translate"))
            p.destroy()
        }

        function test_layout() {
            var p = load("ParrotfishLayout.qml")
            var digits = byLabel(p, "Digits")
            compare(digits.currentIndex, 2)   // Smaller row
            compare(byLabel(p, "Sticky key").currentIndex, 1)   // on
            compare(byLabel(p, "Language keys").currentIndex, 1, "the Single key by default")
            verify(find(p, function(i) { return i.__inputMethodExtensions !== undefined }) !== null, "preview")
            var clipboard = byLabel(p, "Clipboard history")
            verify(clipboard !== null && !clipboard.checked, "off by default")
            verify(clipboard.description.indexOf("passwords copied in other apps too") >= 0,
                   "says that every copy is kept: " + clipboard.description)
            clipboard.clicked(null)
            compare(Dconf.values["/apps/parrotfish-keyboard/clipboard-history"], true)
            Dconf.values = {}
            Dconf.values = {"/apps/parrotfish-keyboard/number-row": false,
                            "/apps/parrotfish-keyboard/sticky": false}
            compare(digits.currentIndex, 0)
            compare(digits.description, "Digits behind the ?123 key")
            compare(byLabel(p, "Sticky key").currentIndex, 0)   // off
            compare(byLabel(p, "Language keys").currentIndex, 0, "unset, sticky key off: none")
            Dconf.values = {"/apps/parrotfish-keyboard/numpad": true}
            compare(digits.currentIndex, 3)
            compare(digits.description, "A keypad behind the ?123 key")
            Dconf.values = {"/apps/parrotfish-keyboard/number-row-height": "100"}
            compare(digits.currentIndex, 1)
            var landscape = byLabel(p, "Number row in landscape")
            verify(landscape !== null && landscape.visible && landscape.checked, "on until chosen")
            landscape.clicked(null)
            compare(Dconf.values["/apps/parrotfish-keyboard/number-row-landscape"], false)
            verify(!landscape.checked)
            Dconf.values = {"/apps/parrotfish-keyboard/numpad": true}
            verify(!landscape.visible, "no number row: nothing to choose")
            Dconf.values = {"/apps/parrotfish-keyboard/language-keys": true,
                            "/apps/parrotfish-keyboard/language-keys-side": "left"}
            compare(byLabel(p, "Language keys").currentIndex, 2)   // the full set
            // One side for the sticky key and the language keys; 1.6.0's two until it is chosen.
            var side = byLabel(p, "Side")
            compare(side.currentIndex, 1, "1.6.0's language keys on the left")
            compare(side.description, "For the language keys and the sticky key")
            Dconf.values = {"/apps/parrotfish-keyboard/sticky-side": "left"}
            compare(byLabel(p, "Sticky key").currentIndex, 1)
            compare(side.currentIndex, 1, "1.6.0's sticky key on the left")
            compare(side.description, "For the sticky key")
            Dconf.values = {"/apps/parrotfish-keyboard/sticky-side": "left", "/apps/parrotfish-keyboard/sticky": false}
            verify(!side.visible, "neither key: no side")
            Dconf.values = {"/apps/parrotfish-keyboard/language-keys-side": "left"}
            compare(side.currentIndex, 0, "language keys off in 1.6.0: their side doesn't count")
            menuItem(side, "Left").clicked()
            compare(Dconf.values["/apps/parrotfish-keyboard/added-keys-side"], "left")
            compare(side.currentIndex, 1)
            Dconf.values = {"/apps/parrotfish-keyboard/sticky-side": "left", "/apps/parrotfish-keyboard/added-keys-side": "right"}
            compare(side.currentIndex, 0, "the new setting first")
            Dconf.values = {"/apps/parrotfish-keyboard/language-keys": "single", "/apps/parrotfish-keyboard/sticky": false}
            compare(side.description, "For the language key")
            Dconf.values = {"/apps/parrotfish-keyboard/language-keys": true, "/apps/parrotfish-keyboard/sticky": false}
            compare(side.description, "For the language keys")
            Dconf.values = {"/apps/parrotfish-keyboard/language-keys": "single",
                            "/apps/parrotfish-keyboard/languages": "es en"}
            compare(byLabel(p, "Language keys").currentIndex, 1)
            compare(byLabel(p, "Language keys").description, "On the sticky key's long press: ñ")
            compare(byLabel(p, "Sticky key").currentIndex, 1)
            verify(byLabel(p, "Sticky key").enabled)
            Dconf.values = {"/apps/parrotfish-keyboard/language-keys": "single",
                            "/apps/parrotfish-keyboard/languages": "en"}
            compare(byLabel(p, "Language keys").description, "None of your typing languages has a letter for it")
            Dconf.values = {"/apps/parrotfish-keyboard/language-keys": "single", "/apps/parrotfish-keyboard/sticky": false,
                            "/apps/parrotfish-keyboard/languages": "es en", "/apps/parrotfish-keyboard/sticky-key": "@"}
            compare(byLabel(p, "Language keys").description, "One key that follows the language you type: ñ '")
            // Single key and sticky key together: the sticky key starts on the language letter.
            menuItem(byLabel(p, "Sticky key"), "On").clicked()
            compare(Dconf.values["/apps/parrotfish-keyboard/sticky"], true)
            compare(Dconf.values["/apps/parrotfish-keyboard/sticky-key"], "letter")
            Dconf.values = {"/apps/parrotfish-keyboard/sticky-key": "@"}
            menuItem(byLabel(p, "Language keys"), "Single key").clicked()
            compare(Dconf.values["/apps/parrotfish-keyboard/sticky-key"], "letter")
            Dconf.values = {"/apps/parrotfish-keyboard/sticky-key": "@", "/apps/parrotfish-keyboard/sticky": false}
            menuItem(byLabel(p, "Language keys"), "Single key").clicked()
            compare(Dconf.values["/apps/parrotfish-keyboard/sticky-key"], "@", "sticky key off: its sign kept")
            Dconf.values = {"/apps/parrotfish-keyboard/sticky-key": "@"}
            menuItem(byLabel(p, "Language keys"), "Full set").clicked()
            compare(Dconf.values["/apps/parrotfish-keyboard/sticky-key"], "@", "the full set keeps the sign")
            var none = "None of your typing languages uses them"
            Dconf.values = {"/apps/parrotfish-keyboard/language-keys": true, "/apps/parrotfish-keyboard/languages": "en"}
            compare(byLabel(p, "Language keys").description, none)   // English has none
            Dconf.values = {"/apps/parrotfish-keyboard/language-keys": true, "/apps/parrotfish-keyboard/languages": "en de"}
            verify(byLabel(p, "Language keys").description !== none, "German has some")
            Dconf.values = {"/sailfish/text_input/active_layout": "parrotfish_greek.qml"}
            compare(byLabel(p, "Sticky key").description, "Only for the Latin layouts")
            verify(byLabel(p, "Sticky key").enabled, "enabled: the description says where it applies")
            verify(side.visible)
            p.destroy()
        }

        function test_appearance() {
            var p = load("ParrotfishAppearance.qml")
            compare(byLabel(p, "Key height in portrait").value, 85)
            compare(byLabel(p, "Key height in landscape").value, 100)
            var heights = [byLabel(p, "Key height in portrait"), byLabel(p, "Key height in landscape")]
            for (var h = 0; h < heights.length; ++h)
                compare([heights[h].minimumValue, heights[h].maximumValue, heights[h].stepSize], [80, 130, 5])
            Dconf.values = {"/apps/parrotfish-keyboard/key-height": "125"}
            compare(heights[0].value, 125, "taller than Jolla's")
            Dconf.values = {}
            compare(byLabel(p, "Space between keys").value, 5)
            var space = byLabel(p, "Space key width")
            compare(space.value, 100)
            compare([space.minimumValue, space.maximumValue, space.stepSize], [82, 118, 6])
            Dconf.values = {"/apps/parrotfish-keyboard/space-width": "200"}
            compare(space.value, 100)   // out of range: the default
            Dconf.values = {"/apps/parrotfish-keyboard/space-width": "112"}
            compare(space.value, 112)
            compare(byLabel(p, "Key fill").currentIndex, 0)
            compare(byLabel(p, "Key border").currentIndex, 0)
            verify(byLabel(p, "Long-press hint").checked)
            var tint = byLabel(p, "Key highlight")
            compare(tint.currentIndex, 1)   // Subtle
            verify(tint.enabled, "always: it says where it applies")
            compare(tint.description, "Language keys and numpad digits")
            Dconf.values = {"/apps/parrotfish-keyboard/numpad": true, "/apps/parrotfish-keyboard/accent-tint": "25"}
            compare(tint.currentIndex, 2)
            Dconf.values = {"/apps/parrotfish-keyboard/language-keys": true, "/apps/parrotfish-keyboard/accent-tint": "0"}
            verify(tint.enabled)
            compare(tint.currentIndex, 0)
            var field = find(p, function(i) { return i.__inputMethodExtensions !== undefined })
            verify(field !== null && field.__inputMethodExtensions.parrotfishNoLearning === true)
            p.destroy()
        }

        function test_languagesPage() {
            var p = load("ParrotfishLanguages.qml")
            // The Keyboards key unread: every alphabet with a language installed.
            compare(headers(p), ["Updates", "Latin", "Cyrillic", "Download"])
            compare(p.typed.join(" "), "en", "Cyrillic: none on unless the system's")
            verify(row(p, "en") && row(p, "en").on, "en"); verify(row(p, "ru") && !row(p, "ru").on, "ru"); verify(row(p, "it") && !row(p, "it").on, "it")
            verify(byLabel(p, "Tap a language to turn it on.") !== null, "Cyrillic, none on")
            verify(row(p, "fr", true) !== null && row(p, "uk", true) !== null && row(p, "el", true) !== null)
            verify(row(p, "fr") === null, "no switch for a language not installed")
            // Download: by alphabet.
            var groups = findAll(p, function(i) { return i.script !== undefined && i.count !== undefined })
            compare(groups.map(function(g) { return g.script }), ["Latn", "Cyrl", "Grek"])

            // Switches: only the tapped one's alphabet is written; the last
            // one off turns the alphabet off.
            row(p, "ru").clicked(null)
            compare(Dconf.values["/apps/parrotfish-keyboard/languages"], "ru", "Latin keeps its default")
            verify(byLabel(p, "Tap a language to turn it on.") === null)
            row(p, "it").clicked(null)
            compare(Dconf.values["/apps/parrotfish-keyboard/languages"], "en it ru")
            row(p, "en").clicked(null)
            compare(Dconf.values["/apps/parrotfish-keyboard/languages"], "it ru")
            row(p, "it").clicked(null)
            compare(Dconf.values["/apps/parrotfish-keyboard/languages"], "ru -Latn", "the last Latin one: off")
            compare(p.typed.join(" "), "ru")
            row(p, "ru").clicked(null)
            compare(Dconf.values["/apps/parrotfish-keyboard/languages"], "-Latn -Cyrl")
            verify(byLabel(p, "Tap a language to turn it on.") === null, "off: no line")
            compare(p.typed.join(" "), "", "nothing comes back")
            row(p, "en").clicked(null)
            compare(Dconf.values["/apps/parrotfish-keyboard/languages"], "en -Cyrl", "on again")
            Dconf.values = {}

            // Cyrillic's Keys: the switch key, or one language's rows.
            var keys = byLabel(p, "Keys")
            verify(keys !== null, "Cyrillic only")
            compare(keys.texts, ["Automatic", "Русский", "Українська", "Български"])
            compare(keys.currentIndex, 0)
            compare(keys.description, "A key on the keyboard switches between them", "none on")
            Dconf.values = {"/apps/parrotfish-keyboard/languages": "en ru"}
            compare(keys.description, "Русский keys", "one on (the only Cyrillic one installed here)")
            Dconf.values = {"/apps/parrotfish-keyboard/fixed-keys-jcuken": "bg"}
            compare(keys.currentIndex, 3)
            compare(keys.description, "", "a fixed choice: no line")
            Dconf.values = {}

            // Keyboards: the Greek layout on, the Cyrillic one off.
            Dconf.values = {"/sailfish/text_input/enabled_layouts": ["en.qml", "parrotfish.qml", "parrotfish_greek.qml"]}
            compare(headers(p), ["Updates", "Latin", "Cyrillic", "Greek", "Download"])
            verify(byLabel(p, "Turn on Auto (Кириллица) in Keyboards to type these.") !== null)
            verify(byLabel(p, "No languages yet: download one below.") !== null, "Greek")
            verify(!row(p, "ru").on, "Cyrillic off: its languages too")
            row(p, "ru").clicked(null)
            compare(Dconf.values["/apps/parrotfish-keyboard/languages"], undefined, "Cyrillic off: nothing happens")
            // A choice of an alphabet that is off is kept.
            var v = Object.assign({}, Dconf.values)
            v["/apps/parrotfish-keyboard/languages"] = "en ru"
            Dconf.values = v
            row(p, "it").clicked(null)
            compare(Dconf.values["/apps/parrotfish-keyboard/languages"], "en it ru")

            // Mobile data: the second tap downloads.
            MobileData.route = "cellular"
            verify(p.mobileData)
            row(p, "fr", true).clicked(null)
            compare(p.armed, "fr")
            p.destroy()
        }

        function test_updates() {
            var p = load("ParrotfishLanguages.qml")
            verify(row(p, "de", true) !== null, "de's update")
            compare(row(p, "de").language.source, "download", "tried first, though not this release's")
            compare(p.updateCount, 1)
            p.destroy()
        }

        function test_voice() {
            var p = load("ParrotfishVoice.qml")
            verify(byLabel(p, "Voice input") !== null)
            p.destroy()
            // The shared download face (DataDownload): nothing there, nothing running.
            compare(VoiceModel.state, "")
            compare(VoiceModel.error, "")
            verify(!VoiceModel.ready && VoiceModel.received === 0 && VoiceModel.diskUsage === 0)
            VoiceModel.cancel()
            VoiceModel.remove()
            verify(!VoiceModel.ready)
        }

        // The translation packs (run.sh: de current, nl an update, it
        // damaged).
        function test_translatePage() {
            var s = load("ParrotfishSettings.qml")
            verify(byLabel(s, "Translation") !== null, "row shown when the helper is installed")
            compare(byLabel(s, "Translation").value, "2 languages")
            compare(s.translationText(0), "No languages")
            compare(s.translationText(1), "1 language")
            byLabel(s, "Translation").clicked(null)
            verify(pageStack.pushed[pageStack.pushed.length - 1].indexOf("ParrotfishTranslate.qml") >= 0)
            s.destroy()
            var p = load("ParrotfishTranslate.qml")
            compare(headers(p), ["Installed", "Updates", "Download"])
            verify(packRow(p, "de", "installed") !== null)
            verify(packRow(p, "de", "update") === null && packRow(p, "de", "download") === null)
            verify(packRow(p, "nl", "installed") !== null)
            verify(packRow(p, "nl", "update") !== null)
            compare(packRow(p, "it", "installed").subtitle, "Damaged: tap to download again")
            verify(packRow(p, "fr", "download") !== null && packRow(p, "fr", "installed") === null)
            compare(packRow(p, "fr", "download").subtitle, "French · 52 MB")
            verify(byLabel(p, "Translate while you type, on the phone.") !== null)
            verify(byLabel(p, "Nothing you type is sent anywhere.") !== null)
            verify(byLabel(p, "English is included with any language.") !== null)
            verify(byLabel(p, "Between two languages other than English, the translation goes through English.") !== null)
            verify(byLabel(p, "Models by Mozilla (Firefox Translations), MPL 2.0.") !== null)
            // Delete asks first (remorse; not run: it would write a key).
            Remorse.last = null
            packRow(p, "de", "installed").removePack()
            verify(Remorse.last !== null, "remorse first")
            compare(Remorse.last.text, "Deleting Deutsch")
            // A download that failed on Wi-Fi, then mobile data: the first
            // tap still warns.
            packRow(p, "es", "download").clicked(null)
            tryCompare(packRow(p, "es", "download"), "subtitle", "No connection. Tap to continue")
            MobileData.route = "cellular"
            packRow(p, "es", "download").clicked(null)
            compare(p.armed, "es")
            compare(packRow(p, "es", "download").subtitle, "Mobile data: tap again to download (%1 MB)"
                    .arg(p.megabytes(packRow(p, "es", "download").pack.downloadSize)))
            compare(TranslatePacks.jobs["es"].state, "failed", "no new download")
            compare(TranslatePacks.jobs["es"].error, "network test")
            TranslatePacks.cancel("es")
            packRow(p, "fr", "download").clicked(null)
            compare(p.armed, "fr", "first tap on mobile data only warns")
            compare(TranslatePacks.jobs["fr"], undefined)
            compare(packRow(p, "fr", "download").subtitle, "Mobile data: tap again to download (52 MB)")
            compare(p.errorText("space 130000000"), "Not enough space (needs 130 MB)")
            compare(p.errorText("unavailable model.enfr.intgemm.alphas.bin"), "No longer available: update the keyboard")
            compare(p.errorText("checksum x"), "The file did not match and was removed")
            compare(p.errorText("network timeout"), "No connection. Tap to continue")
            compare(p.errorText("write x"), "Could not write the files")
            compare(p.jobText({"state": "verifying"}, 1), "Checking...")
            compare(p.jobText({"state": "downloading", "received": 1500000, "total": 52000000}, 1), "1.5 of 52 MB")
            // Until the downloader exits: failed with no error yet; then "".
            compare(p.jobText({"state": "failed", "received": 0, "total": 0}, 52000000), "0.0 of 52 MB")
            compare(p.jobText({"state": ""}, 1), "")
            p.destroy()
        }

        function test_learned() {
            var p = load("ParrotfishLearned.qml", {"learned": Qt.createQmlObject(
                "import Parrotfish.Keyboard 1.0; LearnedWords {}", root)})
            verify(byLabel(p, "Learned words") !== null)
            p.destroy()
        }

        // A learned word is shown as typed: no markup, no images fetched.
        function test_learnedPlainText() {
            var words = Qt.createQmlObject('import QtQuick 2.15; ListModel {'
                + ' ListElement { word: "<b>x</b>"; language: "en"; languageName: "English" } }', root)
            var p = load("ParrotfishLearned.qml", {"learned": words})
            tryVerify(function() { return labelOf(p, "<b>x</b>") !== null }, 3000, "the word's label")
            compare(labelOf(p, "<b>x</b>").textFormat, Text.PlainText)
            p.destroy()
            words.destroy()
        }

        // Names and texts from the data and the downloads are shown as they are.
        function test_languagesPlainText() {
            var p = load("ParrotfishLanguages.qml")
            var en = row(p, "en")
            verify(labelOf(en, en.language.name) !== null, "en's name")
            compare(labelOf(en, en.language.name).textFormat, Text.PlainText, "en's name")
            verify(labelOf(en, p.source(en.language)) !== null, "en's source")
            compare(labelOf(en, p.source(en.language)).textFormat, Text.PlainText, "en's source")
            var fr = row(p, "fr", true)
            verify(labelOf(fr, fr.language.name) !== null, "fr's name")
            compare(labelOf(fr, fr.language.name).textFormat, Text.PlainText, "fr's name")
            var zh = find(p, function(i) { return i.code === "zh-Hans" && i.languagesPage !== undefined })
            verify(zh !== null && labelOf(zh, ChineseData.name) !== null, "the pinyin data's name")
            compare(labelOf(zh, ChineseData.name).textFormat, Text.PlainText, "the pinyin data's name")
            p.destroy()
        }

        // The page's Keys choice has the layout's rows (arrangements.js).
        function test_keySets() {
            var p = load("ParrotfishLanguages.qml")
            for (var script in p.keySets)
                compare(p.keySets[script].codes, Arr.keySets(p.keySets[script].layout), script)
            compare(p.languageName("uk"), "Українська")
            p.destroy()
        }

        // The pinyin data (run.sh: Chinese input installed, nothing downloaded).
        function test_chineseData() {
            verify(ChineseData.installed && !ChineseData.ready)
            verify(ChineseData.downloadSize > 30000000, ChineseData.downloadSize)
            var p = load("ParrotfishLanguages.qml")
            var item = find(p, function(i) { return i.code === "zh-Hans" && i.languagesPage !== undefined })
            verify(item !== null, "the row under Download")
            var labels = findAll(item, function(i) { return i.text !== undefined && String(i.text).indexOf("拼音") >= 0 })
            verify(labels.length === 1 && labels[0].text.indexOf("MB") > 0, labels.length ? labels[0].text : "none")
            verify(headers(p).indexOf("Download") >= 0, headers(p))
            p.destroy()
        }

        // An older download than the pins' tag: an update, with the Latin ones;
        // the installed row stays. Deleted at the end.
        function test_chineseUpdate() {
            var version = new XMLHttpRequest()
            version.open("PUT", Qt.resolvedUrl("../home/.local/share/parrotfish-keyboard/dictionaries/zh-Hans/version"),
                         false)
            version.send("chinese-0\n")
            verify(ChineseData.ready && ChineseData.downloaded && ChineseData.update)
            var p = load("ParrotfishLanguages.qml")
            verify(headers(p).indexOf("Updates") >= 0, headers(p))
            verify(find(p, function(i) { return i.code === "zh-Hans" && i.get !== undefined }) !== null,
                   "the update row")
            var installed = find(p, function(i) { return i.code === "zh-Hans" && i.removeData !== undefined
                                                         && i.get === undefined })
            verify(installed !== null, "the installed row")
            verify(labelOf(installed, ChineseData.name) !== null, "its name")
            compare(labelOf(installed, ChineseData.name).textFormat, Text.PlainText, "its name, as it is")
            verify(p.updateBytes >= ChineseData.downloadSize, p.updateBytes)
            p.destroy()
            var stamp = Qt.createQmlObject("import Nemo.Configuration 1.0; ConfigurationValue {"
                + " key: '/apps/parrotfish-keyboard/dictionaries-changed'; defaultValue: '' }", root)
            ChineseData.remove()
            verify(!ChineseData.ready, "deleted")
            stamp.value = undefined
            stamp.destroy()
        }

        // Chinese has its own files (run.sh seeds a count): listed, and
        // cleared through Clear one language, whose page is gone by the time
        // the remorse runs.
        function test_learnedChinese() {
            var learned = Qt.createQmlObject("import Parrotfish.Keyboard 1.0; LearnedWords {}", root)
            function codes() {
                return learned.languages().map(function(l) { return l.code + ":" + l.name })
            }
            verify(codes().indexOf("zh-Hans:中文") >= 0, codes())
            var p = load("ParrotfishLearned.qml", {"learned": learned})
            byLabel(p, "Clear one language…").clicked()
            var chooser = pageStack.created[pageStack.created.length - 1]
            verify(chooser !== undefined, "the language page")
            var item = null
            tryVerify(function() {
                item = find(chooser, function(i) { return i.text === "中文" })
                return item !== null
            })
            Remorse.last = null
            item.parent.clicked(null)
            wait(0)
            verify(Remorse.last !== null, "remorse first")
            compare(Remorse.last.text, "Clearing 中文")
            Remorse.last.fn()
            verify(codes().indexOf("zh-Hans:中文") < 0, codes())   // the keyboard is told: run.sh checks
            p.destroy()
            learned.destroy()
        }

        // KeyboardInfo reads the real dconf (run.sh seeds autocorrect,
        // languages, number-row in a private session).
        function test_diagnostics() {
            var p = load("ParrotfishDiagnostics.qml", {"info": Qt.createQmlObject(
                "import Parrotfish.Keyboard 1.0; KeyboardInfo {}", root)})
            verify(p.text.indexOf("Parrotfish dev") === 0, p.text)
            verify(p.text.indexOf("\nautocorrect normal\n") >= 0, p.text)
            verify(p.text.indexOf("\nnumber-row false\n") >= 0, p.text)
            verify(p.text.indexOf("\nenabled_layouts ") >= 0, p.text)
            verify(p.text.indexOf("\nkey-fill -\n") >= 0, p.text)
            compare(p.text.indexOf("tool-row"), -1, "the retired setting is not listed")
            verify(p.text.indexOf("\ntools -\n") >= 0, p.text)
            verify(p.text.indexOf("\nedit-panel -\n") >= 0, p.text)
            verify(p.text.indexOf("\ndictionaries ") >= 0, p.text)
            verify(labelOf(p, p.text) !== null, "the text's label")
            compare(labelOf(p, p.text).textFormat, Text.PlainText, "the text as it is")
            p.destroy()
        }

        // Back to Jolla's keyboards asks first, then leaves only Jolla's
        // layouts enabled and one of them in use; Restart keyboard is there.
        function test_stockAndRestart() {
            compare(KeySettings.stockLayouts(["en.qml", "parrotfish.qml", "bg.qml", "parrotfish_jcuken.qml"]),
                    ["en.qml", "bg.qml"])
            compare(KeySettings.stockLayouts(["parrotfish.qml"]), ["en.qml"], "none left: English")
            compare(KeySettings.stockLayouts(undefined), ["en.qml"])
            compare(KeySettings.stockLayouts(["emojis.qml", "parrotfish.qml"]), ["en.qml", "emojis.qml"],
                    "only emoji left: English first, as Jolla's Keyboards page wants letters")
            compare(KeySettings.stockActive(["en.qml", "bg.qml"], "bg.qml"), "bg.qml", "one of Jolla's in use: kept")
            compare(KeySettings.stockActive(["emojis.qml", "bg.qml"], "parrotfish.qml"), "bg.qml", "else letters")
            Dconf.values = {"/sailfish/text_input/enabled_layouts": ["en.qml", "parrotfish.qml", "bg.qml"],
                            "/sailfish/text_input/active_layout": "parrotfish.qml"}
            var s = load("ParrotfishSettings.qml")
            verify(byLabel(s, "Restart keyboard") !== null)
            Remorse.last = null
            byLabel(s, "Back to Jolla's keyboards").clicked()
            verify(Remorse.last !== null, "remorse first")
            compare(Remorse.last.text, "Parrotfish keyboards off")
            compare(Dconf.values["/sailfish/text_input/active_layout"], "parrotfish.qml", "not before the timer")
            Remorse.last.fn()
            compare(Dconf.values["/sailfish/text_input/enabled_layouts"], ["en.qml", "bg.qml"])
            compare(Dconf.values["/sailfish/text_input/active_layout"], "en.qml")
            Dconf.values = {"/sailfish/text_input/enabled_layouts": ["en.qml", "parrotfish.qml", "bg.qml"],
                            "/sailfish/text_input/active_layout": "bg.qml"}
            byLabel(s, "Back to Jolla's keyboards").clicked()
            Remorse.last.fn()
            compare(Dconf.values["/sailfish/text_input/active_layout"], "bg.qml", "the one in use stays")
            s.destroy()
            Dconf.values = {}
        }

        // The field to try the keyboard in: a tap places the cursor, a long
        // press selects the word, as in Silica's fields. No input method here:
        // that it gets the word being typed first shows only on a device.
        function test_previewField() {
            var page = load("ParrotfishGestures.qml")
            var field = find(page, function(i) { return i.selectWord !== undefined })
            field.text = "one three"
            var three = field.positionToRectangle(6)
            mouseClick(field, three.x, three.y + three.height / 2)
            compare(field.cursorPosition, 6)
            verify(field.activeFocus)
            compare(field.selectedText, "")
            mousePress(field, three.x, three.y + three.height / 2)
            tryCompare(field, "selectedText", "three", 2000)
            mouseRelease(field, three.x, three.y + three.height / 2)
            compare(field.selectedText, "three", "stays")
            page.destroy()
        }

        // The daily check for a newer release: on unless switched off, with
        // the key shared with the author's other add-ons.
        function test_updateCheck() {
            var s = load("ParrotfishSettings.qml")
            var check = byLabel(s, "Check for updates")
            verify(check !== null, "the switch")
            verify(check.checked, "on by default")
            verify(check.description.indexOf("asks GitHub") >= 0, check.description)
            check.clicked()
            compare(Dconf.values["/apps/sfupdate/enabled"], false)
            verify(!check.checked)
            check.clicked()
            compare(Dconf.values["/apps/sfupdate/enabled"], true)
            verify(check.checked)
            s.destroy()
        }

        // Reset asks first (remorse), then unsets every key, hidden and
        // old ones too (run.sh seeds sticky-key and key-tuning, and checks
        // that nothing is left afterwards).
        function test_resetAndReport() {
            var s = load("ParrotfishSettings.qml")
            var info = Qt.createQmlObject("import Parrotfish.Keyboard 1.0; KeyboardInfo {}", root)
            byLabel(s, "Reset").clicked()
            verify(Remorse.last !== null, "remorse first")
            compare(Remorse.last.text, "Settings back to defaults")
            verify(info.diagnostics().indexOf("\nautocorrect normal\n") >= 0, "not before the timer")
            Remorse.last.fn()
            var text = info.diagnostics()
            verify(text.indexOf("\nautocorrect -\n") >= 0, text)
            verify(text.indexOf("\nnumber-row -\n") >= 0, text)
            verify(text.indexOf("\nlanguages -\n") >= 0, "languages too: " + text)
            s.destroy()
        }
    }
}
