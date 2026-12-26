// SPDX-FileCopyrightText: Jolla Ltd.
// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: BSD-3-Clause AND LGPL-2.1-or-later
//
// The Parrotfish layouts' plain handler (handlerchoice.js picks it): Jolla's
// PasteInputHandler.qml (jolla-keyboard 0.10.4, Jolla Ltd., BSD-3-Clause),
// which 5.2 doesn't export, plus the smart bar's tools. No recent emoji:
// most of these fields ask not to be stored (shown passwords, autocomplete
// off).
// Swipe typing where the field allows it (search fields, address bars):
// the word goes straight in, its others fill the bar until the next key.
import QtQuick 2.6
import com.meego.maliitquick 1.0
import Sailfish.Silica 1.0
import Sailfish.Silica.private 1.0 as SilicaPrivate
import com.jolla.keyboard 1.0
import Parrotfish.Keyboard 1.0

InputHandler {
    id: plain

    readonly property var _own: keyboard.layout && keyboard.layout.ownHandler ? keyboard.layout.ownHandler : null
    // SwipeTyping.qml reads letters and logs with it.
    readonly property var engine: _own ? _own.engine : null
    // The field reported that it is empty, and nothing was sent since (as
    // ParrotfishHandler's): the smart bar and the layout's dismissal.
    readonly property bool fieldEmpty: MInputMethodQuick.surroundingTextValid && MInputMethodQuick.surroundingText === "" && !_sentUnreported
    property bool _sentUnreported: false
    onActiveChanged: if (active) _sentUnreported = false
    // `text` is about to be sent (before: a report may come at once).
    function _noteSent(text) {
        if (text)
            _sentUnreported = true
    }
    // The last swiped word while it is just before the cursor, and the others.
    property string _swiped: ""
    property var _others: []

    SilicaPrivate.StringListModel {
        id: suggestionModel

        propertyName: "text"
        strings: plain._others.length > 0 ? plain._others
                                          : MInputMethodQuick.extensions.autoFillSuggestions || []
    }

    function canSwipe() {
        return keyboard.layout && keyboard.layout.swipeAllowed === true && _own !== null
                && typeof _own.swipeWords === "function"
    }

    // `path` as for ParrotfishHandler.swipeWord().
    function swipeWord(path, doubles) {
        var before = FieldText.before(MInputMethodQuick)
        var last = before.slice(-1)
        var url = MInputMethodQuick.contentType === Maliit.UrlContentType
        var space = last !== "" && (engine.isLetter(last) || /[0-9,;!?)\]]/.test(last) || (last === "." && !url))
                ? " " : ""
        var capitals = keyboard.shiftState === ShiftState.LockedShift ? 2 : keyboard.isShifted ? 1 : 0
        var words = _own.swipeWords(path, capitals, before + space, doubles)
        if (words.length === 0)
            return
        _noteSent(words[0])
        MInputMethodQuick.sendCommit(space + words[0])
        if (capitals === 1)
            keyboard.shiftState = ShiftState.NoShift
        _swiped = words[0]
        _others = words.slice(1)
    }

    function _clearSwipe() {
        _swiped = ""
        if (_others.length > 0)
            _others = []
    }

    Connections {
        target: MInputMethodQuick
        onFocusTargetChanged: {
            plain._clearSwipe()
            plain._sentUnreported = false
        }
        onActiveChanged: if (!MInputMethodQuick.active) plain._sentUnreported = false
        onSurroundingTextChanged: plain._sentUnreported = false
        onCursorPositionChanged: plain._sentUnreported = false
    }

    signal keyClicked()

    // Held by the layout, not parented to Jolla's canvas: its palette (the
    // app's colours) is read from there.
    function formatText(text) {
        var colour = typeof canvas !== "undefined" ? canvas.palette.highlightColor : palette.highlightColor
        return Theme.highlightText(text, MInputMethodQuick.surroundingText, colour)
    }

    function handleKeyClick() {
        if (pressedKey && pressedKey.toolKey === true)   // a panel's key (EditKey): not typing
            return true
        _clearSwipe()
        keyboard.expandedPaste = false
        keyClicked()
        if (pressedKey && pressedKey.key === Qt.Key_Backspace && !MInputMethodQuick.hiddenText
                && FieldText.androidEmpty(MInputMethodQuick)) {
            // App Support drops a Backspace key there; a deleting commit gets through.
            MInputMethodQuick.sendCommit("", -1, 1)
            return true
        }
        // Jolla's keyboard sends the key's text.
        if (pressedKey && pressedKey.key !== Qt.Key_Backspace && pressedKey.key !== Qt.Key_Return)
            _noteSent(pressedKey.text)
        return false
    }

    onSelect: {
        if (_others.length > 0) {
            // Another word for the swiped one, if the field still ends with it.
            if (_swiped !== "" && FieldText.before(MInputMethodQuick).slice(-_swiped.length) === _swiped)
                MInputMethodQuick.sendCommit(text, -_swiped.length, _swiped.length)
            _clearSwipe()
            return
        }
        _noteSent(text)
        MInputMethodQuick.sendCommit(text, -MInputMethodQuick.cursorPosition,
                                     MInputMethodQuick.surroundingText.length)
    }
    // We're using an unused key modifier flag as a back channel.
    onRemove: MInputMethodQuick.sendKey(Qt.Key_Delete, 0x80000000, text)
    onPaste: {
        keyboard.expandedPaste = false
        if (keyboard.pasteEnabled)
            pasteText(Clipboard.text)
    }
    function pasteText(text) {
        _noteSent(text)
        MInputMethodQuick.sendCommit(text)
    }

    topItem: Component {
        TopItem {
            // The smart bar (ToolsBar): these fields never predict, so the
            // tool line shows unless the app's suggestions or the swiped
            // word's others are there.
            ToolsBar {
                id: toolsBar
                objectName: "toolsBar"
                anchors.fill: parent
                z: 1
                layout: keyboard.layout
                handler: plain
                emptyField: plain.fieldEmpty
                pasteEnabled: keyboard.pasteEnabled === true
                predicts: false
                appSuggestions: suggestionModel.count > 0
            }

            HorizontalPredictionListView {
                id: horizontalList
                anchors.fill: undefined
                anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom
                          leftMargin: toolsBar.mirrored ? toolsBar.reserved : 0
                          rightMargin: toolsBar.mirrored ? 0 : toolsBar.reserved }
                opacity: toolsBar.typingOpacity
                enabled: opacity > 0
                clip: true
                handler: plain
                model: suggestionModel
                canRemove: plain._others.length === 0 && !!MInputMethodQuick.extensions.autoFillCanRemove
                Connections {
                    target: suggestionModel
                    onStringsChanged: horizontalList.showRemoveButton = false
                }
                Connections {
                    target: plain
                    onKeyClicked: horizontalList.showRemoveButton = false
                }
            }
        }
    }

    // The landscape split's middle bar: its emoji key is in the third row.
    verticalItem: Component {
        MiddleColumn {
            id: verticalContainer
            layout: keyboard.layout
            // The tool line's facts, as the bar's ToolsBar.
            handler: plain
            emptyField: plain.fieldEmpty
            pasteEnabled: keyboard.pasteEnabled === true
            predicts: false
            appSuggestions: suggestionModel.count > 0

            // At the foot of the column (above the toggle, if it is there):
            // split landscape has no bar. Not while the tool line shows (it
            // has the tool).
            EditBarButton {
                id: editColumnButton
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                          bottomMargin: verticalContainer.reserved }
                height: available ? geometry.keyHeightLandscape : 0
                layout: keyboard.layout
                allowed: !verticalContainer.toolsShown
                onToggleRequested: keyboard.layout.editView = !keyboard.layout.editView
            }

            VerticalPredictionListView {
                id: verticalList
                anchors.fill: undefined
                anchors { left: parent.left; right: parent.right; top: parent.top; bottom: editColumnButton.top }
                opacity: verticalContainer.typingOpacity
                enabled: opacity > 0
                handler: plain
                model: suggestionModel
                canRemove: plain._others.length === 0 && !!MInputMethodQuick.extensions.autoFillCanRemove
                Connections {
                    target: suggestionModel
                    onStringsChanged: verticalList.showRemoveButton = false
                }
                Connections {
                    target: plain
                    onKeyClicked: verticalList.showRemoveButton = false
                }
            }
        }
    }
}
