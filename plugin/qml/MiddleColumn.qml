// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// A handler's verticalItem, the landscape split's middle bar: empty while
// one of the layout's panels (emoji, clipboard history, text editing, voice
// input, the translation strip's languages) is open (the panel is under it).
//
// Split landscape has no suggestion bar: the smart bar's tool line shows
// here, top to bottom (ToolsBar, vertical), when the split emoji key is
// held (the layout's toolsLatched) or by the bar's own rules (an empty
// field, a field that never predicts). The handler gives it the same facts
// as its bar's ToolsBar; while the line shows (toolsShown) its suggestions
// take typingOpacity and its clipboard and edit buttons go (the line has
// those tools). Where the split has no emoji key (the layout's
// splitEmojiKey), the toggle is at the column's foot: all of the handler's
// ends above it (reserved).
//
// Jolla gives the column the whole layout's height. The open translation
// strip is at its top: everything starts under it (stripSpace).
import QtQuick 2.6

Item {
    id: column

    property var layout: null
    property alias handler: toolsColumn.handler
    property alias emptyField: toolsColumn.emptyField
    property alias predicts: toolsColumn.predicts
    property alias appSuggestions: toolsColumn.appSuggestions
    property alias hint: toolsColumn.hint
    property alias deleting: toolsColumn.deleting
    property alias pasteEnabled: toolsColumn.pasteEnabled
    readonly property bool toolsShown: toolsColumn.mode !== "typing"
    readonly property real typingOpacity: toolsColumn.typingOpacity
    readonly property real reserved: toolsColumn.reserved   // the toggle's height, or 0
    readonly property real stripSpace: layout && layout.stripOpen === true ? layout.stripHeight : 0

    visible: !(layout && (layout.emojiView === true || layout.clipboardView === true
                             || layout.editView === true || layout.voiceView === true
                             || layout.pickerOpen === true))

    ToolsBar {
        id: toolsColumn
        objectName: "toolsColumn"
        anchors { fill: parent; topMargin: column.stripSpace }
        z: 2
        vertical: true
        layout: column.layout
    }
}
