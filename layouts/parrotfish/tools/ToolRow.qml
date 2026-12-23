// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The tool row's keys (ToolKey), one per tool in `tools`, placed by
// Tools.place (split: around the middle strip, `gap`). Not a KeyboardRow:
// Jolla's sizing doesn't fit it. Knows nothing of the layout; activated()
// and offerTaken() tell it.
import QtQuick 2.6
import com.jolla.keyboard 1.0
import Parrotfish.Keyboard 1.0

Item {
    id: row

    property var tools: []
    property real gap: 0
    property string openTool: ""
    property bool blocked: false   // voice input, Chinese composing
    property int delay: 500
    property string offer: ""   // the emoji for an emoticon before the cursor
    property bool current: true   // its layout is the one shown
    // When a character key was last pressed (Clock, ms): for the tap rule.
    property double lastCharacterPress: 0

    signal activated(string tool, bool held)
    signal offerTaken()

    readonly property var _places: Tools.place(tools ? tools.length : 0, width, gap)
    // Shown and in use: listens to the keyboard only then (switch off: no
    // height, nothing to pay).
    readonly property bool _listening: current && visible && height > 0

    Repeater {
        model: row.tools
        ToolKey {
            tool: modelData
            x: row._places[index] ? row._places[index].x : 0
            width: row._places[index] ? row._places[index].width : 0
            height: row.height
            lit: tool === row.openTool
            enabled: !row.blocked
            delay: row.delay
            offer: tool === "emoji" ? row.offer : ""
            lastCharacterPress: row.lastCharacterPress
            onActivated: row.activated(tool, held)
            onOfferTaken: row.offerTaken()
        }
    }

    Connections {
        target: row._listening && typeof keyboard !== "undefined" ? keyboard : null
        onLastPressedKeyChanged: {
            var key = keyboard.lastPressedKey
            if (key && key.keyType === KeyType.CharacterKey)
                row.lastCharacterPress = Clock.now()
        }
    }
}
