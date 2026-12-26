// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The translation strip's session, held by the layout (not a child): while
// it is open the handlers type into its StripField (their `field`), the
// strip's text is translated as it changes, and LiveOutput shows the
// translation in the app's field. OK (accept()) puts the translation of
// exactly the strip's text into the field and empties the strip; X (end())
// keeps what the field shows, as do another layout and the last pack gone;
// losing the field (drop()) sends nothing more.
import QtQuick 2.6
import com.meego.maliitquick 1.0
import Nemo.Configuration 1.0
import Sailfish.Silica 1.0
import Parrotfish.Keyboard 1.0

QtObject {
    id: session

    readonly property bool open: _open
    // The strip's text, typed into by the handlers.
    readonly property QtObject field: _strip
    // The translation in the app's field.
    readonly property QtObject live: _live
    // OK was pressed: waiting for the translation of the strip's text.
    property bool accepting: false
    // "", "cap" (the strip is full) or "empty" (OK with nothing to translate).
    property string notice: ""
    // The layout is in use; false closes the session as X does.
    property bool inUse: true

    property bool _open: false
    property var _handler: null
    property bool _editing: false

    property QtObject _strip: StripField {
        onCapped: session.notice = "cap"
    }
    property QtObject _live: LiveOutput {
        onLost: session._implicitOk()
        onCaughtUp: session._caughtUp()
    }

    // A word ends: translated at once; else after a pause in typing.
    property Timer _pause: Timer {
        interval: 350
        onTriggered: session._translate()
    }

    property QtObject _fromConfig: ConfigurationValue {
        key: "/apps/parrotfish-keyboard/translate-from"
        defaultValue: ""
    }
    property QtObject _toConfig: ConfigurationValue {
        key: "/apps/parrotfish-keyboard/translate-to"
        defaultValue: "en"
    }
    // Written by the settings after a pack download or delete.
    property QtObject _changedConfig: ConfigurationValue {
        key: "/apps/parrotfish-keyboard/translate-changed"
        defaultValue: ""
        property string _seen   // the value last acted on (not a binding)
        Component.onCompleted: _seen = String(value)
        onValueChanged: {
            if (String(value) === _seen)
                return
            _seen = String(value)
            session._packsChanged()
        }
    }

    property Connections _translator: Connections {
        target: Translator
        onResultChanged: session._resultChanged()
        // The last pack deleted with the strip open: closed as X does.
        onAvailableChanged: if (!Translator.available) session.end()
        onStateChanged: {
            if (session.accepting && Translator.state === "failed")
                session.accepting = false   // nothing finalised; the strip keeps its text
        }
    }
    property Connections _stripWatch: Connections {
        target: session._strip
        onTextChanged: session._textChanged()
    }
    property Connections _app: Connections {
        target: MInputMethodQuick
        onActiveChanged: if (!MInputMethodQuick.active) session.drop()
        onFocusTargetChanged: session.drop()
        onHiddenTextChanged: if (MInputMethodQuick.hiddenText) session.drop()
        onInputMethodReset: session._appReset()
    }
    // Another layout, the same field still focused: what the field shows
    // stays (a live preedit is committed), as with X (ruling 29). A turn
    // later: a field that forces another layout (a number, phone or
    // password field) comes with a focus change, which then wins with
    // drop() and the new field gets nothing (ruling 31).
    onInUseChanged: if (!inUse) _layoutGone.restart()
    property Timer _layoutGone: Timer {
        interval: 0
        onTriggered: if (!session.inUse) session.end()   // nothing if dropped meanwhile
    }

    // Opens the strip for `handler`: false if it can't take part, the field
    // is hidden or no pack is installed.
    function begin(handler) {
        if (_open)
            return true
        if (!handler || typeof handler.translateBegin !== "function" || MInputMethodQuick.hiddenText
                || !Translator.available)
            return false
        handler.translateBegin()   // the word being typed goes to the app
        _handler = handler
        _choosePair(typeof handler.typingLanguage === "string" ? handler.typingLanguage : "")
        Translator.prepare()
        _live.start()
        notice = ""
        accepting = false
        _open = true
        return true
    }

    // The strip's From and To, picked or swapped: remembered, and the text
    // translated again.
    function choose(from, to) {
        if (!_open || from === "" || to === "" || from === to)
            return
        _pause.stop()
        accepting = false
        Translator.from = from
        Translator.to = to
        _fromConfig.value = from
        _toConfig.value = to
        if (/^\s*$/.test(_strip.text))
            Translator.prepare()
        else
            _translate()
    }

    // OK, or Enter: false when the strip holds nothing to translate.
    function accept() {
        if (!_open)
            return false
        if (/^\s*$/.test(_strip.text)) {
            notice = "empty"
            return false
        }
        if (_handler && typeof _handler.translateFlush === "function")
            _handler.translateFlush()
        _pause.stop()
        if (_current()) {
            _finalise()
            return true
        }
        accepting = true
        Translator.translate(_strip.text)
        // Failed already: no state change tells (a retry must not finalise later).
        if (Translator.state === "failed")
            accepting = false
        // The same text as the last translation: answered at once.
        if (accepting && _current())
            _finalise()
        return true
    }

    // X: what the field shows stays, the strip's text goes.
    function end() {
        if (!_open)
            return
        _live.keep()
        _close()
    }

    // Focus lost, keyboard hidden: nothing more is sent.
    function drop() {
        if (!_open)
            return
        _live.abandon()
        _close()
    }

    // Editing the strip's text away from where the handler types (a tap,
    // a handle, the edit controls): the handler's word goes into the strip
    // first, as typed, as before a slide on the spacebar (SpaceCursor.qml);
    // editEnd() when the finger lifts. The strip's cursor is its own: the
    // app's field is not moved.
    function editBegin() {
        if (!_open || _editing)
            return
        _editing = true
        if (_handler && typeof _handler.cursorSlideBegin === "function")
            _handler.cursorSlideBegin()
    }
    function editEnd() {
        if (!_editing)
            return
        _editing = false
        if (_handler && typeof _handler.cursorSlideEnd === "function")
            _handler.cursorSlideEnd()
    }

    // Selects from `anchor` to `cursor` of the strip's text (equal: moves
    // the cursor there).
    function moveCursor(anchor, cursor) {
        _edit(function() { _strip.select(anchor, cursor) })
    }
    function selectWordAt(position) {
        _edit(function() { _strip.selectWordAt(position) })
    }
    function selectAll() {
        _edit(function() { _strip.selectAll() })
    }

    // Copy, Cut and Paste with the system's clipboard, as the keyboard's
    // paste key; nothing is kept anywhere else. A paste is cut at the
    // strip's cap (its notice shows).
    function copy() {
        if (!_open || !_strip.hasSelection)
            return
        Clipboard.text = _strip.selectedText
        _edit(function() { _strip.select(_strip.selectionEnd, _strip.selectionEnd) })
    }
    function cut() {
        if (!_open || !_strip.hasSelection)
            return
        Clipboard.text = _strip.selectedText
        _edit(function() { _strip.sendCommit("") })
    }
    function paste() {
        if (!Clipboard.text)
            return   // nothing to paste: a selection stays
        _edit(function() { _strip.sendCommit(Clipboard.text) })
    }

    // `change` between editBegin() and editEnd(). Inside an edit already
    // (a handle being dragged), a word typed meanwhile with another finger
    // goes into the strip first, as at editBegin(): else the move would
    // take its letters while the handler still types them.
    function _edit(change) {
        if (!_open)
            return
        var nested = _editing
        if (nested)
            _finishWord()
        else
            editBegin()
        change()
        if (!nested)
            editEnd()
    }

    function _finishWord() {
        var typing = _strip.preedit !== "" || (_handler && typeof _handler.preedit === "string" && _handler.preedit !== "")
        if (typing && _handler && typeof _handler.cursorSlideBegin === "function")
            _handler.cursorSlideBegin()
    }

    function _close() {
        editEnd()
        _pause.stop()
        accepting = false
        if (_handler && typeof _handler.translateEnd === "function")
            _handler.translateEnd()
        _strip.clear()
        Translator.clear()
        notice = ""
        _open = false
        _handler = null
    }

    // The translation is of the strip's text as it is now.
    function _current() {
        return Translator.source === _strip.text && Translator.state === "" && Translator.result !== ""
    }

    function _finalise() {
        _pause.stop()
        _live.show(Translator.result)
        if (!_live.finalise()) {
            accepting = true   // the field lags: LiveOutput finishes it (or loses it)
            return
        }
        _finished()
    }

    // The field caught up with an OK that waited: finalised if the strip
    // still holds the text translated (else its newer translation does it).
    function _caughtUp() {
        if (_open && accepting && _current())
            _finalise()
    }

    // The translation is in the field for good: the strip is for the next sentence.
    function _finished() {
        if (!_open)
            return
        accepting = false
        _strip.clear()
        Translator.clear()
    }

    function _translate() {
        if (_open && !/^\s*$/.test(_strip.text))
            Translator.translate(_strip.text)
    }

    function _textChanged() {
        if (!_open)
            return
        var text = _strip.text
        if ((notice === "cap" && text.length < _strip.maxLength) || (notice === "empty" && text !== ""))
            notice = ""
        if (/^\s*$/.test(text)) {
            // Emptied: the live translation goes too.
            _pause.stop()
            accepting = false
            _live.show("")
            Translator.clear()
        } else if (/[\s.,;:!?)\]"']$/.test(text)) {
            _pause.stop()
            Translator.translate(text)
        } else {
            _pause.restart()
        }
    }

    function _resultChanged() {
        if (!_open || Translator.result === "" || Translator.source !== _strip.text)
            return
        _live.show(Translator.result)
        if (accepting && Translator.state === "")
            _finalise()
    }

    // The app reset the input method under a live preedit: as an OK on
    // what the field holds now (nothing more is sent, the strip empties).
    // A reset right after the live preedit was sent is the app's answer to
    // it (ruling 18b): the session goes on, LiveOutput in plain mode. In a
    // plain field (Android, terminal) a reset changes nothing: the field's
    // reports tell whether its text changed.
    function _appReset() {
        if (!_open || _live.shown === "" || _live.ownReset())
            return
        _live.abandon()
        _implicitOk()
    }

    // An OK on what the field holds now (ruling 18): after an app's reset,
    // or when the plain text tracked was changed under the keyboard
    // (LiveOutput.lost()). Nothing more is sent; the strip empties.
    function _implicitOk() {
        if (!_open)
            return
        _pause.stop()
        accepting = false
        if (_handler && typeof _handler.translateFlush === "function")
            _handler.translateFlush()
        _strip.clear()
        Translator.clear()
    }

    // The packs changed: looked for again; a pair no longer there is chosen anew.
    function _packsChanged() {
        Translator.refresh()
        if (_open && (Translator.languages.indexOf(Translator.from) < 0
                      || Translator.languages.indexOf(Translator.to) < 0))
            _choosePair(_handler && typeof _handler.typingLanguage === "string" ? _handler.typingLanguage : "")
    }

    // From and To: the stored ones where installed; From follows the
    // typing language when it is installed and isn't To. To defaults to
    // English (from English: the first other language).
    function _choosePair(typing) {
        var languages = Translator.languages
        var storedFrom = String(_fromConfig.value)
        var storedTo = String(_toConfig.value)
        var from = languages.indexOf(storedFrom) >= 0 ? storedFrom : ""
        var to = languages.indexOf(storedTo) >= 0 && storedTo !== from ? storedTo : ""
        if (to === "")
            to = from !== "en" ? "en" : _firstOther(languages, "en")
        if (typing !== "" && languages.indexOf(typing) >= 0 && typing !== to)
            from = typing
        if (from === "" || from === to)
            from = _firstOther(languages, to)
        Translator.from = from
        Translator.to = to
    }

    function _firstOther(languages, not) {
        for (var i = 0; i < languages.length; ++i)
            if (languages[i] !== not)
                return languages[i]
        return ""
    }
}
