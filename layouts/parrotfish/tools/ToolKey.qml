// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// A key of the tool row: a Jolla key (found by the touch area's keyAt), so
// rollover and the rollover guard see it as any key. Acts on a tap or a
// long press only by Tools.tapCounts, judged as the finger comes down, and
// if the touch started on it (touchStartedHere, from the row); the
// keyboard icon while its panel is open (lit). The emoji key shows an
// offered emoji (offer), which a tap takes.
import QtQuick 2.6
import Sailfish.Silica 1.0
import com.jolla.keyboard 1.0
import Parrotfish.Keyboard 1.0
import "../../.."
import ".."

HoldKey {
    id: toolButton

    property string tool
    property bool lit
    property string offer: ""
    property double lastCharacterPress: 0   // ms (Clock), 0: none
    // The touch now on the key started on it (ToolRow.startedOn): judged
    // when it acts, as Jolla's lastInitialKey also takes a touch that
    // started on no key and slid here.
    property bool touchStartedHere: true
    // The handlers' mark: a tool's click leaves typing alone.
    readonly property bool toolKey: true
    property bool _counts: false

    signal activated(bool held)
    signal offerTaken()

    objectName: "tool-" + tool
    holdable: _counts && touchStartedHere
    background.visible: false
    // Blocked (voice running): its own icon, also while lit.
    readonly property string _icon: Tools.keyIcon(tool, lit, !enabled)
    icon.source: _icon !== "" ? "image://theme/" + _icon : ""

    onPressedChanged: {
        if (pressed)
            _counts = Tools.tapCounts(typeof keyboard !== "undefined" && keyboard.lastInitialKey === toolButton,
                                      lastCharacterPress > 0 ? Clock.now() - lastCharacterPress : -1)
    }
    onTapped: {
        if (!_counts || !touchStartedHere)
            return
        if (offer !== "" && !lit)
            offerTaken()
        else
            activated(false)
    }
    onHeld: if (_counts && touchStartedHere) activated(true)

    // The offered emoji's highlight, as the bar's emoji button's.
    Rectangle {
        anchors.centerIn: parent
        width: Math.round(parent.height * 0.8)
        height: width
        radius: width / 4
        color: Theme.highlightBackgroundColor
        opacity: Theme.highlightBackgroundOpacity
        visible: toolButton.tool === "emoji" && toolButton.offer !== "" && toolButton._icon === ""
    }

    Image {
        readonly property bool shown: toolButton.tool === "emoji" && toolButton._icon === ""
        readonly property int side: Math.round(toolButton.height * 0.55)
        anchors.centerIn: parent
        visible: shown
        width: side
        height: side
        sourceSize.width: side
        sourceSize.height: side
        source: !shown || side <= 0 ? ""
                : EmojiUtil.source(toolButton.offer !== "" ? toolButton.offer : "\uD83D\uDE42")
    }
}
