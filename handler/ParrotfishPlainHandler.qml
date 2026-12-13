// SPDX-FileCopyrightText: Jolla Ltd.
// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: BSD-3-Clause AND LGPL-2.1-or-later
//
// The Parrotfish layouts' plain handler (handlerchoice.js picks it): Jolla's
// PasteInputHandler.qml (jolla-keyboard 0.10.4, Jolla Ltd., BSD-3-Clause),
// which 5.2 doesn't export, plus the emoji button. No recent emoji: most of
// these fields ask not to be stored (shown passwords, autocomplete off).
import QtQuick 2.6
import com.meego.maliitquick 1.0
import Sailfish.Silica 1.0
import Sailfish.Silica.private 1.0 as SilicaPrivate
import com.jolla.keyboard 1.0
import Parrotfish.Keyboard 1.0

InputHandler {
    id: plain

    SilicaPrivate.StringListModel {
        id: suggestionModel

        propertyName: "text"
        strings: MInputMethodQuick.extensions.autoFillSuggestions || []
    }

    signal keyClicked()

    // Held by the layout, not parented to Jolla's canvas: its palette (the
    // app's colours) is read from there.
    function formatText(text) {
        var colour = typeof canvas !== "undefined" ? canvas.palette.highlightColor : palette.highlightColor
        return Theme.highlightText(text, MInputMethodQuick.surroundingText, colour)
    }

    function handleKeyClick() {
        keyboard.expandedPaste = false
        keyClicked()
        return false
    }

    onSelect: MInputMethodQuick.sendCommit(text, -MInputMethodQuick.cursorPosition,
                                           MInputMethodQuick.surroundingText.length)
    // We're using an unused key modifier flag as a back channel.
    onRemove: MInputMethodQuick.sendKey(Qt.Key_Delete, 0x80000000, text)
    onPaste: {
        if (keyboard.pasteEnabled)
            MInputMethodQuick.sendCommit(Clipboard.text)
    }
    onActiveChanged: {
        if (!active && keyboard.layout && keyboard.layout.emojiView === true)
            keyboard.layout.emojiView = false
    }

    topItem: Component {
        TopItem {
            EmojiBarButton {
                id: emojiButton
                z: 1
                anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                layout: keyboard.layout
                onToggleRequested: keyboard.layout.emojiView = !keyboard.layout.emojiView
            }

            HorizontalPredictionListView {
                id: horizontalList
                anchors.fill: undefined
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom; right: emojiButton.left }
                clip: true
                handler: plain
                model: suggestionModel
                canRemove: !!MInputMethodQuick.extensions.autoFillCanRemove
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
        Item {
            VerticalPredictionListView {
                id: verticalList
                visible: !(keyboard.layout && keyboard.layout.emojiView === true)
                handler: plain
                model: suggestionModel
                canRemove: !!MInputMethodQuick.extensions.autoFillCanRemove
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
