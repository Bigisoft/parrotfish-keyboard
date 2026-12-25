// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The smart bar, over a handler's suggestion bar. In Typing it ends with
// the quick slot (the first tool) and the toggle; in Tools and Panel it is
// the tool line and the close control. The rules are in tools.js; the bar's
// height never changes.
//
// The handler keeps its suggestions beside `reserved` (on the left when
// `mirrored`) and gives them `typingOpacity`. A layout without the smart
// bar (no toolsLine) gets the suggestions only.
//
// `vertical`: split landscape's middle column (MiddleColumn), which has no
// bar. Nothing in Typing: the split's emoji key is the quick slot and its
// hold the toggle. In Tools the line runs top to bottom with the close
// control at its foot, each slot as long as the bar is tall (10 mm).
import QtQuick 2.6
import Sailfish.Silica 1.0
import Parrotfish.Keyboard 1.0

Item {
    id: bar

    // Of the layout: toolsLine, openTool, toolsLatched and toolsDismissed
    // (written here), toolsBlocked, toolsLeft, stripOpen,
    // lastCharacterPress, longPressDelay, runTool().
    property var layout: null
    property var handler: null   // replaceEmoticon()
    property bool emptyField
    property bool predicts
    property bool appSuggestions
    property bool hint
    property bool deleting   // a drag from Backspace over the bar
    property string offer: ""   // the emoji for an emoticon before the cursor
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
    // The width the quick slot and the end control take in Typing.
    readonly property real reserved: vertical ? 0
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
    // A panel shows its close control, whatever the line holds. The column
    // shows only the close control, under its line.
    readonly property string _end: _blocked || vertical && mode === "typing" ? ""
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

    ListView {
        id: lineView
        objectName: "toolLine"

        x: bar.mirrored && !bar.vertical ? endSlot.width : 0
        width: bar.vertical ? bar.width : bar.width - endSlot.width
        height: bar.vertical ? bar.height - endSlot.height : bar.height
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
