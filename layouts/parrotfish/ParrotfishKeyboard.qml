// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// A Parrotfish layout: the engine picks the language among the typing
// languages of its script. Each of Jolla's entries (layouts_parrotfish.conf)
// is this with its `arrangementKey` (arrangements.js).
import QtQuick 2.6
import Sailfish.Silica 1.0
import com.meego.maliitquick 1.0
import Nemo.Configuration 1.0
import com.jolla.keyboard 1.0
import Parrotfish.Keyboard 1.0
import "../.."
import "arrangements.js" as Arrangements
import "handlerchoice.js" as HandlerChoice
import "emoji"
import "translate"
import "voice"
import "clipboard"
import "edit"

KeyboardLayout {
    id: parrotfishLayout

    // The numpad on the symbol view's first page, instead of the number row.
    readonly property bool numpadOn: numpadConfig.value === true || numpadConfig.value === "true"
    // Not in split landscape, which keeps Jolla's page.
    readonly property bool numpadShown: numpadOn && _rowsShown && !splitActive
                                        && attributes.inSymView && !attributes.inSymView2
    // Later: the bottom row's numpad keys follow it by binding.
    onNumpadShownChanged: _relayoutLater.restart()
    // Its keys (Arrangements.latinNumpad; other scripts: Arrangements.numpad).
    readonly property var numpad: arrangement.numpad ? arrangement.numpad : Arrangements.numpad
    onNumpadChanged: if (_numpadKeys.length > 0) _buildNumpad()
    // The number row, number-row-height percent as tall as the other rows.
    readonly property bool numberRowOn: !numpadOn && KeySettings.numberRowOn(numberRowConfig.value,
                                                                            numberRowLandscapeConfig.value, portraitMode)
    readonly property int numberRowPercent: {
        var p = parseInt(numberRowHeightConfig.value)
        return p >= 40 && p <= 100 ? p : 75
    }
    // Off: Jolla's rows (arrangements.js).
    readonly property bool stickyOn: KeySettings.stickyOn(stickyOnConfig.value)
    // The keys: set by each entry's file.
    property string arrangementKey: "qwerty"
    // Its script (Latn, Cyrl, Grek; Hans: Chinese, converted by the CJK
    // handler): the typing languages of this layout.
    readonly property string script: Arrangements.scriptOf(arrangementKey)
    // The typing language whose own rows are shown (uk.qml's, bg.qml's on the Cyrillic layout), or "".
    readonly property string _variant: script !== "Latn" ? Arrangements.variantOf(arrangementKey, groupLanguage) : ""
    on_VariantChanged: if (_numpadKeys.length > 0) _buildNumpad()   // its numpad menus (numpadMenu)
    // The language the switch key shows the keys of, or "" for no key
    // (Arrangements.keysShown). The keys change only by that key.
    property string _switchTo: ""
    // Other scripts: the language of the keys shown, a hint for the engine
    // (none for rows of a language not typed in).
    readonly property string keysLanguage: script !== "Latn" ? _keysLanguage : ""
    // Other scripts: the spacebar's label (BottomRow), the rows' language (ru, uk, bg; el); with
    // none of the script typed in, the rows' name (as Latin's), with the language
    // where the name doesn't tell the rows apart: ЙЦУКЕН (uk).
    readonly property string rowsLabel: script === "Latn" ? ""
                                        : _scriptTyped ? groupLanguage
                                        : Arrangements.keySets(arrangementKey).length > 1 && groupLanguage !== ""
                                          ? arrangementName + " (" + groupLanguage + ")" : arrangementName
    // Shorter forms of rowsLabel for a narrow spacebar, shortest last.
    readonly property var rowsShortLabels: script === "Latn" || groupLanguage === "" || rowsLabel === groupLanguage ? []
                                           : rowsLabel === arrangementName ? [groupLanguage]
                                           : [arrangementName + "<br>" + groupLanguage, groupLanguage]
    property bool _scriptTyped: false
    property string _keysLanguage: ""
    readonly property var arrangement: Arrangements.get(arrangementKey, numberRowOn, stickyOn,
                                                        languageKeysOn ? "full" : _singleKeyOn ? "single" : "",
                                                        _anyLastRowLetter, _variant, _switchTo, _keysLeft)
    readonly property bool _keysLeft: KeySettings.keysLeft(keysSideConfig.value, stickyOn, languageKeysConfig.value,
                                                           oldStickySideConfig.value, oldLanguageSideConfig.value)

    // The language keys' language (LANG.language's extra-keys, or single-key
    // for the Single key): the one the
    // handler remembers (last-language), so that they change between words.
    property string groupLanguage: ""
    readonly property string groupLetters: groupLanguage === "" ? ""
                                           : _singleKeyOn ? Languages.singleKey(groupLanguage)
                                           : Languages.extraKeys(groupLanguage)
    property bool _anyGroupLanguage: false
    // A typing language has a letter for the sticky key's place (the 5th of
    // its extra-keys).
    property bool _anyLastRowLetter: false
    readonly property string _languageKeys: KeySettings.languageKeys(languageKeysConfig.value, stickyOn)
    readonly property bool languageKeysOn: _languageKeys === "full"
                                           && _anyGroupLanguage && script === "Latn"
    // The Single key setting: one language key in the sticky key's place, an
    // apostrophe for a language without a letter for it; with the sticky key
    // on, the letter is on the sticky key's long press.
    readonly property bool _singleKeyOn: _languageKeys === "single" && script === "Latn"
    on_SingleKeyOnChanged: _updateGroupLanguage()
    // Bumped when letters change in place: the handler's check compares places only.
    property int keysRevision: 0
    onGroupLettersChanged: keysRevision++
    // Shown on the spacebar until the engine knows the language.
    readonly property string arrangementName: arrangement.name

    // Until a long press opens a menu, in ms (Jolla's: 500).
    readonly property int longPressDelay: {
        var ms = parseInt(longPressDelayConfig.value)
        return ms >= 250 && ms <= 800 ? ms : 400
    }

    // Key backgrounds (parrotfish/KeyBackground.qml).
    property string keyFill: keyFillConfig.value
    property string keyBorder: keyBorderConfig.value
    // The mark on keys with a long-press menu (parrotfish/LongPressHint.qml).
    readonly property bool longPressHint: longPressHintConfig.value !== "off"
    // The comma's and the period's long-press menus, by typing language.
    readonly property var punctuation: Languages.punctuation(_typingLanguages)
    // The accented letters the long-press menus show first; a change rebuilds the rows.
    readonly property string accentLetters: Languages.menuLetters(_typingLanguages)
    // No typing language installed for the script: every accent shows, none behind ›.
    readonly property bool allAccents: {
        var revision = Languages.revision
        return Languages.typing(languagesConfig.value, script).length === 0
    }
    // Read from the sources, not a property bound to them: a build runs in
    // their change handlers, before such a property has followed.
    function _menuLetters() {
        return allAccents ? null : accentLetters
    }
    // The accents a long press starts on: the text's language's, as the
    // language keys pick it; null with no language installed.
    readonly property bool accentFirst: accentFirstConfig.value === true || accentFirstConfig.value === "true"
    readonly property var startLetters: {
        if (allAccents)
            return null
        var revision = Languages.revision
        var codes = Languages.typing(languagesConfig.value, script)
        var last = String(lastLanguageConfig.value)
        return Languages.menuLetters([codes.indexOf(last) >= 0 ? last : codes[0]])
    }
    // The language keys' menus and start: the letters of the language they show.
    readonly property var groupMenuLetters: {
        if (allAccents)
            return null
        var revision = Languages.revision
        return Languages.menuLetters([groupLanguage])
    }
    // Again after a download changes the default (revision).
    readonly property var _typingLanguages: {
        var revision = Languages.revision
        return Languages.selected(languagesConfig.value, script)
    }

    // The language letter the sticky key offers besides its signs (letterSlot), or "".
    readonly property string _stickyLetter: {
        var rows = arrangement.rows
        for (var r = 0; r < rows.length; ++r)
            for (var i = 0; i < rows[r].keys.length; ++i)
                if (rows[r].keys[i].letterSlot !== undefined)
                    return _slotLetter(rows[r].keys[i].letterSlot, "")
        return ""
    }
    // The sticky key's caption: the sign last picked from its long press, or
    // the language letter ("letter": it follows the language).
    readonly property string stickySign: {
        var v = String(stickyConfig.value)
        if (v === "letter")
            return _stickyLetter !== "" ? _stickyLetter : "'"
        return v.length === 1 && Arrangements.stickySigns.indexOf(v) >= 0 ? v : "'"
    }
    onStickySignChanged: keysRevision++

    // The row height in percent of Jolla's, in the current orientation.
    readonly property int keyHeightPercent: _percent(portraitMode ? keyHeightConfig.value
                                                                  : keyHeightLandscapeConfig.value,
                                                     portraitMode ? 85 : 100)

    // The spacebar's width in percent of Jolla's (BottomRow.qml): 82-118.
    readonly property int spaceWidthMaxPercent: 118
    readonly property int spaceWidthPercent: {
        var p = parseInt(spaceWidthConfig.value)
        return p >= 82 && p <= spaceWidthMaxPercent ? p : 100
    }

    // The space around each key background, a share of the row height
    // (Jolla's fixed padding took a third of an 80% row).
    readonly property real _gapShare: {
        var p = parseFloat(keyGapConfig.value)
        return p >= 0 && p <= 20 ? p / 100 : 0.05
    }
    readonly property int keyGap: Math.max(1, Math.round(keyHeight * _gapShare))
    // The highlight tint of language keys and numpad digits; 0: as the other keys.
    readonly property real accentTint: {
        var p = parseFloat(accentTintConfig.value)
        return p >= 0 && p <= 100 ? p / 100 : 0.15
    }

    readonly property bool narrowEnds: Arrangements.narrowEnds(arrangement)

    // Keys in the bottom letter row: in split landscape, with six on a half,
    // Shift and Backspace are as wide as a letter.
    property int _row3Count: 0
    // The letter keys of the bottom letter row (language and sticky keys too).
    function row3Letters() {
        return arrangement.rows[arrangement.rows.length - 1].keys.length
    }
    function endWidth() {
        return splitActive && _row3Count >= 11 ? (width - avoidanceWidth) / 12
                                               : narrowEnds ? shiftKeyWidthNarrow : shiftKeyWidth
    }

    // The emoji panel (emoji/EmojiPanel.qml) instead of the rows.
    property bool emojiView: false
    // No emoji in passwords, e-mail and web addresses: the bar's button and
    // the split's key go, an open panel closes (the split row is laid out
    // again: Jolla reads a key's `active` only then).
    readonly property bool emojiAllowed: !_fieldKind.password
                                         && MInputMethodQuick.contentType === Maliit.FreeTextContentType
    // Split landscape's emoji key (EmojiButtonKey) is there: a hold on it
    // opens the tool line. Without it the middle column has a toggle.
    readonly property bool splitEmojiKey: splitActive && emojiAllowed
    onEmojiAllowedChanged: {
        if (!emojiAllowed)
            emojiView = false
        if (splitActive)
            _relayoutLater.restart()
    }
    // The clipboard history (clipboard/ClipboardPanel.qml) instead of the rows,
    // while the switch is on: not in password fields, nor where the app
    // doesn't take pasting.
    property bool clipboardView: false
    readonly property bool clipboardHistoryOn: clipboardHistoryConfig.value === true
                                               || clipboardHistoryConfig.value === "true"
    readonly property bool clipboardAllowed: clipboardHistoryOn && !_fieldKind.password
                                             && !MInputMethodQuick.extensions.pasteDisabled
    onClipboardAllowedChanged: if (!clipboardAllowed) clipboardView = false
    onClipboardViewChanged: if (clipboardView) _closePanelsFor("clipboard")
    // One panel at a time (Tools.panelsClosedBy): two would stack, the
    // keyboard twice as tall.
    function _closePanelsFor(opened) {
        var closed = Tools.panelsClosedBy(opened)
        if (closed.indexOf("emoji") >= 0)
            emojiView = false
        if (closed.indexOf("clipboard") >= 0)
            clipboardView = false
        if (closed.indexOf("edit") >= 0)
            editView = false
        if (closed.indexOf("translate") >= 0 && translateSession)
            translateSession.end()
    }
    // The text editing panel (edit/EditPanel.qml) instead of the rows, while
    // its switch is on, not during voice input nor a Chinese composition
    // (toolsBlocked). The bar's edit button opens it. Open, the handler
    // treats it as the slide on the spacebar: the word being typed goes in
    // as typed, and no word is taken back while the cursor moves.
    property bool editView: false
    readonly property bool editPanelOn: editPanelConfig.value !== false && editPanelConfig.value !== "false"
    readonly property bool editAllowed: editPanelOn && !toolsBlocked
    onEditAllowedChanged: if (!editAllowed) editView = false
    // Asked first (EditSession): refused, the panel stays shut and the
    // other panels stay open.
    onEditViewChanged: {
        if (editView) {
            if (editSession.begin(_handlerInUse))
                _closePanelsFor("edit")
            else
                editView = false
        } else {
            editSession.end()
        }
    }
    property QtObject editSession: EditSession {}
    ConfigurationValue {
        id: editPanelConfig
        key: "/apps/parrotfish-keyboard/edit-panel"   // true (the default), false
        defaultValue: true
    }
    // Where the bar ends, from the layout's top (the Chinese candidate grid).
    readonly property int barBottom: splitActive ? 0 : Theme.itemSizeSmall
    useTopItem: !splitActive
    readonly property var _handlerInUse: typeof keyboard !== "undefined" ? keyboard.inputHandler : null

    // The smart bar's state (plugin/qml/ToolsBar.qml in the handlers' bars
    // reads it, the rules are tools.js). The tool line: the tools setting's
    // entries available here (Tools.line); a password field: edit only. The
    // clipboard and editing panels close the translation strip and drop its
    // text: left out while it is open.
    readonly property var toolsLine: Tools.line(toolsConfig.value, {
        "emoji": emojiAllowed, "clipboard": clipboardAllowed && !stripOpen, "edit": editPanelOn && !stripOpen,
        "voice": voiceEnabled && !!_handlerInUse && typeof _handlerInUse.startVoice === "function",
        "translate": Translator.available && translateAllowed && !!translateSession && !!_handlerInUse
                     && typeof _handlerInUse.translateBegin === "function"
    })
    // The tool whose panel (or the translation strip) is open: lit in the line.
    readonly property string openTool: Tools.openTool(emojiView, clipboardView, voiceView, editView, stripOpen)
    readonly property bool toolsBlocked: !!_handlerInUse && _handlerInUse.toolsBlocked === true
    // The bar's quick slot and end control on the added keys' side.
    readonly property bool toolsLeft: _keysLeft
    // The tool line asked for with the toggle (the bar sets it): until the
    // next character key, another field or the keyboard hides.
    property bool toolsLatched: false
    // The automatic tool line (an empty field, a field that never predicts)
    // closed with its end control (the bar sets it): until another field,
    // the keyboard hides, the field is emptied, the translation strip opens
    // or closes or another layout is shown; not on every key.
    property bool toolsDismissed: false
    // When a character key was last pressed (Clock, ms): a tool tap this
    // soon is a stray hit (Tools.tapCounts).
    property double lastCharacterPress: 0
    // The handler's fact, as its bar has it: the field it types into (the
    // strip's while it is open) reported that it holds nothing, and nothing
    // was sent since.
    readonly property bool _fieldEmpty: !!_handlerInUse && _handlerInUse.fieldEmpty === true
    on_FieldEmptyChanged: if (_fieldEmpty) toolsDismissed = false
    function runTool(tool, held) {
        if (tool === "emoji") {
            emojiView = !emojiView
        } else if (tool === "clipboard") {
            clipboardView = !clipboardView
        } else if (tool === "edit") {
            editView = !editView
        } else if (tool === "voice") {
            if (_handlerInUse && typeof _handlerInUse.startVoice === "function")
                _handlerInUse.startVoice()
        } else if (tool === "translate") {
            if (translateSession.open)
                translateSession.end()
            else if (toolsLine.indexOf("translate") >= 0)
                translateSession.begin(_handlerInUse)
        }
    }
    ConfigurationValue {
        id: toolsConfig
        key: "/apps/parrotfish-keyboard/tools"   // tool ids, space separated ("": Tools.defaultOrder)
        defaultValue: ""
    }
    // For the handler's clipboard history: a password field, also once shown.
    readonly property bool passwordField: _fieldKind.password
    // The strip's field became one, by its hints alone too (the session
    // hears only of hidden text): closed, nothing more is sent.
    onPasswordFieldChanged: if (passwordField && translateSession) translateSession.drop()
    ConfigurationValue {
        id: clipboardHistoryConfig
        key: "/apps/parrotfish-keyboard/clipboard-history"   // false (the default), true
        defaultValue: false
    }
    // Voice input's panel (voice/VoicePanel.qml) instead of the rows.
    property bool voiceView: false
    // Here, not in runTool: the handler sets it, also when voice comes back.
    // The strip's language picker closes too (the strip stays).
    onVoiceViewChanged: {
        if (voiceView) {
            _closePanelsFor("voice")
            pickerOpen = false
        }
    }
    // The voice package and its model are installed, and voice isn't off.
    // Not on the Chinese layout: the speech model has no Chinese.
    readonly property bool voiceEnabled: Voice.available && voiceConfig.value !== false && voiceConfig.value !== "false"
                                         && script !== "Hans"
    // The spacebar's long-press menu (voice) is open: the slide on the
    // spacebar leaves the touch to it.
    readonly property bool spaceMenuOpen: layoutMenu.open
    ConfigurationValue {
        id: voiceConfig
        key: "/apps/parrotfish-keyboard/voice"
        defaultValue: true
    }
    // Jolla's keyboard has no switch for automatic capitals: off, its
    // autocaps is set back to false while this layout is in use.
    readonly property bool automaticCapitals: autocapsConfig.value !== false && autocapsConfig.value !== "false"
                                              && script !== "Hans"
    readonly property bool layoutInUse: typeof keyboard !== "undefined" && keyboard.layout === parrotfishLayout
    onAutomaticCapitalsChanged: _updateAutocaps()
    onLayoutInUseChanged: {
        if (!layoutInUse) {
            emojiView = false
            clipboardView = false
            editView = false
            toolsLatched = false
            toolsDismissed = false
        }
        _updateAutocaps()
    }
    function _updateAutocaps() {
        if (typeof keyboard === "undefined")
            return
        if (layoutInUse && !automaticCapitals)
            keyboard.autocaps = false
        else if (typeof keyboard.applyAutocaps === "function")
            keyboard.applyAutocaps()
    }
    ConfigurationValue {
        id: autocapsConfig
        key: "/apps/parrotfish-keyboard/automatic-capitals"   // true (the default), false
        defaultValue: true
    }
    // Swiping off (also with swipe typing on, and while the text editing
    // panel is open, where a held arrow's finger drifts), and swiping on until
    // the shown layout's SwipeGate opens: a drag threshold longer than the
    // keyboard while a Parrotfish layout is shown, whichever handler the field
    // gets. Jolla keeps neighbouring layouts loaded: all write the same value.
    readonly property real _dragThreshold: {
        if (typeof keyboard === "undefined")
            return 0
        var ours = keyboard.layout && keyboard.layout.arrangementKey !== undefined
        return ours && (swipeConfig.value === "off" || swipeTyping || keyboard.layout.editView === true || keyboard.layout.swipeOpen !== true)
                ? Math.max(keyboard.width, keyboard.height) : _jollaDragThreshold
    }
    readonly property real _jollaDragThreshold: Theme.startDragDistance * 2   // jolla-keyboard.qml's
    on_DragThresholdChanged: _applyDragThreshold()
    function _applyDragThreshold() {
        if (_dragThreshold > 0 && keyboard.dragThreshold !== _dragThreshold)
            keyboard.dragThreshold = _dragThreshold
    }
    Component.onDestruction: {
        if (typeof keyboard !== "undefined" && (!keyboard.layout || keyboard.layout === parrotfishLayout))
            keyboard.dragThreshold = _jollaDragThreshold
    }
    ConfigurationValue {
        id: swipeConfig
        key: "/apps/parrotfish-keyboard/swipe"   // normal, off (anything else: normal)
        defaultValue: "normal"
    }
    // Greek ends a question with ; which Jolla's automatic capitals don't
    // know: checked after Jolla's (KeyboardBase.applyAutocaps).
    Timer {
        id: greekCapsCheck
        interval: 5
        onTriggered: {
            if (!parrotfishLayout.layoutInUse || !parrotfishLayout.automaticCapitals || keyboard.autocaps
                    || !MInputMethodQuick.surroundingTextValid || MInputMethodQuick.hiddenText)
                return
            var text = MInputMethodQuick.surroundingText.substring(0, MInputMethodQuick.cursorPosition)
            if (/[\u0370-\u03ff\u1f00-\u1fff][;\u037e] $/.test(text))
                keyboard.autocaps = true
        }
    }
    Connections {
        target: parrotfishLayout.script === "Grek" ? MInputMethodQuick : null
        onCursorPositionChanged: greekCapsCheck.restart()
    }

    Connections {
        target: typeof keyboard !== "undefined" ? keyboard : null
        onAutocapsChanged: {
            if (keyboard.autocaps && parrotfishLayout.layoutInUse && !parrotfishLayout.automaticCapitals)
                keyboard.autocaps = false
        }
        // Jolla's handlers have no emoji button to close the panel with.
        onInputHandlerChanged: {
            parrotfishLayout.emojiView = false
            parrotfishLayout.clipboardView = false
            parrotfishLayout.editView = false
        }
    }
    readonly property bool _rowsShown: !emojiView && !voiceView && !clipboardView && !editView && !pickerOpen
    // The strip's language picker (translate/LanguageGrid.qml) instead of
    // the rows, and the side it picks: "from" or "to".
    property bool pickerOpen: false
    property string pickerSide: "from"
    onPickerOpenChanged: if (pickerOpen) emojiView = false
    // Read when the panel opens, so that they don't move while it's open.
    property var emojiRecent: []
    onEmojiViewChanged: {
        if (emojiView) {
            pickerOpen = false
            emojiRecent = EmojiUtil.recentList(emojiRecentConfig.value)
            _closePanelsFor("emoji")
        }
    }
    // An emoji typed (the handlers tell); not from the settings' preview
    // field (parrotfishNoLearning).
    function emojiUsed(emoji) {
        var extensions = MInputMethodQuick.extensions
        if (extensions && extensions.parrotfishNoLearning)
            return
        emojiRecentConfig.value = EmojiUtil.recentUse(emojiRecentConfig.value, emoji)
    }
    function emojiForget(emoji) {
        emojiRecentConfig.value = EmojiUtil.recentForget(emojiRecentConfig.value, emoji)
        emojiRecent = EmojiUtil.recentList(emojiRecentConfig.value)
    }
    // The variant last picked per emoji ({ emoji: variant }).
    readonly property var emojiPicked: EmojiUtil.pickedMap(emojiPickedConfig.value)
    function emojiPick(emoji, variant) {
        emojiPickedConfig.value = EmojiUtil.pick(emojiPickedConfig.value, emoji, variant)
    }

    // The keys this layout created, per letter row, and in the number row.
    property var _createdKeys: [[], [], []]
    property var _numberKeys: []

    splitSupported: true

    onArrangementChanged: _build()
    onAccentLettersChanged: _build()
    onAllAccentsChanged: _build()
    Component.onCompleted: {
        _updateGroupLanguage()
        _build()
        _buildNumpad()
        if (layoutInUse && !automaticCapitals)
            keyboard.autocaps = false
        _applyDragThreshold()
        if (String(keysSideConfig.value) === "")
            keysSideConfig.value = _keysLeft ? "left" : "right"   // 1.6.0's sides, kept once
    }

    function _updateGroupLanguage() {
        var codes = Languages.selected(languagesConfig.value, script)
        if (script !== "Latn") {
            codes = Languages.typing(languagesConfig.value, script)   // installed ones only
            var shown = Arrangements.keysShown(arrangementKey, codes, String(fixedKeysConfig.value),
                                               String(keysConfig.value), String(lastLanguageConfig.value))
            groupLanguage = shown.language
            _switchTo = shown.switchTo
            _keysLanguage = codes.indexOf(shown.language) >= 0 ? shown.language : ""
            _scriptTyped = codes.length > 0
            _anyGroupLanguage = false
            _anyLastRowLetter = false
            return
        }
        var claim = [], lastRow = false
        for (var i = 0; i < codes.length; ++i) {
            var letters = _singleKeyOn ? Languages.singleKey(codes[i]) : Languages.extraKeys(codes[i])
            if (letters !== "" || _singleKeyOn)   // the Single key: ' for a language without a letter
                claim.push(codes[i])
            if (letters.length > 4 && letters.charAt(4) !== "-")
                lastRow = true
        }
        var last = String(lastLanguageConfig.value)
        if (claim.indexOf(last) >= 0)
            groupLanguage = last
        else if (claim.indexOf(groupLanguage) < 0)
            groupLanguage = claim.length > 0 ? claim[0] : ""
        _anyGroupLanguage = claim.length > 0
        _anyLastRowLetter = lastRow
    }

    // The letter of a language key at `slot` of the language's letters (0-2
    // the group, 3 the number row's last key, 4 the sticky key's place; the
    // Single key's at 0), or `fallback` for "-".
    function _slotLetter(slot, fallback) {
        var c = groupLetters.charAt(slot)
        return c !== "" && c !== "-" ? c : fallback
    }
    function _upper(c) {
        var upper = c.toUpperCase()
        return upper.length === 1 ? upper : c   // ß stays ß
    }
    // `tinted`: the language key's look also with the fallback (the Single key).
    // A ' in the sticky key's place (the Single key's, the full set's) offers its signs.
    function _bindSlot(key, slot, fallback, tinted) {
        key.group = Qt.binding(function() { return tinted || parrotfishLayout._slotLetter(slot, "") !== "" })
        key.caption = Qt.binding(function() { return parrotfishLayout._slotLetter(slot, fallback) })
        key.captionShifted = Qt.binding(function() { return parrotfishLayout._upper(parrotfishLayout._slotLetter(slot, fallback)) })
        var menus = function() {
            var letter = parrotfishLayout._slotLetter(slot, "")
            if (letter === "" && fallback === "'")
                return {"a": Arrangements.stickySigns, "A": Arrangements.stickySigns, "more": "", "moreShifted": ""}
            return Arrangements.menusOf(parrotfishLayout.arrangement, letter, parrotfishLayout.groupMenuLetters)
        }
        key.accents = Qt.binding(function() { return menus().a })
        key.accentsShifted = Qt.binding(function() { return menus().A })
        key.moreAccents = Qt.binding(function() { return menus().more })
        key.moreAccentsShifted = Qt.binding(function() { return menus().moreShifted })
    }
    // Jolla's updateSizes() sets keyHeight, then sizes the rows from it:
    // replaced here as it is set, the rows use ours.
    onKeyHeightChanged: _scaleKeyHeight()
    onKeyHeightPercentChanged: {
        _scaleKeyHeight()
        updateSizes()
    }
    // The rows the landscape cap counts: the letter rows, the bottom row and
    // the number row's share.
    readonly property real _keyRows: (arrangement && arrangement.rows ? arrangement.rows.length : 3) + 1
                                     + (numberRowOn ? numberRowPercent / 100 : 0)
    on_KeyRowsChanged: {
        if (!portraitMode && (keyHeightPercent > 100 || stripOpen)) {
            _scaleKeyHeight()
            updateSizes()
        }
    }
    // Jolla's updateSizes() sets keyHeight before splitActive: the cap is
    // worked out again with the right bar (none when split), before the rows
    // are sized.
    onSplitActiveChanged: _scaleKeyHeight()
    onSpaceWidthPercentChanged: updateSizes()
    // Not a child: the layout sizes every child as a row.
    readonly property Item plainHandler: ParrotfishPlainHandler {}
    // Not a child either.
    readonly property Item _fieldKind: FieldKind { field: MInputMethodQuick }
    // Not a child either: layout swipes only for a deliberate swipe.
    readonly property Item _swipeGate: SwipeGate {
        active: parrotfishLayout.layoutInUse
        pager: typeof keyboard !== "undefined" ? keyboard : null
        distance: typeof keyboard !== "undefined"
                  ? Math.max(parrotfishLayout._jollaDragThreshold * 2, Math.min(keyboard.width, keyboard.height) / 10)
                  : 100
    }
    readonly property bool swipeOpen: _swipeGate.open
    // Not a child either: two quick taps read as one touch type both keys.
    // Swipe typing reads a jump its own way.
    readonly property Item _tapSplit: TapSplit {
        active: parrotfishLayout.layoutInUse && !parrotfishLayout.swipeTyping
        pager: typeof keyboard !== "undefined" ? keyboard : null
        jump: typeof keyboard !== "undefined" ? 0.75 * keyboard.width / 10 : 100   // most of a key
        characterKey: KeyType.CharacterKey
    }
    // The layout's own handler, served or not (the plain one swipes with it).
    readonly property var ownHandler: model && model.handler ? canvas.layoutModel.inputHandlers[model.handler] : undefined
    // The translation strip's session (plugin/qml/TranslateSession.qml); not a child.
    readonly property QtObject translateSession: TranslateSession {
        inUse: parrotfishLayout.layoutInUse
        onOpenChanged: parrotfishLayout._stripToggled()
    }
    // The strip's height: two rows in portrait, one in landscape.
    readonly property real stripHeight: (portraitMode ? 2 : 1) * Theme.itemSizeExtraSmall
    readonly property bool stripOpen: !!translateSession && translateSession.open
    // Opening it closes the panels (Tools.panelsClosedBy); in landscape the
    // rows get lower. While it is open split's edit and clipboard buttons
    // hide.
    function _stripToggled() {
        toolsDismissed = false   // another field
        if (translateSession.open)
            _closePanelsFor("translate")
        else
            pickerOpen = false
        _scaleKeyHeight()
        updateSizes()
    }
    // The strip can open: not in a password field, and not with a handler
    // that can't type into it (pinyin).
    readonly property bool translateAllowed: !_fieldKind.password && ownHandler !== undefined
                                             && typeof ownHandler.translateBegin === "function"
    // A password, or a field that says only Latin belongs.
    readonly property bool latinField: _fieldKind.password || _fieldKind.latinOnly
    // Swipe typing in the plain handler's fields (handlerchoice.js).
    readonly property bool swipeAllowed: _fieldKind.swipeAllowed
    // The rule: handlerchoice.js.
    handler: {
        var own = ownHandler
        return HandlerChoice.choose({"own": own, "plain": plainHandler,
                                     "paste": keyboard.pasteInputHandler,
                                     "ownWithoutPrediction": !!(own && own.composesWithoutPrediction),
                                     "latinOnly": _fieldKind.latinOnly,
                                     "freeText": MInputMethodQuick.contentType === Maliit.FreeTextContentType,
                                     "password": _fieldKind.password,
                                     "prediction": MInputMethodQuick.predictionEnabled})
    }
    // jolla-keyboard.qml's updateInputHandler() can read `handler` before it
    // follows the field's hints, and keep the wrong one: pick again.
    onHandlerChanged: {
        if (typeof keyboard !== "undefined" && keyboard.layout === parrotfishLayout
                && keyboard.allowLayoutChanges && keyboard.inputHandler !== handler
                && typeof keyboard.updateInputHandler === "function")
            keyboard.updateInputHandler()
    }
    onAvoidanceWidthChanged: _placeNumbers()

    ConfigurationValue {
        id: keyFillConfig
        key: "/apps/parrotfish-keyboard/key-fill"   // none, flat, shaded
        defaultValue: "none"
    }

    ConfigurationValue {
        id: keyBorderConfig
        key: "/apps/parrotfish-keyboard/key-border"   // none, line, raised
        defaultValue: "none"
    }

    ConfigurationValue {
        id: languagesConfig
        key: "/apps/parrotfish-keyboard/languages"   // "en it de"; "": the system language
        defaultValue: ""
        onValueChanged: parrotfishLayout._updateGroupLanguage()
    }

    Connections {
        target: Languages
        onChanged: parrotfishLayout._updateGroupLanguage()
    }

    ConfigurationValue {
        id: lastLanguageConfig
        // Written by the handler; one per layout (last-language-azerty; QWERTY's has no suffix).
        key: "/apps/parrotfish-keyboard/last-language" + (parrotfishLayout.arrangementKey === "qwerty" ? ""
                                                          : "-" + parrotfishLayout.arrangementKey)
        defaultValue: ""
        onValueChanged: parrotfishLayout._updateGroupLanguage()
    }

    ConfigurationValue {
        id: keysConfig
        // The switch key's choice (ru, uk); one per layout (keys-jcuken).
        key: "/apps/parrotfish-keyboard/keys-" + parrotfishLayout.arrangementKey
        defaultValue: ""
        onValueChanged: parrotfishLayout._updateGroupLanguage()
    }

    ConfigurationValue {
        id: fixedKeysConfig
        // The settings' Keys choice (ru, uk, bg; "": the switch key); one per layout.
        key: "/apps/parrotfish-keyboard/fixed-keys-" + parrotfishLayout.arrangementKey
        defaultValue: ""
        onValueChanged: parrotfishLayout._updateGroupLanguage()
    }

    // The switch key: the keys of `code` from now on.
    function switchKeys(code) {
        keysConfig.value = code
    }

    ConfigurationValue {
        id: languageKeysConfig
        key: "/apps/parrotfish-keyboard/language-keys"   // read with KeySettings
        defaultValue: ""
    }

    ConfigurationValue {
        id: stickyConfig
        key: "/apps/parrotfish-keyboard/sticky-key"   // one of Arrangements.stickySigns, letter
        defaultValue: "letter"
    }

    ConfigurationValue {
        id: stickyOnConfig
        key: "/apps/parrotfish-keyboard/sticky"   // true, false
        defaultValue: true
    }

    ConfigurationValue {
        id: keysSideConfig
        key: "/apps/parrotfish-keyboard/added-keys-side"   // right, left; read with KeySettings
        defaultValue: ""
    }

    ConfigurationValue {
        id: oldStickySideConfig
        key: "/apps/parrotfish-keyboard/sticky-side"   // 1.6.0's (KeySettings.keysLeft)
        defaultValue: "right"
    }

    ConfigurationValue {
        id: oldLanguageSideConfig
        key: "/apps/parrotfish-keyboard/language-keys-side"   // 1.6.0's (KeySettings.keysLeft)
        defaultValue: "right"
    }

    ConfigurationValue {
        id: accentTintConfig
        key: "/apps/parrotfish-keyboard/accent-tint"   // percent opacity, 0-100 (default 15; settings: 0, 15, 25)
        defaultValue: ""
    }

    ConfigurationValue {
        id: keyGapConfig
        key: "/apps/parrotfish-keyboard/key-gap"   // percent of the row height, 0-10 (default 5)
        defaultValue: ""
    }

    ConfigurationValue {
        id: accentFirstConfig
        key: "/apps/parrotfish-keyboard/long-press-accent"   // true, false (default)
        defaultValue: false
    }

    ConfigurationValue {
        id: longPressDelayConfig
        key: "/apps/parrotfish-keyboard/long-press-delay"   // ms, 250-800 (default 400)
        defaultValue: ""
    }

    ConfigurationValue {
        id: longPressHintConfig
        key: "/apps/parrotfish-keyboard/long-press-hint"   // dot, off
        defaultValue: "dot"
    }

    ConfigurationValue {
        id: keyHeightConfig
        key: "/apps/parrotfish-keyboard/key-height"   // portrait: 80-130 (default 85)
        defaultValue: ""
    }

    ConfigurationValue {
        id: keyHeightLandscapeConfig
        key: "/apps/parrotfish-keyboard/key-height-landscape"   // 80-130 (default 100)
        defaultValue: ""
    }

    ConfigurationValue {
        id: spaceWidthConfig
        key: "/apps/parrotfish-keyboard/space-width"   // 82-118 (default 100)
        defaultValue: ""
    }

    ConfigurationValue {
        id: numberRowConfig
        key: "/apps/parrotfish-keyboard/number-row"   // true, false
        defaultValue: true
    }

    ConfigurationValue {
        id: numberRowLandscapeConfig
        key: "/apps/parrotfish-keyboard/number-row-landscape"   // true, false
        defaultValue: true
    }

    ConfigurationValue {
        id: numpadConfig
        key: "/apps/parrotfish-keyboard/numpad"   // false, true
        defaultValue: false
    }

    ConfigurationValue {
        id: numberRowHeightConfig
        key: "/apps/parrotfish-keyboard/number-row-height"   // 100, 75 (any 40-100)
        defaultValue: "75"
    }

    // Not one of Jolla's rows, whose sizing doesn't fit a shorter row: placed
    // by _placeNumbers().
    readonly property int _numberRowHeight: numberRowOn ? Math.round(keyHeight * numberRowPercent / 100) : 0

    // The next character key ends the latched tool line (Tools.latchAfterKey)
    // and stamps the press for the tap rule. Only while this layout is shown.
    Connections {
        target: parrotfishLayout.layoutInUse ? keyboard : null
        onLastPressedKeyChanged: {
            var key = keyboard.lastPressedKey
            if (!key)
                return
            if (key.keyType === KeyType.CharacterKey)
                parrotfishLayout.lastCharacterPress = Clock.now()
            parrotfishLayout.toolsLatched = Tools.latchAfterKey(parrotfishLayout.toolsLatched, key.keyType,
                                                                KeyType.CharacterKey)
        }
    }

    // First of the layout's own rows: above the rows, under Jolla's bar.
    TranslateStrip { layout: parrotfishLayout }

    Item {
        id: numberRow
        visible: parrotfishLayout.numberRowOn && parrotfishLayout._rowsShown
        height: parrotfishLayout._numberRowHeight
        onWidthChanged: parrotfishLayout._placeNumbers()
        onHeightChanged: parrotfishLayout._placeNumbers()
    }

    // Filled by _build().
    KeyboardRow { id: row1; visible: parrotfishLayout._rowsShown && !parrotfishLayout.numpadShown }
    KeyboardRow { id: row2; visible: parrotfishLayout._rowsShown && !parrotfishLayout.numpadShown }
    KeyboardRow {
        id: row3
        visible: parrotfishLayout._rowsShown && !parrotfishLayout.numpadShown
        // KeyboardRow's, with Shift's and Backspace's widths set first (a
        // binding could still have the previous width).
        function maximumBasicButtonWidth(shareableWidth) {
            var end = parrotfishLayout.endWidth()
            if (children[0].implicitWidth !== end)
                children[0].implicitWidth = end
            var last = children[children.length - 1]
            if (last !== children[0] && last.implicitWidth !== end)
                last.implicitWidth = end
            if (avoidanceWidth > 0) {
                var split = splitIndex > 0 ? splitIndex : Math.floor(children.length / 2)
                shareableWidth = (shareableWidth - avoidanceWidth) / 2
                return Math.min(_maximumButtonWidthPart(shareableWidth, 0, split),
                                _maximumButtonWidthPart(shareableWidth, split, children.length))
            }
            return _maximumButtonWidthPart(shareableWidth, 0, children.length)
        }
        ShiftKey {
            Component.onCompleted: parrotfishLayout.useKeyGap(this)
        }
    }

    // In place of the three rows while numpadShown; placed by _placeNumpad().
    Item {
        id: numpadRows
        visible: parrotfishLayout.numpadShown
        height: 3 * parrotfishLayout.keyHeight
        onWidthChanged: parrotfishLayout._placeNumpad()
        onHeightChanged: parrotfishLayout._placeNumpad()
    }

    BottomRow { visible: parrotfishLayout._rowsShown }

    EmojiPanel {
        visible: parrotfishLayout.emojiView
        keyHeight: parrotfishLayout.keyHeight
        recent: parrotfishLayout.emojiRecent
        picked: parrotfishLayout.emojiPicked
        longPressHint: parrotfishLayout.longPressHint
        longPressDelay: parrotfishLayout.longPressDelay
        keyboardKey: parrotfishLayout.splitActive
        current: typeof keyboard !== "undefined" && keyboard.layout === parrotfishLayout
        height: parrotfishLayout._numberRowHeight + 4 * parrotfishLayout.keyHeight
        onVariantPicked: parrotfishLayout.emojiPick(emoji, variant)
        onRecentRemoved: parrotfishLayout.emojiForget(emoji)
        onCloseRequested: parrotfishLayout.emojiView = false
    }

    ClipboardPanel {
        visible: parrotfishLayout.clipboardView
        keyHeight: parrotfishLayout.keyHeight
        landscape: !parrotfishLayout.portraitMode
        longPressDelay: parrotfishLayout.longPressDelay
        height: parrotfishLayout._numberRowHeight + 4 * parrotfishLayout.keyHeight
        onPicked: {
            var handler = typeof keyboard !== "undefined" ? keyboard.inputHandler : null
            if (handler && typeof handler.pasteText === "function")
                handler.pasteText(text)
            else
                MInputMethodQuick.sendCommit(text)
            parrotfishLayout.clipboardView = false
        }
        onCloseRequested: parrotfishLayout.clipboardView = false
    }

    EditPanel {
        visible: parrotfishLayout.editView
        keyHeight: parrotfishLayout.keyHeight
        landscape: !parrotfishLayout.portraitMode
        longPressDelay: parrotfishLayout.longPressDelay
        height: parrotfishLayout._numberRowHeight + 4 * parrotfishLayout.keyHeight
        field: MInputMethodQuick
        androidField: FieldText.android(MInputMethodQuick)
        hasSelection: MInputMethodQuick.hasSelection
        hidden: MInputMethodQuick.hiddenText || parrotfishLayout.passwordField
        pasteEnabled: typeof keyboard !== "undefined" && keyboard.pasteEnabled === true
        onPasteRequested: {
            var handler = typeof keyboard !== "undefined" ? keyboard.inputHandler : null
            if (handler && typeof handler.pasteText === "function")
                handler.pasteText(Clipboard.text)
            else
                MInputMethodQuick.sendCommit(Clipboard.text)
        }
        onKeysAboutToSend: parrotfishLayout.editSession.beforeKeys()
        onCloseRequested: parrotfishLayout.editView = false
    }

    VoicePanel {
        visible: parrotfishLayout.voiceView
        height: parrotfishLayout._numberRowHeight + 4 * parrotfishLayout.keyHeight
    }

    LanguageGrid {
        visible: parrotfishLayout.pickerOpen
        layout: parrotfishLayout
        height: parrotfishLayout._numberRowHeight + 4 * parrotfishLayout.keyHeight
    }

    // No height (the layout is a Column): its menu opens upwards, over the rows.
    LayoutMenu {
        id: layoutMenu
        z: 10
        layout: parrotfishLayout
        onVoiceRequested: {
            var handler = keyboard.inputHandler
            if (handler && typeof handler.startVoice === "function")
                handler.startVoice()
        }
    }

    // Swipe typing: nothing of it exists while it is off. No height, as above.
    Loader {
        z: 9
        active: parrotfishLayout.swipeTyping && parrotfishLayout.layoutInUse && parrotfishLayout._rowsShown
        sourceComponent: SwipeTyping { layout: parrotfishLayout }
    }
    readonly property bool swipeTyping: swipeTypingConfig.value === true || swipeTypingConfig.value === "true"
    ConfigurationValue {
        id: swipeTypingConfig
        key: "/apps/parrotfish-keyboard/swipe-typing"   // false (the default), true
        defaultValue: false
    }

    Connections {
        target: MInputMethodQuick
        // Another field: the tool line as the field asks for it.
        onFocusTargetChanged: {
            parrotfishLayout.toolsLatched = false
            parrotfishLayout.toolsDismissed = false
        }
        onActiveChanged: {
            if (!MInputMethodQuick.active) {
                parrotfishLayout.toolsLatched = false
                parrotfishLayout.toolsDismissed = false
                parrotfishLayout._swipeGate.reset()
                parrotfishLayout._tapSplit.reset()
                parrotfishLayout.emojiView = false
                parrotfishLayout.clipboardView = false
                parrotfishLayout.editView = false
                parrotfishLayout.voiceView = false
            }
        }
    }

    Timer {
        id: _relayoutLater
        interval: 0
        onTriggered: {
            parrotfishLayout.updateSizes()
            parrotfishLayout._placeNumpad()
        }
    }

    ConfigurationValue {
        id: emojiRecentConfig
        key: "/apps/parrotfish-keyboard/emoji-recent"   // EmojiUtil.recentUse()
        defaultValue: ""
    }

    ConfigurationValue {
        id: emojiPickedConfig
        key: "/apps/parrotfish-keyboard/emoji-variants"   // EmojiUtil.pick()
        defaultValue: ""
    }

    LongPressMenu {
        keyboardItem: typeof keyboard !== "undefined" ? keyboard : null
        layout: parrotfishLayout
        delay: parrotfishLayout.longPressDelay
        onPicked: {
            if (Arrangements.stickySigns.indexOf(sign) >= 0)
                stickyConfig.value = sign
            else if (sign !== "" && sign.toLowerCase() === parrotfishLayout._stickyLetter)
                stickyConfig.value = "letter"
        }
    }

    Component {
        id: letterKeyComponent
        LetterKey {}
    }

    Component {
        id: deadKeyComponent
        DeadLetterKey {}
    }

    Component {
        id: switchKeyComponent
        SwitchKey {}
    }

    // The emoji key of split landscape, which has no suggestion bar.
    Component {
        id: emojiKeyComponent
        EmojiButtonKey { layout: parrotfishLayout }
    }

    Component {
        id: backspaceKeyComponent
        BackspaceKey {
            Component.onCompleted: parrotfishLayout.useKeyGap(this)

            BackspaceDrag {}
        }
    }

    Component {
        id: shiftKeyComponent
        ShiftKey {
            Component.onCompleted: parrotfishLayout.useKeyGap(this)
        }
    }

    // A function key's background (1/2, Backspace) with the layout's gap
    // instead of Jolla's paddingMedium, as the bottom row's and the letters'.
    function useKeyGap(key) {
        for (var j = 0; j < key.children.length; ++j) {
            var item = key.children[j]
            if (item.radius !== undefined && item.styled === undefined && item.anchors
                    && item.anchors.margins === Theme.paddingMedium)
                item.anchors.margins = Qt.binding(function() { return parrotfishLayout.keyGap })
        }
    }

    // The numpad's keys per row: {item, part: "shift", "key" or "backspace"}.
    property var _numpadKeys: []

    function _buildNumpad() {
        for (var o = 0; o < _numpadKeys.length; ++o)
            for (var p = 0; p < _numpadKeys[o].length; ++p) {
                _numpadKeys[o][p].item.parent = null
                _numpadKeys[o][p].item.destroy()
            }
        var spec = numpad
        var rows = []
        for (var r = 0; r < spec.rows.length; ++r) {
            var last = r === spec.rows.length - 1
            var keys = []
            if (last)
                keys.push({"item": shiftKeyComponent.createObject(numpadRows), "part": "shift"})
            for (var i = 0; i < spec.rows[r].length; ++i) {
                var c = spec.rows[r].charAt(i)
                var menu = Arrangements.numpadMenu(arrangementKey, c, _variant)
                keys.push({"item": letterKeyComponent.createObject(numpadRows, {
                    "caption": c, "captionShifted": c, "accents": menu.a, "accentsShifted": menu.a,
                    "moreAccents": menu.more, "moreAccentsShifted": menu.more,
                    "popupAlways": menu.a !== "", "pad": c >= "0" && c <= "9", "leftPadding": 0, "rightPadding": 0
                }), "part": "key"})
            }
            if (last)
                keys.push({"item": backspaceKeyComponent.createObject(numpadRows), "part": "backspace"})
            rows.push(keys)
        }
        _numpadKeys = rows
        _placeNumpad()
    }

    // Keys a tenth (or with a language key's column an eleventh) of the
    // width; rows 1-2 start half a key in, their end keys padded to the edges
    // (as Jolla's a-l row), so that row 3, between 1/2 and Backspace 1.5 keys
    // wide, lines up with them.
    function _placeNumpad() {
        var width = numpadRows.width
        if (width <= 0 || _numpadKeys.length === 0)
            return
        var w = width / numpad.units
        for (var r = 0; r < _numpadKeys.length; ++r) {
            var keys = _numpadKeys[r]
            var ended = keys[0].part === "shift"
            for (var i = 0; i < keys.length; ++i) {
                var k = keys[i], key = k.item
                var x, kw = w, padLeft = 0, padRight = 0
                if (k.part === "shift") {
                    x = 0
                    kw = 1.5 * w
                } else if (k.part === "backspace") {
                    x = width - 1.5 * w
                    kw = 1.5 * w
                } else if (ended) {
                    x = 1.5 * w + (i - 1) * w
                } else {
                    x = 0.5 * w + i * w
                    if (i === 0) {
                        x = 0
                        padLeft = 0.5 * w
                    } else if (i === keys.length - 1) {
                        padRight = 0.5 * w
                    }
                    kw = w + padLeft + padRight
                }
                key.x = x
                key.y = r * keyHeight
                key.width = kw
                key.height = keyHeight
                if (key.symView !== undefined) {
                    key.leftPadding = padLeft
                    key.rightPadding = padRight
                    key.implicitSeparator = i !== keys.length - 1
                }
            }
        }
    }

    // Creating keys can change accentLetters, asking for a build during one:
    // it runs again afterwards.
    property bool _building: false
    property bool _buildAgain: false
    function _build() {
        if (_building) {
            _buildAgain = true
            return
        }
        _building = true
        try {
            do {
                _buildAgain = false
                _buildOnce()
            } while (_buildAgain)
        } finally {
            _building = false
        }
    }

    function _buildOnce() {
        var rows = [row1, row2, row3]
        var created = []
        for (var r = 0; r < rows.length; ++r) {
            var old = _createdKeys[r]
            for (var i = 0; i < old.length; ++i) {
                old[i].parent = null   // out of the row now; destroy() is deferred
                old[i].destroy()
            }
            var spec = arrangement.rows[r]
            var keys = []
            // The split (Arrangements.evenSplit). Row 3 counts Shift and
            // Backspace; its emoji key goes to the shorter half, so every row's
            // fuller half is on one side.
            var last = rows[r] === row3
            var count = spec.keys.length + (last ? 2 : 0)
            var split = Arrangements.evenSplit(count, spec.split)
            var emojiAt = last ? split : -1   // its index in the row (Shift is 0)
            if (last && split < count - split)
                split += 1
            for (i = 0; i < spec.keys.length; ++i) {
                if (i + 1 === emojiAt)
                    keys.push(emojiKeyComponent.createObject(row3))
                var k = spec.keys[i]
                var menus = Arrangements.accentMenus(k.a || "", k.A || "", _menuLetters(), k.c)
                if (k.switchTo) {
                    keys.push(switchKeyComponent.createObject(rows[r], {"caption": k.c, "target": k.switchTo,
                                                                        "layout": parrotfishLayout}))
                    continue
                }
                var key = (k.dead ? deadKeyComponent : letterKeyComponent).createObject(rows[r], {
                    "caption": k.c, "captionShifted": k.s,
                    "symView": k.y || "", "symView2": k.y2 || "",
                    "accents": menus.a, "accentsShifted": menus.A,
                    "moreAccents": menus.more, "moreAccentsShifted": menus.moreShifted,
                    "deadKeyAccents": k.d || "", "deadKeyAccentsShifted": k.D || ""
                })
                if (k.fit)
                    key.fontSizeMode = Text.HorizontalFit
                if (k.slot !== undefined)
                    _bindSlot(key, k.slot, k.fb || "", k.tinted === true)
                if (k.sticky) {
                    key.sticky = true
                    key.caption = Qt.binding(function() { return parrotfishLayout.stickySign })
                    key.captionShifted = Qt.binding(function() { return parrotfishLayout._upper(parrotfishLayout.stickySign) })
                    key.accents = Qt.binding(function() { return Arrangements.stickyMenu(parrotfishLayout._stickyLetter) })
                    key.accentsShifted = Qt.binding(function() {
                        return Arrangements.stickyMenu(parrotfishLayout._upper(parrotfishLayout._stickyLetter))
                    })
                }
                keys.push(key)
            }
            if (last) {
                if (emojiAt === spec.keys.length + 1)
                    keys.push(emojiKeyComponent.createObject(row3))
                var backspace = backspaceKeyComponent.createObject(row3)
                backspace.implicitWidth = endWidth()
                keys.push(backspace)
            }
            rows[r].splitIndex = split
            if (last)
                _row3Count = keys.length + 1   // and Shift
            created.push(keys)
        }
        _createdKeys = created
        keysRevision++
        for (i = 0; i < _numberKeys.length; ++i) {
            _numberKeys[i].parent = null
            _numberKeys[i].destroy()
        }
        var numbers = []
        var digits = arrangement.numbers || []
        for (i = 0; i < digits.length; ++i) {
            var menu = Arrangements.digitMenu(digits[i].slot === undefined ? digits[i].c : "")
            var digit = letterKeyComponent.createObject(numberRow, {
                "caption": digits[i].c, "captionShifted": digits[i].s,
                "symView": digits[i].y, "symView2": digits[i].y2, "numberRow": true,
                "accents": menu.a, "accentsShifted": menu.a, "moreAccents": menu.more,
                "moreAccentsShifted": menu.more, "popupAlways": menu.a !== ""
            })
            if (digits[i].slot !== undefined) {
                digit.fontSizeMode = Text.HorizontalFit
                _bindSlot(digit, digits[i].slot, digits[i].fb || "")
            }
            numbers.push(digit)
        }
        _numberKeys = numbers
        _placeNumbers()
        updateSizes()
        // Shift's and Backspace's widths are bindings that can update after
        // the keys are placed: place them again once they have.
        _relayoutLater.restart()
    }

    function _placeNumbers() {
        var n = _numberKeys.length
        if (n === 0)
            return
        var gap = avoidanceWidth > 0 ? avoidanceWidth : 0
        var half = arrangement.numbersSplit !== undefined ? arrangement.numbersSplit : Math.floor(n / 2)
        // Split: keys as wide as the fuller half's, centred, as Jolla's rows.
        var side = (numberRow.width - gap) / 2
        var w = gap > 0 ? side / Math.max(half, n - half) : numberRow.width / n
        for (var i = 0; i < n; ++i) {
            var key = _numberKeys[i]
            var right = gap > 0 && i >= half
            var count = gap > 0 ? (right ? n - half : half) : n
            var start = gap > 0 ? (right ? side + gap : 0) + (side - count * w) / 2 : 0
            key.x = start + (right ? i - half : i) * w
            key.width = w
            key.height = numberRow.height
            key.implicitSeparator = i < n - 1 && !(gap > 0 && i === half - 1)
        }
    }

    // A row height setting (50-130 percent), else `fallback`.
    function _percent(value, fallback) {
        var p = parseInt(value)
        return p >= 50 && p <= 130 ? p : fallback
    }

    function _scaleKeyHeight() {
        var jolla = portraitMode ? geometry.keyHeightPortrait : geometry.keyHeightLandscape
        // The translation strip (not yet a session while loading): one row
        // where it counts, landscape; the only row besides the bar. Not
        // stripHeight, which may not have followed a rotation yet.
        var strip = translateSession && translateSession.open ? Theme.itemSizeExtraSmall : 0
        var scaled = KeySettings.keyHeight(jolla, keyHeightPercent, portraitMode,
                                           Math.min(Screen.width, Screen.height),
                                           splitActive ? 0 : Theme.itemSizeSmall, _keyRows, strip)
        if (keyHeight !== scaled)
            keyHeight = scaled
    }
}
