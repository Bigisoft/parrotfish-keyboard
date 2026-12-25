// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The smart bar, over a handler's suggestion bar. In Typing it ends with
// the quick slot (the first tool) and the toggle; in Tools and Panel it is
// the tool line and the close control. The rules are in tools.js; the bar's
// height never changes.
//
// Jolla's paste button is the header of the suggestions, gone with them: the
// line starts with Paste while the clipboard has text (pasteEnabled). It is
// no tool: it is not in the tools setting, and with one tool or none there
// is no line, so Jolla's button stays.
//
// The handler keeps its suggestions beside `reserved` (on the left when
// `mirrored`) and gives them `typingOpacity`. A layout without the smart
// bar (no toolsLine) gets the suggestions only.
//
// `vertical`: split landscape's middle column (MiddleColumn), which has no
// bar. In Tools the line runs top to bottom with the close control at its
// foot, each slot as long as the bar is tall (10 mm). Nothing in Typing: the
// split's emoji key is the quick slot and its hold the toggle. Where the
// layout has no such key (splitEmojiKey false: e-mail and address fields),
// the toggle is at the foot, in the close control's place, and `reserved`
// is its length.
import QtQuick 2.6
import Sailfish.Silica 1.0
import Parrotfish.Keyboard 1.0

Item {
    id: bar

    // Of the layout: toolsLine, openTool, toolsLatched and toolsDismissed
    // (written here), toolsBlocked, toolsLeft, stripOpen, splitEmojiKey,
    // lastCharacterPress, longPressDelay, runTool().
    property var layout: null
    property var handler: null   // replaceEmoticon(), paste()
    property bool emptyField
    property bool predicts
    property bool appSuggestions
    property bool hint
    property bool deleting   // a drag from Backspace over the bar
    property string offer: ""   // the emoji for an emoticon before the cursor
    property bool pasteEnabled: false   // KeyboardBase's: the clipboard has text
    property bool vertical: false

    readonly property string mode: !_smart ? "typing" : Tools.mode({
        "panelOpen": openTool !== "" && openTool !== "translate",
        "blocked": _blocked,
        "latched": !!layout && layout.toolsLatched === true,
        "appSuggestions": appSuggestions,
        "hint": hint,
        "dismissed": !!layout && layout.toolsDismissed === true,
        "stripOpen": !!layout && layout.stripOpen === true,
        "emptyField": emptyField,
        "predicts": predicts,
        "deleting": deleting,
        "toggle": _controls.end === "toggle"
    })
    // The width the quick slot and the end control take in Typing; in the
    // column the toggle's height.
    readonly property real reserved: vertical ? (_columnToggle ? _side : 0)
                                     : (_quick !== "" ? height : 0) + (!_blocked && _controls.end !== "" ? height : 0)
    readonly property bool mirrored: !!layout && layout.toolsLeft === true   // the added keys' side
    property real typingOpacity: mode === "typing" ? 1 : 0
    Behavior on typingOpacity { NumberAnimation { duration: 120 } }

    readonly property var toolLine: layout && layout.toolsLine ? layout.toolsLine : []
    readonly property string openTool: layout && layout.openTool ? layout.openTool : ""

    readonly property bool _smart: !!layout && layout.toolsLine !== undefined
    // Voice input or composing: the bar is the handler's alone.
    readonly property bool _blocked: !!layout && layout.toolsBlocked === true
    readonly property var _controls: Tools.controls(toolLine)
    readonly property string _quick: _blocked || vertical ? "" : _controls.quick
    // The column's own toggle: only where the split has no emoji key.
    readonly property bool _columnToggle: vertical && !_blocked && _controls.end === "toggle"
                                          && !!layout && layout.splitEmojiKey === false
    // A panel shows its close control, whatever the line holds. The column
    // shows the close control under its line, in Typing at most the toggle.
    readonly property string _end: _blocked || vertical && mode === "typing" && !_columnToggle ? ""
                                   : _controls.end !== "" ? _controls.end
                                   : mode === "panel" ? "toggle" : ""
    // A slot's short side: the bar's height, in the column the bar's
    // height on the phone (Theme), so a target is never under 10 mm.
    readonly property real _side: vertical ? Theme.itemSizeSmall : height

    function _run(tool, held) {
        layout.toolsLatched = false
        layout.runTool(tool, held)
    }

    function _takeOffer() {
        if (handler && typeof handler.replaceEmoticon === "function")
            handler.replaceEmoticon()
    }

    // With the clipboard's text, which tells it from the clipboard history's
    // icon: at least half a slot of it, more where the tools leave room.
    ToolSlot {
        id: pasteSlot
        objectName: "pasteSlot"

        x: bar.mirrored && !bar.vertical ? endSlot.width : 0
        width: !bar.pasteEnabled ? 0
               : bar.vertical ? bar.width
               : Math.max(1.5 * bar.height, Math.min(labelledWidth, bar.width / 2,
                                                     bar.width - endSlot.width - bar.toolLine.length * bar.height))
        height: !bar.pasteEnabled ? 0 : bar.vertical ? bar._side : bar.height
        opacity: 1 - bar.typingOpacity
        visible: bar.pasteEnabled && opacity > 0
        enabled: bar.mode !== "typing"
        clip: true
        layout: bar.layout
        iconName: Tools.icon("clipboard")
        label: bar.pasteEnabled ? Clipboard.text.substring(0, 100).replace(/\n/g, " ") : ""   // one line is seen
        // A hold does nothing (Jolla's button offers to clear the clipboard).
        onActivated: {
            if (held)
                return
            bar.layout.toolsLatched = false
            if (bar.handler)
                bar.handler.paste(Clipboard.text)
        }
    }

    ListView {
        id: lineView
        objectName: "toolLine"

        x: bar.vertical ? 0 : pasteSlot.x + pasteSlot.width
        y: bar.vertical ? pasteSlot.height : 0
        width: bar.vertical ? bar.width : bar.width - endSlot.width - pasteSlot.width
        height: bar.vertical ? bar.height - endSlot.height - pasteSlot.height : bar.height
        orientation: bar.vertical ? ListView.Vertical : ListView.Horizontal
        boundsBehavior: Flickable.StopAtBounds
        interactive: bar.vertical ? contentHeight > height : contentWidth > width
        clip: true
        opacity: 1 - bar.typingOpacity
        visible: opacity > 0
        enabled: bar.mode !== "typing"
        model: bar.toolLine

        delegate: ToolSlot {
            objectName: "tool-" + tool
            layout: bar.layout
            tool: modelData
            lit: tool === bar.openTool
            width: bar.vertical ? lineView.width : Tools.slotWidth(lineView.count, lineView.width, bar.height)
            height: bar.vertical ? Tools.slotWidth(lineView.count, lineView.height, bar._side) : bar.height
            onActivated: bar._run(tool, held)
        }
    }

    ToolSlot {
        id: quickSlot
        objectName: "quickSlot"

        x: bar.mirrored ? endSlot.width : bar.width - endSlot.width - width
        width: bar._quick !== "" ? bar.height : 0
        height: bar.height
        opacity: bar.typingOpacity
        visible: bar._quick !== "" && opacity > 0
        enabled: bar.mode === "typing"
        layout: bar.layout
        tool: bar._quick
        lit: tool === bar.openTool
        offer: bar.offer
        onActivated: bar._run(tool, held)
        onOfferTaken: bar._takeOffer()
    }

    // The toggle, the close control, or the only tool.
    ToolSlot {
        id: endSlot
        objectName: "endSlot"

        readonly property bool _single: bar._end !== "" && bar._end !== "toggle"

        x: bar.mirrored || bar.vertical ? 0 : bar.width - width
        y: bar.vertical ? bar.height - height : 0
        width: bar.vertical ? bar.width : bar._end !== "" ? bar.height : 0
        height: !bar.vertical ? bar.height : bar._end !== "" ? bar._side : 0
        visible: bar._end !== ""
        layout: bar.layout
        tool: bar._end === "toggle" ? "more" : bar._end
        lit: bar.mode !== "typing" || tool === bar.openTool
        litShown: false
        iconName: bar.mode === "typing" && lit ? "icon-m-keyboard" : Tools.endIcon(bar.mode, bar._end)
        // Without a quick slot, the only tool shows the offer.
        offer: _single ? bar.offer : ""
        onOfferTaken: bar._takeOffer()
        onActivated: {
            if (bar.mode === "panel") {
                bar._run(bar.openTool, false)
            } else if (bar.mode === "tools") {
                // Back to Typing, also from the automatic line (ruling S4),
                // until the layout clears the dismissal.
                bar.layout.toolsLatched = false
                if (bar.layout.toolsDismissed !== undefined)
                    bar.layout.toolsDismissed = true
            } else if (_single) {
                bar._run(tool, held)
            } else {
                bar.layout.toolsLatched = true
            }
        }
    }
}
